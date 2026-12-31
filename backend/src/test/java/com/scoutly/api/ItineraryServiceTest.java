package com.scoutly.api;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.mockito.ArgumentMatchers.anyDouble;
import static org.mockito.ArgumentMatchers.anyInt;
import static org.mockito.ArgumentMatchers.contains;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.when;

import java.math.BigDecimal;
import java.time.Clock;
import java.time.Instant;
import java.time.ZoneId;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.mock.web.MockHttpServletRequest;
import org.springframework.web.server.ResponseStatusException;

class ItineraryServiceTest {
    private final JdbcTemplate jdbc = mock(JdbcTemplate.class);
    private final LandmarkCatalogService catalog = mock(LandmarkCatalogService.class);
    private final RoadRouteService roads = mock(RoadRouteService.class);
    private ItineraryService itineraries;

    @BeforeEach
    void setUp() {
        when(roads.travelTable(org.mockito.ArgumentMatchers.anyList())).thenAnswer(
                call -> RoadRouteService.estimatedTable(call.getArgument(0)));
        // 10:40 in Libya on Monday 7 January 2030.
        itineraries = new ItineraryService(jdbc, new LandmarkDataset(), catalog, roads,
                new ItineraryPlannerService(), Clock.fixed(
                        Instant.parse("2030-01-07T08:40:00Z"), ZoneId.of("Africa/Tripoli")));
    }

    private void saved(String budget, String pace, int days, String interests) {
        when(jdbc.queryForList(contains("travel_preferences"), eq(42L))).thenReturn(List.of(
                Map.of("budget_level", budget, "travel_pace", pace, "trip_duration_days", days,
                        "interests", interests, "preferred_destination", "Misrata")));
    }

    private Map<String, Object> plan(Map<String, ?> input) {
        return itineraries.plan(itineraries.prepare(42L, input));
    }

    @SuppressWarnings("unchecked")
    private static List<Map<String, Object>> list(Object value) {
        return (List<Map<String, Object>>) value;
    }

    private static List<Object> stopIds(Map<String, Object> plan) {
        return list(plan.get("days")).stream()
                .flatMap(day -> list(day.get("stops")).stream())
                .map(stop -> stop.get("id")).toList();
    }

    @Test
    void savedPreferencesFillTheGapsAndTheRequestWins() {
        saved("luxury", "relaxed", 2, "beaches");

        Map<?, ?> fromSaved = (Map<?, ?>) plan(Map.of()).get("preferences");
        assertEquals("luxury", fromSaved.get("budget"));
        assertEquals("relaxed", fromSaved.get("pace"));
        assertEquals(2, fromSaved.get("days"));
        assertEquals(Map.of("city", "saved", "budget", "saved", "pace", "saved",
                "days", "saved", "interests", "saved"), fromSaved.get("sources"));

        Map<?, ?> asked = (Map<?, ?>) plan(Map.of("city", "طرابلس", "pace", "packed",
                "days", 1, "interests", List.of("history"))).get("preferences");
        assertEquals("packed", asked.get("pace"));
        assertEquals(1, asked.get("days"));
        assertEquals(List.of(Map.of("name", "history", "status", "used")),
                asked.get("interests"));
        assertEquals("request", ((Map<?, ?>) asked.get("sources")).get("pace"));
        assertEquals("saved", ((Map<?, ?>) asked.get("sources")).get("budget"));
    }

    @Test
    void aChangedSavedPreferenceChangesTheNextPlan() {
        saved("balanced", "relaxed", 1, "history");
        List<Object> first = stopIds(plan(Map.of()));
        saved("balanced", "packed", 1, "beaches");
        List<Object> second = stopIds(plan(Map.of()));
        assertEquals(3, first.size());
        assertFalse(second.equals(first));
        assertTrue(second.stream().anyMatch(id -> id.toString().contains("beach")));
    }

