package com.scoutly.api;

import java.time.Duration;
import java.time.Instant;
import java.util.ArrayList;
import java.util.Collections;
import java.util.HashSet;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.concurrent.ConcurrentHashMap;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.function.Supplier;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.ObjectProvider;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.boot.context.event.ApplicationReadyEvent;
import org.springframework.context.event.EventListener;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Service;
import org.springframework.transaction.PlatformTransactionManager;
import org.springframework.transaction.support.TransactionTemplate;

/**
 * A changing mix of landmarks from every Libyan city for the home screen.
 *
 * <p>Cities are loaded one at a time on a background thread, so a cold start
 * neither blocks a visitor for long nor uses up the provider's request quota.
 * Loaded cities are kept in the landmark database cache for 30 days.
 */
@Service
public class FeaturedLandmarkService {
    private static final Logger LOG = LoggerFactory.getLogger(FeaturedLandmarkService.class);
    private static final Duration FRESH_FOR = Duration.ofHours(24);
    private static final Duration RETRY_AFTER = Duration.ofMinutes(10);
    private static final int ENOUGH_CITIES = 6;

    private record CityLandmarks(List<Map<String, Object>> places, Instant refreshAt) {}

    private final OpenTripMapAttractionService provider;
    private final LandmarkCatalogService catalog;
    private final LandmarkDataset dataset;
    private final boolean warmUp;
    private final Duration firstLoadWait;
    private final DatabaseAccess database;
    private final Map<String, CityLandmarks> loaded = new ConcurrentHashMap<>();
    private final ExecutorService worker = Executors.newSingleThreadExecutor(task -> {
        Thread thread = new Thread(task, "featured-landmarks");
        thread.setDaemon(true);
        return thread;
    });
    private final Object progress = new Object();
    private boolean refreshing;

    @Autowired
    public FeaturedLandmarkService(
            OpenTripMapAttractionService provider,
            LandmarkCatalogService catalog,
            LandmarkDataset dataset,
            JdbcTemplate jdbc,
            ObjectProvider<PlatformTransactionManager> transactionManagers,
            @Value("${scoutly.featured-landmarks.warm-up:true}") boolean warmUp) {
        this(provider, catalog, dataset, warmUp, Duration.ofSeconds(4),
                runtimeRole(jdbc, transactionManagers.getIfAvailable()));
    }

    FeaturedLandmarkService(
            OpenTripMapAttractionService provider, LandmarkCatalogService catalog,
            LandmarkDataset dataset, boolean warmUp, Duration firstLoadWait, DatabaseAccess database) {
        this.provider = provider;
        this.catalog = catalog;
        this.dataset = dataset;
        this.warmUp = warmUp;
        this.firstLoadWait = firstLoadWait;
        this.database = database;
    }

    /** Runs catalog reads and writes made outside a request. */
    interface DatabaseAccess {
        <T> T run(Supplier<T> work);
    }

    /**
     * Requests get the restricted database role from RlsContextFilter; the
     * background thread has to take it on itself.
     */
    private static DatabaseAccess runtimeRole(
            JdbcTemplate jdbc, PlatformTransactionManager manager) {
        TransactionTemplate transaction =
                manager == null ? null : new TransactionTemplate(manager);
        return new DatabaseAccess() {
            @Override
            public <T> T run(Supplier<T> work) {
                if (transaction == null || jdbc.getDataSource() == null) return work.get();
                return transaction.execute(status -> {
                    jdbc.execute("SET LOCAL ROLE zentrip_api_runtime");
                    return work.get();
                });
            }
        };
    }

    @EventListener(ApplicationReadyEvent.class)
    void warmUpOnStart() {
        if (warmUp) refreshIfNeeded();
    }

    /**
     * Up to {@code limit} landmarks in a new random order on each call, taking
     * one from each city before a second from any. Landmarks with a photo come
     * first. {@code curated} are landmarks managed in the admin catalog;
     * {@link LandmarkDataset} adds photos and landmarks that are missing.
     */
    public List<Map<String, Object>> featured(
            int limit, List<Map<String, Object>> curated) {
        refreshIfNeeded();
        waitForFirstCities();

        Map<String, List<Map<String, Object>>> byCity = new LinkedHashMap<>();
        List<Map<String, Object>> known = new ArrayList<>(curated);
        loaded.values().forEach(city -> known.addAll(city.places()));
        dataset.complete(known, null, "", true).stream()
                .filter(place -> !dataset.isUnknown(place)).forEach(place -> add(byCity, place));

        List<List<Map<String, Object>>> cities = new ArrayList<>(byCity.values());
        Collections.shuffle(cities);
        cities.forEach(Collections::shuffle);
        List<Map<String, Object>> result = new ArrayList<>();
        Set<String> used = new HashSet<>();
        for (boolean withPhoto : new boolean[] {true, false}) {
            List<List<Map<String, Object>>> queues = cities.stream()
                    .map(places -> places.stream()
                            .filter(place -> LandmarkDataset.hasPhoto(place) == withPhoto).toList())
                    .toList();
            int rounds = queues.stream().mapToInt(List::size).max().orElse(0);
            for (int round = 0; round < rounds; round++) {
                for (List<Map<String, Object>> queue : queues) {
                    if (result.size() >= limit) return result;
                    if (round >= queue.size()) continue;
                    Map<String, Object> place = queue.get(round);
                    // City areas overlap, and a curated landmark may also be
                    // in the provider's list.
                    boolean newId = used.add("id:" + place.get("id"));
                    boolean newName = used.add("name:" + place.get("city") + "|"
                            + LibyanPlaces.key(String.valueOf(place.get("name"))));
                    if (newId && newName) result.add(place);
                }
            }
        }
        return result;
    }

