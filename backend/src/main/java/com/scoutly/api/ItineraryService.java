package com.scoutly.api;

import java.math.BigDecimal;
import java.time.Clock;
import java.time.LocalDate;
import java.time.LocalTime;
import java.time.ZoneId;
import java.time.format.DateTimeParseException;
import java.util.ArrayList;
import java.util.HashSet;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Service;
import org.springframework.web.server.ResponseStatusException;

/**
 * Prepares what {@link ItineraryPlannerService} needs: checks the request,
 * completes it from the saved travel preferences and collects the landmarks.
 * The endpoint and Scoutly AI both plan through here.
 */
@Service
public class ItineraryService {
    static final int MAX_DAYS = 7;
    /**
     * travel_preferences fills this in by itself, so a saved 7 does not mean
     * that the traveler chose seven days.
     */
    static final int UNSTATED_DAYS = 7;
    static final int DEFAULT_RADIUS_KM = 25;
    static final int MAX_RADIUS_KM = 45;
    private static final int MAX_NAMES = 10;
    /** A stored landmark this close to a bundled one is the same place. */
    private static final double SAME_PLACE_METERS = 60;
    private static final Set<String> BUDGETS = Set.of("budget", "balanced", "luxury");
    private static final Set<String> INTERESTS = Set.of(
            "culture", "food", "nature", "beaches", "history", "shopping", "adventure");
    private static final Set<String> CATEGORIES = Set.of(
            "historical", "architecture", "museum", "natural", "beach", "park");

    private final JdbcTemplate jdbc;
    private final LandmarkDataset dataset;
    private final LandmarkCatalogService catalog;
    private final RoadRouteService roads;
    private final ItineraryPlannerService planner;
    private final Clock clock;

    @Autowired
    public ItineraryService(
            JdbcTemplate jdbc, LandmarkDataset dataset, LandmarkCatalogService catalog,
            RoadRouteService roads, ItineraryPlannerService planner) {
        this(jdbc, dataset, catalog, roads, planner,
                Clock.system(ZoneId.of("Africa/Tripoli")));
    }

    ItineraryService(
            JdbcTemplate jdbc, LandmarkDataset dataset, LandmarkCatalogService catalog,
            RoadRouteService roads, ItineraryPlannerService planner, Clock clock) {
        this.jdbc = jdbc;
        this.dataset = dataset;
        this.catalog = catalog;
        this.roads = roads;
        this.planner = planner;
        this.clock = clock;
    }

    /** Everything read from the database, so that routing runs without a transaction. */
    record Prepared(
            ItineraryPlannerService.Request request,
            List<ItineraryPlannerService.Place> places,
            List<ItineraryPlannerService.Unlocated> unlocated,
            Map<String, String> sources, boolean startTooFar) {}

    Prepared prepare(long userId, Map<String, ?> input) {
        Map<String, Object> saved = savedPreferences(userId);
        Map<String, String> sources = new LinkedHashMap<>();

        String cityText = text(input, "city");
        sources.put("city", cityText.isEmpty() ? "saved" : "request");
        if (cityText.isEmpty()) cityText = text(saved, "preferred_destination");
        if (cityText.isEmpty()) throw invalid("city is required");
        if (cityText.length() > 100) throw invalid("city is too long");
        LibyanPlaces.Place centre = LibyanPlaces.resolve(cityText);
        if (centre == null) throw invalid("Unknown Libyan city");
        LibyanPlaces.Place city = LibyanPlaces.resolve(centre.city());

        String budget = choice("budget", input.get("budget"), saved.get("budget_level"),
                "balanced", BUDGETS, sources);
        String pace = choice("pace", input.get("pace"), saved.get("travel_pace"),
                "balanced", ItineraryPlannerService.STOPS_PER_DAY.keySet(), sources);
        int days = days(input, saved, sources);
        List<String> interests = interests(input, saved, sources);

        LocalTime dayStart = time(input, "day_start", LocalTime.of(9, 0));
        LocalTime dayEnd = time(input, "day_end", LocalTime.of(18, 0));
        if (!dayEnd.isAfter(dayStart)) throw invalid("day_end must be after day_start");
        LocalDate startDate = date(input);
        LocalTime firstDayStart = firstDayStart(startDate, dayStart, dayEnd);

        int radiusKm = integer(input, "radius_km", DEFAULT_RADIUS_KM, 1, MAX_RADIUS_KM);
        int radius = radiusKm * 1000;
        double[] start = startPoint(input);
        boolean startTooFar = start != null && LibyanPlaces.meters(start[0], start[1],
                centre.latitude(), centre.longitude()) > radius;
        if (startTooFar) start = null;

        ItineraryPlannerService.Request request = new ItineraryPlannerService.Request(
                centre.city(), city == null ? centre.nameAr() : city.nameAr(),
                days, startDate, firstDayStart, dayStart, dayEnd,
                start == null ? centre.latitude() : start[0],
                start == null ? centre.longitude() : start[1], start != null,
                interests, budget, pace, names(input, "include"), names(input, "exclude"),
                radius);

        List<ItineraryPlannerService.Unlocated> unlocated = new ArrayList<>(
                dataset.unlocatedNear(centre.city(), centre.latitude(), centre.longitude(),
                        radius));
        List<ItineraryPlannerService.Place> places = withCuratedFacts(
                places(centre, radius), unlocated, centre.city());
        return new Prepared(request, places, unlocated, sources, startTooFar);
    }

