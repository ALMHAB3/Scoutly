package com.scoutly.api;

import com.scoutly.api.OpenTripMapAttractionService.SearchOutcome;
import java.time.Duration;
import java.util.ArrayDeque;
import java.util.Collection;
import java.util.Deque;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Set;
import java.util.concurrent.ConcurrentHashMap;
import java.util.concurrent.Executors;
import java.util.concurrent.ScheduledExecutorService;
import java.util.concurrent.TimeUnit;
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

/**
 * The provider's landmarks of a city, a place or a part of the map.
 *
 * <p>Saving a city takes several database requests for each landmark, so nobody
 * waits for it: a new search is answered first and saved in the background. The
 * Libyan cities are searched there too, before anyone asks for them. Only
 * complete results are saved; what is missing is asked for again.
 *
 * <p>The categories of a known area come from its landmarks, without asking the
 * provider for each of them.
 */
@Service
public class LandmarkAreaService {
    private static final Logger LOG = LoggerFactory.getLogger(LandmarkAreaService.class);
    /** Part of the key of saved areas; raise it when their content changes. */
    private static final int REVISION = 4;
    private static final int MAX_UNSAVED = 200;
    private static final Duration KEEP_FOR = Duration.ofDays(30);
    /** After these, an incomplete area is left until someone searches it again. */
    private static final List<Duration> RETRY_AFTER = List.of(
            Duration.ofSeconds(40), Duration.ofMinutes(2), Duration.ofMinutes(10));
    /**
     * The provider fails on some records every time. When no more than these are
     * left after all retries, the area is kept, but soon asked for again.
     */
    private static final int UNREADABLE_RECORDS = 3;
    private static final Duration KEEP_WITHOUT_THEM = Duration.ofDays(1);
    private static final Duration FIRST_CITY_AFTER = Duration.ofSeconds(5);
    private static final Duration NEXT_CITY_AFTER = Duration.ofSeconds(1);
    private static final Duration FAILED_CITY_AFTER = Duration.ofMinutes(10);

    /** What is searched, as asked for by the app. */
    record Area(
            String kind, String city, String country, String language, String category,
            Double latitude, Double longitude,
            Double south, Double west, Double north, Double east,
            String placeId, Integer zoom, int minimumRate) {
        static Area around(
                String city, String country, String language, String category,
                double latitude, double longitude) {
            return new Area("destination", city, country, language, category,
                    latitude, longitude, null, null, null, null, null, null, 0);
        }

        /** The same place with its landmarks of every category. */
        Area whole() {
            return new Area(kind, city, country, language, "", latitude, longitude,
                    south, west, north, east, placeId, zoom, minimumRate);
        }

        /**
         * What decides the result. With a position, names do not, and the
         * provider answers in the same language for Arabic and English.
         */
        Map<String, Object> identity() {
            boolean positioned = latitude != null && longitude != null;
            Map<String, Object> identity = new LinkedHashMap<>();
            identity.put("area_kind", kind);
            identity.put("rev", REVISION);
            identity.put("city", positioned ? "" : city);
            identity.put("country", positioned ? "" : country);
            identity.put("lang", OpenTripMapAttractionService.apiLanguage(language));
            identity.put("category", category == null
                    ? "" : category.trim().toLowerCase(Locale.ROOT));
            identity.put("lat", latitude);
            identity.put("lon", longitude);
            identity.put("south", south);
            identity.put("west", west);
            identity.put("north", north);
            identity.put("east", east);
            identity.put("place_id", placeId);
            identity.put("zoom", zoom);
            identity.put("min_rate", minimumRate);
            return identity;
        }
    }

    /** Runs a task after the given time, one at a time. */
    interface Background {
        void run(Runnable task, Duration after);
    }

    private final LandmarkProvider provider;
    private final LandmarkCatalogService catalog;
    private final GeoapifyAirportService geocoder;
    private final FeaturedLandmarkService.DatabaseAccess database;
    private final Background background;
    private final boolean warmUp;
    /** Replies that are not in the database yet. */
    private final Map<String, Map<String, Object>> unsaved =
            OpenTripMapAttractionService.boundedCache(MAX_UNSAVED);
    private final Set<String> busy = ConcurrentHashMap.newKeySet();

    @Autowired
    public LandmarkAreaService(
            LandmarkProvider provider,
            LandmarkCatalogService catalog,
            GeoapifyAirportService geocoder,
            JdbcTemplate jdbc,
            ObjectProvider<PlatformTransactionManager> transactionManagers,
            @Value("${scoutly.featured-landmarks.warm-up:true}") boolean warmUp) {
        this(provider, catalog, geocoder,
                FeaturedLandmarkService.runtimeRole(jdbc, transactionManagers.getIfAvailable()),
                oneThread(), warmUp);
    }