    @Test
    void theCuratedCatalogAddsFeesAndNamesItsUnlocatedPlaces() {
        Map<String, Object> mosque = new HashMap<>(Map.of("id", 5L, "title", "Al-Aali Mosque",
                "name_ar", "الجامع العالي", "location", "Misrata, Libya",
                "working_hours", "8-12", "entry_fee", new BigDecimal("3.00")));
        Map<String, Object> other = new HashMap<>(Map.of("id", 6L, "title", "Old Market House",
                "name_ar", "بيت السوق", "location", "Misrata, Libya", "working_hours", ""));
        when(jdbc.queryForList(contains("tourist_monuments"))).thenReturn(List.of(mosque, other));

        Map<String, Object> plan = plan(Map.of("city", "Misrata",
                "interests", List.of("culture")));

        Map<String, Object> stop = list(list(plan.get("days")).getFirst().get("stops")).stream()
                .filter(item -> "guide-misrata-aali-mosque".equals(item.get("id")))
                .findFirst().orElseThrow();
        assertEquals(new BigDecimal("3.00"), stop.get("entry_fee"));
        assertEquals("8-12", stop.get("opening_hours_text"));
        // Free text is shown, never treated as checked hours.
        assertEquals("unknown", stop.get("hours_status"));
        assertTrue(list(plan.get("not_scheduled")).stream()
                .anyMatch(item -> "Old Market House".equals(item.get("name"))));
    }

    @Test
    void storedLandmarksAreUsedOnlyWhenTheyAreSourcedAndOpen() {
        Map<String, Object> sourced = stored("N1", "Example Fort", 32.36, 15.10, "Q12345");
        Map<String, Object> unsourced = stored("N2", "Nameless Ruin", 32.35, 15.10, "");
        Map<String, Object> closed = stored("N3", "Misrata War Museum", 32.34, 15.10, "Q678");
        Map<String, Object> bundled = stored("N4", "Old Mosque", 32.37667, 15.09673, "Q9");
        when(catalog.placesNear(anyDouble(), anyDouble(), anyInt()))
                .thenReturn(List.of(sourced, unsourced, closed, bundled));

        List<String> names = itineraries.prepare(42L, Map.of("city", "Misrata")).places()
                .stream().map(ItineraryPlannerService.Place::name).toList();

        assertTrue(names.contains("Example Fort"));
        assertFalse(names.contains("Nameless Ruin"));
        assertFalse(names.contains("Misrata War Museum"));
        assertFalse(names.contains("Old Mosque"));
    }

    @Test
    void placesThatOnlyTheMapKnowsAreNotPlannedAndPhotoLinksAreCorrected() {
        String refused = "https://upload.wikimedia.org/wikipedia/commons/thumb/c/c7/"
                + "Fort.jpg/266px-Fort.jpg";
        Map<String, Object> fort = stored("N1", "Example Fort", 32.36, 15.10, "Q12345");
        fort.put("image_url", refused);
        Map<String, Object> unknown = stored("N2", "Qaşr al Qāţiris", 32.34, 15.10, "Q678");
        unknown.put("source_provider", "opentripmap");
        when(catalog.placesNear(anyDouble(), anyDouble(), anyInt()))
                .thenReturn(List.of(fort, unknown));

        List<ItineraryPlannerService.Place> places =
                itineraries.prepare(42L, Map.of("city", "Misrata")).places();

        assertTrue(places.stream().noneMatch(place -> place.name().startsWith("Qaşr")));
        assertEquals(refused.replace("266px", "500px"), places.stream()
                .filter(place -> "Example Fort".equals(place.name()))
                .findFirst().orElseThrow().imageUrl());
    }

    private static Map<String, Object> stored(
            String id, String name, double latitude, double longitude, String wikidata) {
        return new HashMap<>(Map.of("id", id, "name", name, "latitude", latitude,
                "longitude", longitude, "category", "historical", "wikidata_id", wikidata));
    }

    @Test
    void startsFromTheTravelerOnlyWhenTheyAreNearTheCity() {
        Map<String, Object> near = plan(Map.of("city", "Misrata",
                "start_latitude", 32.40, "start_longitude", 15.05));
        assertEquals("user_location", ((Map<?, ?>) near.get("start")).get("source"));
        Map<String, Object> far = plan(Map.of("city", "Misrata",
                "start_latitude", 32.8872, "start_longitude", 13.1913));
        assertEquals("city_centre", ((Map<?, ?>) far.get("start")).get("source"));
        assertTrue(list(far.get("warnings")).stream()
                .anyMatch(item -> "START_TOO_FAR".equals(item.get("code"))));
    }