    /** Needs no database. */
    Map<String, Object> plan(Prepared prepared) {
        Map<String, Object> plan = planner.plan(prepared.request(), prepared.places(),
                prepared.unlocated(), roads::travelTable);
        @SuppressWarnings("unchecked")
        Map<String, Object> preferences = (Map<String, Object>) plan.get("preferences");
        preferences.put("sources", prepared.sources());
        @SuppressWarnings("unchecked")
        List<Map<String, Object>> warnings = (List<Map<String, Object>>) plan.get("warnings");
        if ("default".equals(prepared.sources().get("days"))) {
            warnings.add(ItineraryPlannerService.warning("DAYS_NOT_STATED",
                    "You did not say how many days, so one day was planned. "
                            + "Say how many days you want for a longer plan.",
                    "لم تحدد عدد الأيام، لذلك خُطط ليوم واحد. "
                            + "اذكر عدد الأيام التي تريدها لخطة أطول."));
        }
        if (prepared.startTooFar()) {
            warnings.add(ItineraryPlannerService.warning("START_TOO_FAR",
                    "Your location is too far from this city, so the days start from its centre.",
                    "موقعك بعيد عن هذه المدينة، لذلك تبدأ الأيام من مركزها."));
        }
        return plan;
    }

    // Landmarks ---------------------------------------------------------------

    private List<ItineraryPlannerService.Place> places(LibyanPlaces.Place centre, int radius) {
        List<ItineraryPlannerService.Place> places = new ArrayList<>(
                dataset.locatedNear(centre.latitude(), centre.longitude(), radius));
        for (Map<String, Object> stored : catalog.placesNear(
                centre.latitude(), centre.longitude(), radius)) {
            ItineraryPlannerService.Place place = storedPlace(stored);
            if (place == null || dataset.coversOrCloses(stored)
                    || dataset.isUnknown(stored)) {
                continue;
            }
            boolean known = places.stream().anyMatch(other -> LibyanPlaces.meters(
                    other.latitude(), other.longitude(), place.latitude(), place.longitude())
                    < SAME_PLACE_METERS);
            if (!known) places.add(place);
        }
        return places;
    }

    /** Null unless the provider's record is named, typed and backed by an open source. */
    private static ItineraryPlannerService.Place storedPlace(Map<String, Object> stored) {
        String name = text(stored, "name");
        String category = text(stored, "category");
        List<String> sources = new ArrayList<>();
        String wikipedia = text(stored, "wikipedia_url");
        if (wikipedia.startsWith("https://")) sources.add(wikipedia);
        String wikidata = text(stored, "wikidata_id");
        if (wikidata.matches("Q\\d+")) sources.add("https://www.wikidata.org/wiki/" + wikidata);
        if (name.isEmpty() || sources.isEmpty() || !CATEGORIES.contains(category)
                || HistoricalEvents.isEvent(stored)) {
            return null;
        }
        String nameAr = text(stored, "name_ar");
        Set<String> keys = new HashSet<>(Set.of(LibyanPlaces.key(name)));
        if (!nameAr.isEmpty()) keys.add(LibyanPlaces.key(nameAr));
        String image = text(stored, "image_url");
        String hours = text(stored, "opening_hours");
        return new ItineraryPlannerService.Place(
                text(stored, "id"), name, nameAr.isEmpty() ? name : nameAr,
                (Double) stored.get("latitude"), (Double) stored.get("longitude"),
                category, image.isEmpty() ? null : WikimediaPhotos.served(image), sources, null,
                hours.isEmpty() ? null : hours, null, null, keys);
    }