    LandmarkAreaService(
            LandmarkProvider provider, LandmarkCatalogService catalog,
            GeoapifyAirportService geocoder, FeaturedLandmarkService.DatabaseAccess database,
            Background background, boolean warmUp) {
        this.provider = provider;
        this.catalog = catalog;
        this.geocoder = geocoder;
        this.database = database;
        this.background = background;
        this.warmUp = warmUp;
    }

    private static Background oneThread() {
        ScheduledExecutorService worker = Executors.newSingleThreadScheduledExecutor(task -> {
            Thread thread = new Thread(task, "landmark-areas");
            thread.setDaemon(true);
            return thread;
        });
        return (task, after) -> worker.schedule(
                task, after.toMillis(), TimeUnit.MILLISECONDS);
    }

    /**
     * All landmarks of an area. Throws when nothing is stored and the provider
     * is unavailable.
     */
    Map<String, Object> find(Area area) {
        String key = catalog.cacheKey(area.identity());
        Map<String, Object> whole = OpenTripMapAttractionService.narrows(area.category())
                ? known(area.whole(), catalog.cacheKey(area.whole().identity())) : null;
        if (whole != null && hasAllLandmarks(whole)) return ofCategory(whole, area);
        Map<String, Object> reply = known(area, key);
        if (reply != null) return reply;
        if (whole != null) {
            searchLater(area, key);
            return ofCategory(whole, area);
        }
        SearchOutcome outcome = search(area);
        reply = reply(outcome, outcome.places(), area.minimumRate());
        unsaved.put(key, reply);
        if (busy.add(key)) background.run(() -> save(area, key, outcome, 0), Duration.ZERO);
        return reply;
    }

    /** What is stored of an area, if anything; renewed in the background when it expired. */
    private Map<String, Object> known(Area area, String key) {
        Map<String, Object> reply = unsaved.get(key);
        if (reply == null) reply = catalog.cachedArea(key, false);
        if (reply != null) return reply;
        reply = catalog.cachedArea(key, true);
        if (reply != null) searchLater(area, key);
        return reply;
    }

    private void searchLater(Area area, String key) {
        if (busy.add(key)) {
            background.run(() -> searchAndSave(area, key, 0), Duration.ZERO);
        }
    }

    /**
     * False when the provider knows more of the area than a search reads. The
     * best-known landmarks are read first, so a category may have more.
     */
    private static boolean hasAllLandmarks(Map<String, Object> whole) {
        int candidates = number(whole.get("candidate_count"));
        int unread = candidates - number(whole.get("dropped_count")) - placesOf(whole).size();
        return candidates < OpenTripMapAttractionService.PROVIDER_LIMIT
                && unread <= UNREADABLE_RECORDS;
    }

    private static Map<String, Object> ofCategory(Map<String, Object> whole, Area area) {
        Map<String, Object> reply = new LinkedHashMap<>(whole);
        reply.put("attractions", OpenTripMapAttractionService.ofCategory(
                placesOf(whole), area.category()));
        return reply;
    }

    @SuppressWarnings("unchecked")
    private static List<Map<String, Object>> placesOf(Map<String, Object> area) {
        return area.get("attractions") instanceof List<?> places
                ? (List<Map<String, Object>>) places : List.of();
    }

    private static int number(Object value) {
        return value instanceof Number number ? number.intValue() : 0;
    }

    /** Searches the Libyan cities that are not saved, one after the other. */
    @EventListener(ApplicationReadyEvent.class)
    void prepareCities() {
        if (warmUp) background.run(this::prepareMissingCities, FIRST_CITY_AFTER);
    }

    private void prepareMissingCities() {
        Map<String, Area> missing = new LinkedHashMap<>();
        for (LibyanPlaces.Place city : LibyanPlaces.CITIES) {
            Area area = Area.around(city.name(), LibyaScope.COUNTRY_CODE, "en", "",
                    city.latitude(), city.longitude());
            missing.put(catalog.cacheKey(area.identity()), area);
        }
        try {
            Collection<String> stored = database.run(() -> catalog.freshAreas(missing.keySet()));
            missing.keySet().removeAll(stored);
        } catch (RuntimeException exception) {
            LOG.warn("Stored cities could not be read ({})",
                    exception.getClass().getSimpleName());
            return;
        }
        prepareNext(new ArrayDeque<>(missing.entrySet()));
    }

    private void prepareNext(Deque<Map.Entry<String, Area>> cities) {
        Map.Entry<String, Area> city = cities.poll();
        if (city == null) return;
        Duration pause = NEXT_CITY_AFTER;
        if (busy.add(city.getKey())
                && !searchAndSave(city.getValue(), city.getKey(), 0)) {
            cities.add(city);
            pause = FAILED_CITY_AFTER;
        }
        if (!cities.isEmpty()) background.run(() -> prepareNext(cities), pause);
    }