    @Test
    void aPlanForTodayDoesNotStartInThePast() {
        Map<String, Object> today = plan(Map.of(
                "city", "Misrata", "start_date", "2030-01-07"));
        assertEquals("10:45", list(today.get("days")).getFirst().get("starts_at"));
        assertEquals(HttpStatus.UNPROCESSABLE_ENTITY, assertThrows(ResponseStatusException.class,
                () -> plan(Map.of("city", "Misrata", "start_date", "2030-01-07",
                        "day_end", "10:30"))).getStatusCode());
    }

    @Test
    void rejectsInvalidInput() {
        for (Map<String, ?> input : List.<Map<String, ?>>of(
                Map.of(), Map.of("city", "Paris"),
                Map.of("city", "Misrata", "days", 0), Map.of("city", "Misrata", "days", 8),
                Map.of("city", "Misrata", "days", "two"), Map.of("city", "Misrata", "days", 1.5),
                Map.of("city", "Misrata", "pace", "fast"),
                Map.of("city", "Misrata", "budget", "cheap"),
                Map.of("city", "Misrata", "interests", List.of("war")),
                Map.of("city", "Misrata", "interests", "history"),
                Map.of("city", "Misrata", "start_date", "2030-01-06"),
                Map.of("city", "Misrata", "start_date", "tomorrow"),
                Map.of("city", "Misrata", "day_start", "9am"),
                Map.of("city", "Misrata", "day_start", "18:00", "day_end", "09:00"),
                Map.of("city", "Misrata", "radius_km", 200),
                Map.of("city", "Misrata", "start_latitude", 32.0),
                Map.of("city", "Misrata", "start_latitude", Double.NaN, "start_longitude", 15.0),
                Map.of("city", "Misrata", "include", List.of("x".repeat(121))))) {
            assertEquals(HttpStatus.UNPROCESSABLE_ENTITY, assertThrows(
                    ResponseStatusException.class, () -> plan(input),
                    input.toString()).getStatusCode());
        }
    }

    @Test
    void theEndpointHasAnHourlyLimitForEachAccount() {
        ItineraryController controller = new ItineraryController(itineraries);
        MockHttpServletRequest request = new MockHttpServletRequest();
        assertEquals(HttpStatus.UNAUTHORIZED, assertThrows(ResponseStatusException.class,
                () -> controller.plan(Map.of("city", "Misrata"), request)).getStatusCode());
        request.setAttribute("authUserId", 42L);
        for (int i = 0; i < ItineraryController.PLANS_PER_HOUR; i++) {
            assertEquals("itinerary", controller.plan(Map.of("city", "Misrata"), request)
                    .get("type"));
        }
        assertEquals(HttpStatus.TOO_MANY_REQUESTS, assertThrows(ResponseStatusException.class,
                () -> controller.plan(Map.of("city", "Misrata"), request)).getStatusCode());
        request.setAttribute("authUserId", 43L);
        controller.plan(Map.of("city", "Misrata"), request);
    }

    @Test
    void withoutAStatedNumberOfDaysOneDayIsPlannedAndThePlanSaysSo() {
        saved("balanced", "balanced", 7, "history"); // 7 is the column's default
        Map<String, Object> plan = plan(Map.of());
        Map<?, ?> preferences = (Map<?, ?>) plan.get("preferences");
        assertEquals(1, preferences.get("days"));
        assertEquals("default", ((Map<?, ?>) preferences.get("sources")).get("days"));
        assertTrue(list(plan.get("warnings")).stream()
                .anyMatch(item -> "DAYS_NOT_STATED".equals(item.get("code"))));

        Map<String, Object> week = plan(Map.of("days", 7));
        assertEquals(7, ((Map<?, ?>) week.get("preferences")).get("days"));
        assertFalse(list(week.get("warnings")).stream()
                .anyMatch(item -> "DAYS_NOT_STATED".equals(item.get("code"))));
    }

    @Test
    void anEmptyListOfInterestsMeansEveryKindOfPlaceAndNotTheSavedOnes() {
        saved("balanced", "packed", 1, "beaches");
        Map<String, Object> plan = plan(Map.of("days", 1, "interests", List.of()));
        Map<?, ?> preferences = (Map<?, ?>) plan.get("preferences");
        assertEquals(List.of(), preferences.get("interests"));
        assertEquals("request", ((Map<?, ?>) preferences.get("sources")).get("interests"));
        assertTrue(stopIds(plan).stream().anyMatch(id -> !id.toString().contains("beach")));
    }
}