    /**
     * Adds the entry fee and the opening-hours text of the curated catalog.
     * That catalog has no coordinates, so its other places in the city are
     * reported as not scheduled.
     */
    private List<ItineraryPlannerService.Place> withCuratedFacts(
            List<ItineraryPlannerService.Place> places,
            List<ItineraryPlannerService.Unlocated> unlocated, String city) {
        List<ItineraryPlannerService.Place> result = new ArrayList<>(places);
        for (Map<String, Object> row : jdbc.queryForList("""
                SELECT id, title, name_ar, location, working_hours, entry_fee
                FROM tourist_monuments WHERE is_active = TRUE
                ORDER BY sort_order, id
                """)) {
            Set<String> keys = Set.copyOf(List.of(LibyanPlaces.key(text(row, "title")),
                    LibyanPlaces.key(text(row, "name_ar"))));
            boolean matched = false;
            for (int i = 0; i < result.size(); i++) {
                ItineraryPlannerService.Place place = result.get(i);
                if (place.keys().stream().noneMatch(
                        key -> !key.isEmpty() && keys.contains(key))) continue;
                matched = true;
                String hours = text(row, "working_hours");
                result.set(i, new ItineraryPlannerService.Place(
                        place.id(), place.name(), place.nameAr(), place.latitude(),
                        place.longitude(), place.category(), place.imageUrl(),
                        place.sources(), place.hours(),
                        hours.isEmpty() ? place.hoursText() : hours, place.visitMinutes(),
                        place.entryFee() == null ? (BigDecimal) row.get("entry_fee")
                                : place.entryFee(), place.keys()));
            }
            boolean listed = unlocated.stream().anyMatch(
                    place -> keys.contains(LibyanPlaces.key(place.name()))
                            || keys.contains(LibyanPlaces.key(place.nameAr())));
            String rowCity = text(row, "location").split(",")[0];
            if (!matched && !listed && !dataset.coversOrCloses(Map.of("name", text(row, "title")))
                    && LibyanPlaces.key(rowCity).equals(LibyanPlaces.key(city))) {
                String nameAr = text(row, "name_ar");
                unlocated.add(new ItineraryPlannerService.Unlocated(
                        "curated-" + row.get("id"), text(row, "title"),
                        nameAr.isEmpty() ? text(row, "title") : nameAr));
            }
        }
        return result;
    }

    // Input -------------------------------------------------------------------

    private Map<String, Object> savedPreferences(long userId) {
        List<Map<String, Object>> rows = jdbc.queryForList("""
                SELECT budget_level, travel_pace, trip_duration_days, interests,
                       preferred_destination
                FROM travel_preferences WHERE user_id = ?
                """, userId);
        return rows.isEmpty() ? Map.of() : rows.getFirst();
    }

    private static String choice(
            String field, Object wanted, Object saved, String fallback,
            Set<String> allowed, Map<String, String> sources) {
        if (wanted != null && !wanted.toString().isBlank()) {
            String value = wanted.toString().trim();
            if (!allowed.contains(value)) {
                throw invalid(field + " must be one of " + String.join(", ",
                        allowed.stream().sorted().toList()));
            }
            sources.put(field, "request");
            return value;
        }
        boolean usable = saved != null && allowed.contains(saved.toString());
        sources.put(field, usable ? "saved" : "default");
        return usable ? saved.toString() : fallback;
    }

    private static int days(
            Map<String, ?> input, Map<String, Object> saved, Map<String, String> sources) {
        if (input.get("days") != null) {
            sources.put("days", "request");
            return integer(input, "days", 1, 1, MAX_DAYS);
        }
        if (saved.get("trip_duration_days") instanceof Number number && number.intValue() > 0
                && number.intValue() != UNSTATED_DAYS) {
            sources.put("days", "saved");
            return Math.min(MAX_DAYS, number.intValue());
        }
        sources.put("days", "default");
        return 1;
    }