    private static void add(
            Map<String, List<Map<String, Object>>> byCity, Map<String, Object> source) {
        if (!LibyaScope.containsPlace(source) || HistoricalEvents.isEvent(source)) return;
        Map<String, Object> place = LibyanPlaces.withLocalNames(source);
        String city = LibyanPlaces.key(String.valueOf(place.getOrDefault("city", "")));
        byCity.computeIfAbsent(city, ignored -> new ArrayList<>()).add(place);
    }

    private void refreshIfNeeded() {
        synchronized (progress) {
            if (refreshing || !hasDueCity()) return;
            refreshing = true;
        }
        worker.execute(() -> {
            try {
                refresh();
            } catch (RuntimeException exception) {
                LOG.warn("Featured landmark refresh stopped: {}",
                        exception.getClass().getSimpleName());
            } finally {
                synchronized (progress) {
                    refreshing = false;
                    progress.notifyAll();
                }
            }
        });
    }

    private boolean hasDueCity() {
        return LibyanPlaces.CITIES.stream().anyMatch(this::isDue);
    }

    private boolean isDue(LibyanPlaces.Place city) {
        CityLandmarks current = loaded.get(city.name());
        return current == null || Instant.now().isAfter(current.refreshAt());
    }

    private void refresh() {
        List<LibyanPlaces.Place> missing = new ArrayList<>();
        for (LibyanPlaces.Place city : LibyanPlaces.CITIES) {
            if (!isDue(city)) continue;
            List<Map<String, Object>> cached = cached(city, false);
            if (cached == null) missing.add(city);
            else store(city, cached, FRESH_FOR);
        }
        Collections.shuffle(missing);
        for (LibyanPlaces.Place city : missing) load(city);
    }

    private void load(LibyanPlaces.Place city) {
        try {
            OpenTripMapAttractionService.SearchOutcome outcome =
                    provider.topLandmarksNear(city.latitude(), city.longitude());
            boolean complete = !OpenTripMapAttractionService.photosPending(outcome);
            List<Map<String, Object>> places = database.run(() -> {
                List<Map<String, Object>> stored =
                        catalog.persistAndCanonicalize(outcome.places());
                if (complete) {
                    catalog.cacheArea(cacheKey(city), cacheRequest(city),
                            Map.of("attractions", stored));
                }
                return stored;
            });
            store(city, places, complete ? FRESH_FOR : RETRY_AFTER);
        } catch (RuntimeException exception) {
            LOG.debug("Featured landmarks unavailable for {} ({})",
                    city.name(), exception.getClass().getSimpleName());
            CityLandmarks previous = loaded.get(city.name());
            List<Map<String, Object>> stale = previous != null && !previous.places().isEmpty()
                    ? previous.places()
                    : cached(city, true);
            store(city, stale == null ? List.of() : stale, RETRY_AFTER);
        }
    }

    private List<Map<String, Object>> cached(LibyanPlaces.Place city, boolean allowExpired) {
        try {
            return database.run(() ->
                    places(catalog.cachedArea(cacheKey(city), allowExpired)));
        } catch (RuntimeException exception) {
            LOG.debug("Stored featured landmarks could not be read ({})",
                    exception.getClass().getSimpleName());
            return null;
        }
    }

    private void store(
            LibyanPlaces.Place city, List<Map<String, Object>> places, Duration freshFor) {
        synchronized (progress) {
            loaded.put(city.name(), new CityLandmarks(
                    List.copyOf(places), Instant.now().plus(freshFor)));
            progress.notifyAll();
        }
    }

    private void waitForFirstCities() {
        long deadline = System.nanoTime() + firstLoadWait.toNanos();
        synchronized (progress) {
            while (refreshing && loaded.values().stream()
                    .filter(city -> !city.places().isEmpty()).count() < ENOUGH_CITIES) {
                long millis = (deadline - System.nanoTime()) / 1_000_000;
                if (millis <= 0) return;
                try {
                    progress.wait(millis);
                } catch (InterruptedException exception) {
                    Thread.currentThread().interrupt();
                    return;
                }
            }
        }
    }

    private String cacheKey(LibyanPlaces.Place city) {
        return catalog.cacheKey(cacheRequest(city));
    }

    private static Map<String, Object> cacheRequest(LibyanPlaces.Place city) {
        Map<String, Object> request = new LinkedHashMap<>();
        request.put("area_kind", "featured");
        request.put("city", city.name());
        request.put("lang", "en");
        return request;
    }

    @SuppressWarnings("unchecked")
    private static List<Map<String, Object>> places(Map<String, Object> area) {
        return area != null && area.get("attractions") instanceof List<?> list
                ? (List<Map<String, Object>>) list : null;
    }
}