    /** Returns false when the provider could not be asked. */
    private boolean searchAndSave(Area area, String key, int attempt) {
        SearchOutcome outcome;
        try {
            outcome = search(area);
        } catch (RuntimeException exception) {
            LOG.debug("Landmark area could not be searched ({})",
                    exception.getClass().getSimpleName());
            finished(key);
            return false;
        }
        unsaved.replace(key, reply(outcome, outcome.places(), area.minimumRate()));
        save(area, key, outcome, attempt);
        return true;
    }

    private void save(Area area, String key, SearchOutcome outcome, int attempt) {
        boolean incomplete = outcome.incomplete();
        if (incomplete && attempt < RETRY_AFTER.size()) {
            background.run(() -> searchAndSave(area, key, attempt + 1),
                    RETRY_AFTER.get(attempt));
            return;
        }
        try {
            if (incomplete && (OpenTripMapAttractionService.photosPending(outcome)
                    || outcome.missingDetails() > UNREADABLE_RECORDS)) {
                return;
            }
            Map<String, Object> request = area.identity();
            request.put("city", area.city());
            database.run(() -> {
                catalog.cacheArea(key, request,
                        reply(outcome, catalog.persistAndCanonicalize(outcome.places()),
                                area.minimumRate()),
                        incomplete ? KEEP_WITHOUT_THEM : KEEP_FOR);
                return null;
            });
        } catch (RuntimeException exception) {
            LOG.warn("Landmark area could not be saved ({})",
                    exception.getClass().getSimpleName());
        } finally {
            finished(key);
        }
    }

    private void finished(String key) {
        unsaved.remove(key);
        busy.remove(key);
    }

    private static Map<String, Object> reply(
            SearchOutcome outcome, List<Map<String, Object>> places, int minimumRate) {
        Map<String, Object> reply = new LinkedHashMap<>();
        reply.put("attractions", minimumRate <= 0 ? List.copyOf(places) : places.stream()
                .filter(place -> {
                    Double rating = ProviderValues.number(place.get("rating"));
                    return rating != null && rating >= minimumRate;
                }).toList());
        reply.put("source", "opentripmap");
        reply.put("providers", List.of("opentripmap"));
        reply.put("dropped_by_reason", outcome.droppedByReason());
        reply.put("dropped_count", outcome.droppedByReason().values().stream()
                .mapToInt(Integer::intValue).sum());
        reply.put("warnings", outcome.warnings());
        reply.put("candidate_count", outcome.candidateCount());
        reply.put("city_found", outcome.cityFound());
        reply.put("dropped_items", outcome.droppedItems().stream()
                .map(item -> {
                    Map<String, Object> rejected = new LinkedHashMap<>();
                    rejected.put("name", item.name());
                    rejected.put("id", item.id());
                    rejected.put("category", item.category());
                    rejected.put("source", item.source());
                    rejected.put("reason", item.reason());
                    return rejected;
                })
                .toList());
        return reply;
    }

    private SearchOutcome search(Area area) {
        boolean geocode = geocoder != null && !isBlank(area.city()) && !isBlank(area.country());
        if (geocode && containsArabic(area.city())
                && (area.latitude() == null || area.longitude() == null)) {
            SearchOutcome localized = searchAtGeocodedCity(area);
            if (localized != null) return localized;
        }
        SearchOutcome outcome = provider.searchAttractionsWithStatus(
                area.city(), area.country(), area.language(), area.category(),
                area.latitude(), area.longitude(),
                area.south(), area.west(), area.north(), area.east(), area.placeId());
        // Unknown for a category that the provider does not have.
        if (!Boolean.FALSE.equals(outcome.cityFound()) || !geocode) return outcome;
        SearchOutcome geocoded = searchAtGeocodedCity(area);
        return geocoded == null ? outcome : geocoded;
    }

    private SearchOutcome searchAtGeocodedCity(Area area) {
        String countryHint = area.country().trim();
        String query = area.city().trim();
        if (!countryHint.matches("(?i)[a-z]{2}")) {
            // Keep a full country name attached to the city to reduce
            // ambiguous homonym resolution; never geocode an unqualified city.
            query += ", " + countryHint;
            countryHint = "";
        }
        GeoapifyAirportService.GeocodedPlace location =
                geocoder.resolveLocation(query, countryHint);
        if (location == null) return null;
        String city = isBlank(location.city()) ? location.name() : location.city();
        return provider.searchAttractionsWithStatus(
                isBlank(city) ? area.city() : city,
                isBlank(location.country()) ? area.country() : location.country(),
                area.language(), area.category(), location.latitude(), location.longitude(),
                area.south(), area.west(), area.north(), area.east(), area.placeId());
    }

    private static boolean isBlank(String value) {
        return value == null || value.isBlank();
    }

    private static boolean containsArabic(String value) {
        return value.codePoints().anyMatch(codePoint ->
                Character.UnicodeScript.of(codePoint) == Character.UnicodeScript.ARABIC);
    }
}