    private static List<String> interests(
            Map<String, ?> input, Map<String, Object> saved, Map<String, String> sources) {
        Object wanted = input.get("interests");
        if (wanted != null) {
            if (!(wanted instanceof List<?> list)) throw invalid("interests must be a list");
            for (Object item : list) {
                if (!(item instanceof String name) || !INTERESTS.contains(name)) {
                    throw invalid("interests must be chosen from " + String.join(", ",
                            INTERESTS.stream().sorted().toList()));
                }
            }
            // An empty list is a choice too: every kind of place.
            sources.put("interests", "request");
            return list.stream().map(String::valueOf).distinct().toList();
        }
        List<String> kept = java.util.Arrays.stream(text(saved, "interests").split(","))
                .map(String::trim).filter(INTERESTS::contains).distinct().toList();
        sources.put("interests", kept.isEmpty() ? "default" : "saved");
        return kept;
    }

    private static List<String> names(Map<String, ?> input, String field) {
        Object value = input.get(field);
        if (value == null) return List.of();
        if (!(value instanceof List<?> list) || list.size() > MAX_NAMES) {
            throw invalid(field + " must be a list of up to " + MAX_NAMES + " names");
        }
        List<String> names = new ArrayList<>();
        for (Object item : list) {
            if (!(item instanceof String name) || name.isBlank() || name.length() > 120) {
                throw invalid(field + " must hold names of up to 120 characters");
            }
            names.add(name.trim());
        }
        return names;
    }

    private LocalDate date(Map<String, ?> input) {
        String raw = text(input, "start_date");
        if (raw.isEmpty()) return null;
        LocalDate today = LocalDate.now(clock);
        LocalDate date;
        try {
            date = LocalDate.parse(raw);
        } catch (DateTimeParseException exception) {
            throw invalid("start_date must use YYYY-MM-DD");
        }
        if (date.isBefore(today)) throw invalid("start_date is in the past");
        if (date.isAfter(today.plusYears(2))) throw invalid("start_date is too far away");
        return date;
    }

    /** Today's plan starts from the next quarter of an hour, not in the past. */
    private LocalTime firstDayStart(LocalDate startDate, LocalTime dayStart, LocalTime dayEnd) {
        if (startDate == null || !startDate.equals(LocalDate.now(clock))) return dayStart;
        LocalTime now = LocalTime.now(clock);
        int next = (now.getHour() * 60 + now.getMinute()) / 15 * 15 + 15;
        if (next >= dayEnd.getHour() * 60 + dayEnd.getMinute()) {
            throw invalid("Today is already over for this plan; choose a later start_date");
        }
        LocalTime earliest = LocalTime.of(next / 60, next % 60);
        return earliest.isAfter(dayStart) ? earliest : dayStart;
    }

    private static LocalTime time(Map<String, ?> input, String field, LocalTime fallback) {
        String raw = text(input, field);
        if (raw.isEmpty()) return fallback;
        if (!raw.matches("([01]\\d|2[0-3]):[0-5]\\d")) throw invalid(field + " must use HH:MM");
        return LocalTime.parse(raw);
    }

    private static double[] startPoint(Map<String, ?> input) {
        Object latitude = input.get("start_latitude");
        Object longitude = input.get("start_longitude");
        if (latitude == null && longitude == null) return null;
        if (!(latitude instanceof Number lat) || !(longitude instanceof Number lon)
                || !(Math.abs(lat.doubleValue()) <= 90)
                || !(Math.abs(lon.doubleValue()) <= 180)) {
            throw invalid("start_latitude and start_longitude must be valid coordinates");
        }
        return new double[] {lat.doubleValue(), lon.doubleValue()};
    }

    private static int integer(
            Map<String, ?> input, String field, int fallback, int min, int max) {
        Object value = input.get(field);
        if (value == null) return fallback;
        if (!(value instanceof Number number) || number.doubleValue() != number.intValue()
                || number.intValue() < min || number.intValue() > max) {
            throw invalid(field + " must be a whole number from " + min + " to " + max);
        }
        return number.intValue();
    }

    private static String text(Map<String, ?> input, String field) {
        Object value = input.get(field);
        return value == null ? "" : value.toString().trim();
    }

    private static ResponseStatusException invalid(String message) {
        return new ResponseStatusException(HttpStatus.UNPROCESSABLE_ENTITY, message);
    }
}
