package com.scoutly.api;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertNotEquals;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertTrue;

import java.math.BigDecimal;
import java.time.DayOfWeek;
import java.time.LocalDate;
import java.time.LocalTime;
import java.util.ArrayList;
import java.util.Collections;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Random;
import java.util.Set;
import org.junit.jupiter.api.Test;

class ItineraryPlannerServiceTest {
    private static final LocalDate MONDAY = LocalDate.of(2030, 1, 7);
    private static final LibyanPlaces.Place MISRATA = LibyanPlaces.resolve("Misrata");

    private final ItineraryPlannerService planner = new ItineraryPlannerService();
    private final LandmarkDataset dataset = new LandmarkDataset();

    // Helpers -----------------------------------------------------------------

    private static final class Ask {
        private int days = 1;
        private LocalDate start;
        private String from = "09:00";
        private String to = "18:00";
        private List<String> interests = List.of("history", "beaches");
        private String budget = "balanced";
        private String pace = "balanced";
        private List<String> include = List.of();
        private List<String> exclude = List.of();
        private LibyanPlaces.Place centre = MISRATA;
        private int radius = 25_000;

        ItineraryPlannerService.Request request() {
            LocalTime dayStart = LocalTime.parse(from);
            return new ItineraryPlannerService.Request(centre.city(), centre.nameAr(), days,
                    start, dayStart, dayStart, LocalTime.parse(to), centre.latitude(),
                    centre.longitude(), false, interests, budget, pace, include, exclude,
                    radius);
        }
    }

    private static Ask ask() {
        return new Ask();
    }

    /** A place {@code km} east of the start point. */
    private static ItineraryPlannerService.Place place(
            String id, String category, double km, LandmarkDataset.OpeningHours hours) {
        double degrees = km / (111.195 * Math.cos(Math.toRadians(MISRATA.latitude())));
        return new ItineraryPlannerService.Place(id, "Place " + id, "مكان " + id,
                MISRATA.latitude(), MISRATA.longitude() + degrees, category, null,
                List.of("https://example.invalid/" + id), hours, null, null, null,
                Set.of(LibyanPlaces.key("Place " + id)));
    }

    private static LandmarkDataset.OpeningHours daily(String opens, String closes) {
        Map<DayOfWeek, LandmarkDataset.Hours> days = new LinkedHashMap<>();
        for (DayOfWeek day : DayOfWeek.values()) {
            days.put(day, new LandmarkDataset.Hours(
                    LocalTime.parse(opens), LocalTime.parse(closes)));
        }
        return new LandmarkDataset.OpeningHours(days, "https://example.invalid/hours");
    }

    private Map<String, Object> plan(Ask ask, ItineraryPlannerService.Place... places) {
        return planner.plan(ask.request(), List.of(places), List.of(),
                RoadRouteService::estimatedTable);
    }

    private Map<String, Object> planCity(Ask ask) {
        return planner.plan(ask.request(),
                dataset.locatedNear(ask.centre.latitude(), ask.centre.longitude(), ask.radius),
                dataset.unlocatedNear(ask.centre.city(), ask.centre.latitude(),
                        ask.centre.longitude(), ask.radius),
                RoadRouteService::estimatedTable);
    }

    @SuppressWarnings("unchecked")
    private static List<Map<String, Object>> list(Object value) {
        return (List<Map<String, Object>>) value;
    }

    private static List<Map<String, Object>> stops(Map<String, Object> plan) {
        return list(plan.get("days")).stream()
                .flatMap(day -> list(day.get("stops")).stream()).toList();
    }

    private static List<Object> ids(List<Map<String, Object>> items) {
        return items.stream().map(item -> item.get("id")).toList();
    }

    private static List<Object> codes(Map<String, Object> plan) {
        return list(plan.get("warnings")).stream().map(item -> item.get("code")).toList();
    }

    private static int minutes(Object clock) {
        String[] parts = clock.toString().split(":");
        return Integer.parseInt(parts[0]) * 60 + Integer.parseInt(parts[1]);
    }

    /** Every day must be possible whatever the input was. */
    private static void assertFeasible(Map<String, Object> plan, String from, String to) {
        for (Map<String, Object> day : list(plan.get("days"))) {
            int time = minutes(from);
            for (Map<String, Object> stop : list(day.get("stops"))) {
                assertEquals(time + (Integer) stop.get("travel_minutes"),
                        minutes(stop.get("arrival")));
                assertTrue(minutes(stop.get("visit_start")) >= minutes(stop.get("arrival")));
                assertEquals(minutes(stop.get("visit_start"))
                        + (Integer) stop.get("visit_minutes"), minutes(stop.get("departure")));
                time = minutes(stop.get("departure"));
            }
            assertTrue(time <= minutes(to), day.toString());
        }
    }

    // Order -------------------------------------------------------------------

    @Test
    void findsTheKnownBestOrder() {
        // On a line at 1, 2, 3 and 4 km the best order simply follows the line.
        double[][] seconds = new double[5][5];
        int[] at = {0, 3, 1, 4, 2};
        for (int i = 0; i < 5; i++) {
            for (int j = 0; j < 5; j++) seconds[i][j] = Math.abs(at[i] - at[j]) * 60;
        }

        List<Integer> order = ItineraryPlannerService.shortestOrder(List.of(1, 2, 3, 4), seconds);

        assertEquals(List.of(2, 4, 1, 3), order);
        assertEquals(240, ItineraryPlannerService.travel(order, seconds));
    }

    @Test
    void theOrderIsNeverWorseThanTheInput() {
        Random random = new Random(7);
        for (int run = 0; run < 200; run++) {
            int count = 2 + random.nextInt(11); // both the exhaustive and the 2-opt search
            double[][] seconds = new double[count + 1][count + 1];
            for (double[] row : seconds) {
                for (int i = 0; i < row.length; i++) row[i] = random.nextInt(3600);
            }
            List<Integer> input = new ArrayList<>();
            for (int i = 1; i <= count; i++) input.add(i);
            Collections.shuffle(input, random);

            List<Integer> order = ItineraryPlannerService.shortestOrder(input, seconds);

            assertEquals(Set.copyOf(input), Set.copyOf(order));
            assertEquals(count, order.size());
            assertTrue(ItineraryPlannerService.travel(order, seconds)
                    <= ItineraryPlannerService.travel(input, seconds) + 1e-6);
        }
    }

    @Test
    void theSameRequestAlwaysGivesTheSamePlan() {
        Ask ask = ask();
        ask.days = 3;
        assertEquals(planCity(ask), planCity(ask));
        List<ItineraryPlannerService.Place> places = new ArrayList<>(
                dataset.locatedNear(MISRATA.latitude(), MISRATA.longitude(), 25_000));
        Map<String, Object> first = planner.plan(ask.request(), places, List.of(),
                RoadRouteService::estimatedTable);
        Collections.shuffle(places, new Random(3));
        assertEquals(first, planner.plan(ask.request(), places, List.of(),
                RoadRouteService::estimatedTable));
    }

    // Preferences -------------------------------------------------------------

    @Test
    void theWeightsAddUpToOne() {
        assertEquals(1.0, ItineraryPlannerService.WEIGHT_INTEREST
                + ItineraryPlannerService.WEIGHT_PROXIMITY
                + ItineraryPlannerService.WEIGHT_QUALITY
                + ItineraryPlannerService.WEIGHT_BUDGET
                + ItineraryPlannerService.WEIGHT_VARIETY, 1e-9);
    }

    @Test
    void oppositeProfilesGetDifferentPlansForReasonsTheScoreShows() {
        // The Green Mountain has ancient sites as well as coast and valleys.
        Ask historian = ask();
        historian.centre = LibyanPlaces.resolve("Shahhat");
        historian.radius = 45_000;
        historian.interests = List.of("history");
        historian.pace = "relaxed";
        historian.budget = "budget";
        Ask swimmer = ask();
        swimmer.centre = historian.centre;
        swimmer.radius = 45_000;
        swimmer.interests = List.of("beaches", "nature");
        swimmer.pace = "packed";
        swimmer.budget = "luxury";

        Map<String, Object> first = planCity(historian);
        Map<String, Object> second = planCity(swimmer);

        assertFeasible(first, "09:00", "18:00");
        assertFeasible(second, "09:00", "18:00");
        assertNotEquals(ids(stops(first)), ids(stops(second)));
        assertTrue(stops(first).stream().allMatch(stop ->
                "historical".equals(stop.get("category"))), ids(stops(first)).toString());
        assertTrue(stops(second).stream().filter(stop ->
                "natural".equals(stop.get("category"))
                        || "beach".equals(stop.get("category"))).count() >= 2,
                ids(stops(second)).toString());
        // The same place scores differently only through the traveler's interests.
        Map<?, ?> forHistorian = interestPart(first, "guide-cyrene");
        Map<?, ?> forSwimmer = interestPart(second, "guide-cyrene");
        assertEquals("history", forHistorian.get("matched"));
        assertTrue((Double) forHistorian.get("points") > (Double) forSwimmer.get("points"));
    }

    private static Map<?, ?> interestPart(Map<String, Object> plan, String id) {
        Map<String, Object> candidate = list(plan.get("candidates")).stream()
                .filter(item -> id.equals(item.get("id"))).findFirst().orElseThrow();
        return (Map<?, ?>) ((Map<?, ?>) candidate.get("score_breakdown")).get("interest");
    }

    @Test
    void thePaceLimitsTheStopsOfADay() {
        Ask ask = ask();
        ask.to = "23:00";
        ask.interests = List.of("culture");
        for (Map.Entry<String, Integer> pace : Map.of(
                "relaxed", 3, "balanced", 4, "packed", 6).entrySet()) {
            ask.pace = pace.getKey();
            assertEquals(pace.getValue(), stops(planCity(ask)).size());
        }
    }

    @Test
    void theFeeCountsOnlyWhenItIsKnown() {
        ItineraryPlannerService.Place free = place("a", "historical", 1, null);
        ItineraryPlannerService.Place paid = new ItineraryPlannerService.Place(
                "b", "Place b", "مكان b", free.latitude(), free.longitude(), "historical",
                null, free.sources(), null, null, null, new BigDecimal("5"), Set.of("place b"));

        Map<String, Object> plan = plan(ask(), free, paid);

        Map<?, ?> unknown = budgetPart(plan, "a");
        Map<?, ?> known = budgetPart(plan, "b");
        assertEquals("no_data", unknown.get("status"));
        assertNull(unknown.get("value"));
        assertEquals(0.833, known.get("value"));
        Map<?, ?> totals = (Map<?, ?>) plan.get("totals");
        assertEquals(new BigDecimal("5"), totals.get("known_entry_fees"));
        assertEquals(1L, totals.get("stops_without_known_fee"));
        assertTrue(codes(plan(ask(), free)).contains("BUDGET_NO_DATA"));
    }

    private static Map<?, ?> budgetPart(Map<String, Object> plan, String id) {
        return (Map<?, ?>) ((Map<?, ?>) stops(plan).stream()
                .filter(stop -> id.equals(stop.get("id"))).findFirst().orElseThrow()
                .get("score_breakdown")).get("budget");
    }

    @Test
    void interestsWithoutDataAreReportedNotGuessed() {
        Ask ask = ask();
        ask.interests = List.of("food", "history");
        Map<String, Object> plan = plan(ask, place("a", "historical", 1, null));
        assertTrue(codes(plan).contains("INTEREST_NO_DATA"));
        assertEquals(List.of(Map.of("name", "food", "status", "no_data"),
                        Map.of("name", "history", "status", "used")),
                ((Map<?, ?>) plan.get("preferences")).get("interests"));
    }

    @Test
    void includedPlacesComeFirstAndExcludedOnesNever() {
        Ask ask = ask();
        ask.pace = "relaxed";
        ask.include = List.of("Place far", "Atlantis");
        ask.exclude = List.of("Place b");
        Map<String, Object> plan = plan(ask,
                place("a", "historical", 1, null), place("b", "historical", 1.1, null),
                place("c", "historical", 2, null), place("d", "historical", 3, null),
                place("far", "beach", 20, null));
        List<Object> chosen = ids(stops(plan));
        assertTrue(chosen.contains("far"));
        assertFalse(chosen.contains("b"));
        assertTrue(codes(plan).contains("INCLUDE_NOT_FOUND"));
    }

    // Opening hours and time --------------------------------------------------

    @Test
    void waitsOrChangesTheOrderToMeetTheOpeningHours() {
        Ask ask = ask();
        ask.start = MONDAY;
        // The near place opens after noon, so the shortest order does not work.
        Map<String, Object> plan = plan(ask,
                place("near", "historical", 1, daily("12:00", "18:00")),
                place("far", "beach", 10, null));

        assertEquals(List.of("far", "near"), ids(stops(plan)));
        assertEquals(true, list(plan.get("days")).getFirst().get("reordered_for_hours"));
        assertEquals("12:00", stops(plan).get(1).get("visit_start"));
        assertEquals("within_hours", stops(plan).get(1).get("hours_status"));
        assertEquals(List.of(), plan.get("dropped"));
        assertFeasible(plan, "09:00", "18:00");
    }

    @Test
    void dropsAPlaceThatIsClosedAtEveryPossibleArrival() {
        Ask ask = ask();
        ask.start = MONDAY;
        Map<String, Object> plan = plan(ask,
                place("a", "historical", 1, null),
                place("early", "historical", 2, daily("05:00", "08:00")));

        assertEquals(List.of("a"), ids(stops(plan)));
        Map<String, Object> dropped = list(plan.get("dropped")).getFirst();
        assertEquals("early", dropped.get("id"));
        assertEquals("CLOSED_AT_ARRIVAL", dropped.get("code"));
        assertEquals("partial", plan.get("status"));
    }

    @Test
    void aPlaceClosedOnTheTripDayIsNotUsed() {
        Ask ask = ask();
        ask.start = MONDAY;
        LandmarkDataset.OpeningHours fridays = new LandmarkDataset.OpeningHours(
                Map.of(DayOfWeek.FRIDAY, new LandmarkDataset.Hours(null, LocalTime.of(13, 0))),
                "https://example.invalid/hours");
        ItineraryPlannerService.Place market = place("market", "landmark", 1, fridays);

        Map<String, Object> monday = plan(ask, market, place("a", "historical", 1, null));
        assertEquals("CLOSED_ON_TRIP_DAYS",
                list(monday.get("dropped")).getFirst().get("code"));

        ask.days = 5; // Friday is the last of them.
        Map<String, Object> week = plan(ask, market, place("a", "historical", 1, null));
        Map<String, Object> friday = list(week.get("days")).stream()
                .filter(day -> ids(list(day.get("stops"))).contains("market"))
                .findFirst().orElseThrow();
        assertEquals("2030-01-11", friday.get("date"));
        assertTrue(codes(week).contains("OPENING_TIME_UNKNOWN"));

        ask.start = null; // Without a date nobody knows whether it is a Friday.
        assertTrue(codes(plan(ask, market)).contains("HOURS_DEPEND_ON_DAY"));
    }

    @Test
    void aShortDayKeepsTheBestPlacesThatFit() {
        Ask ask = ask();
        ask.to = "11:00";
        Map<String, Object> plan = plan(ask,
                place("a", "historical", 1, null), place("b", "historical", 2, null),
                place("c", "beach", 3, null));
        assertEquals(List.of("a"), ids(stops(plan)));
        assertTrue(list(plan.get("dropped")).stream()
                .allMatch(item -> "DAY_TOO_SHORT".equals(item.get("code"))));
        assertFeasible(plan, "09:00", "11:00");

        ask.to = "09:20";
        Map<String, Object> none = plan(ask, place("a", "historical", 1, null));
        assertEquals("empty", none.get("status"));
        assertEquals(List.of(), none.get("days"));
        assertTrue(codes(none).contains("NO_PLACES"));
    }

    @Test
    void tooFewPlacesMakeAShorterPlanThatSaysSo() {
        Ask ask = ask();
        ask.days = 3;
        Map<String, Object> plan = plan(ask, place("a", "historical", 1, null));
        assertEquals(1, stops(plan).size());
        assertEquals(1, list(plan.get("days")).size());
        assertEquals("partial", plan.get("status"));
        assertTrue(codes(plan).contains("INTEREST_PLACES_RAN_OUT"));
    }

    @Test
    void unknownHoursAreAWarning() {
        Map<String, Object> plan = plan(ask(), place("a", "historical", 1, null));
        assertEquals("unknown", stops(plan).getFirst().get("hours_status"));
        Map<String, Object> warning = list(plan.get("warnings")).stream()
                .filter(item -> "CONFIRM_OPENING_HOURS".equals(item.get("code")))
                .findFirst().orElseThrow();
        assertEquals(List.of("a"), warning.get("places"));
    }

    @Test
    void placesWithoutAnExactLocationAreListedButNotScheduled() {
        Map<String, Object> plan = planner.plan(ask().request(), List.of(),
                List.of(new ItineraryPlannerService.Unlocated("x", "Lighthouse", "منارة")),
                points -> {
                    throw new AssertionError("nothing to route");
                });
        assertEquals("empty", plan.get("status"));
        assertEquals(List.of("x"), ids(list(plan.get("not_scheduled"))));
        assertTrue(codes(plan).contains("NO_EXACT_LOCATIONS"));
        assertNull(plan.get("travel_source"));

        assertTrue(ids(list(planCity(ask()).get("not_scheduled")))
                .contains("guide-misrata-qasr-ahmed-lighthouse"));
    }

    @Test
    void daysKeepNearbyPlacesTogether() {
        Ask ask = ask();
        ask.days = 2;
        ask.pace = "relaxed";
        Map<String, Object> plan = plan(ask,
                place("w1", "historical", -18, null), place("e1", "historical", 18, null),
                place("w2", "historical", -19, null), place("e2", "historical", 19, null),
                place("w3", "historical", -20, null), place("e3", "historical", 20, null));
        List<Set<Object>> days = list(plan.get("days")).stream()
                .map(day -> Set.copyOf(ids(list(day.get("stops"))))).toList();
        assertEquals(Set.of(Set.of("w1", "w2", "w3"), Set.of("e1", "e2", "e3")),
                Set.copyOf(days));
    }

    @Test
    void everyPlanOfTheBundledCitiesIsFeasible() {
        for (String city : List.of("Misrata", "Tripoli", "Benghazi", "Shahhat", "Ghadames")) {
            for (String pace : List.of("relaxed", "balanced", "packed")) {
                for (int days : new int[] {1, 2, 4}) {
                    Ask ask = ask();
                    ask.centre = LibyanPlaces.resolve(city);
                    ask.radius = 45_000;
                    ask.pace = pace;
                    ask.days = days;
                    ask.start = MONDAY.plusDays(2);
                    ask.interests = List.of("history", "nature");
                    Map<String, Object> plan = planCity(ask);
                    assertFeasible(plan, "09:00", "18:00");
                    List<Object> used = ids(stops(plan));
                    assertEquals(used.size(), Set.copyOf(used).size());
                }
            }
        }
    }

    @Test
    void daysAreNotFilledWithPlacesThatMatchNoInterest() {
        Ask ask = ask();
        ask.days = 3;
        ask.interests = List.of("beaches");
        List<ItineraryPlannerService.Place> places = new ArrayList<>();
        for (int i = 1; i <= 5; i++) places.add(place("beach" + i, "beach", 1 + i, null));
        for (int i = 1; i <= 9; i++) places.add(place("fort" + i, "historical", 0.1 * i, null));
        ask.to = "20:00";

        Map<String, Object> plan = plan(ask, places.toArray(ItineraryPlannerService.Place[]::new));

        assertEquals(5, stops(plan).size());
        assertTrue(stops(plan).stream().allMatch(stop -> "beach".equals(stop.get("category"))));
        // Five places need two days, not the three that were asked for.
        assertEquals(2, list(plan.get("days")).size());
        assertEquals("partial", plan.get("status"));
        Map<String, Object> warning = list(plan.get("warnings")).stream()
                .filter(item -> "INTEREST_PLACES_RAN_OUT".equals(item.get("code")))
                .findFirst().orElseThrow();
        assertTrue(((Map<?, ?>) warning.get("message")).get("en").toString()
                .contains("Only 5 places here match your interests, so the plan has 2 of 3 days"));

        // A place asked for by name stays, whatever the interests are.
        ask.include = List.of("Place fort1");
        assertTrue(ids(stops(plan(ask, places.toArray(ItineraryPlannerService.Place[]::new))))
                .contains("fort1"));
        // Without interests every kind of place is welcome.
        ask.include = List.of();
        ask.interests = List.of();
        assertEquals(12, stops(plan(ask,
                places.toArray(ItineraryPlannerService.Place[]::new))).size());
    }

    @Test
    void aCityWithNothingForTheInterestsGetsNoPlan() {
        Ask ask = ask();
        ask.interests = List.of("food");
        Map<String, Object> plan = plan(ask, place("a", "historical", 1, null));
        assertEquals("empty", plan.get("status"));
        assertTrue(codes(plan).contains("NO_MATCHING_PLACES"));
        assertTrue(codes(plan).contains("INTEREST_NO_DATA"));
    }

    @Test
    void aSpareDayIsUsedWhenTheStopsDoNotFitInFewer() {
        Ask ask = ask();
        ask.days = 2;
        ask.to = "12:00";
        Map<String, Object> plan = plan(ask,
                place("a", "beach", 1, null), place("b", "beach", 2, null));
        assertEquals(2, list(plan.get("days")).size());
        assertEquals(List.of(), plan.get("dropped"));
    }

    @Test
    void shoppingMeansMarketsAndHasNoDataOnlyWhereThereAreNone() {
        Ask ask = ask();
        ask.interests = List.of("shopping");
        ask.start = MONDAY.plusDays(4); // the Friday Market is open
        Map<String, Object> misrata = planCity(ask);
        assertEquals(Set.of("guide-misrata-souq-allaffa", "guide-misrata-friday-market"),
                Set.copyOf(ids(stops(misrata))));
        assertTrue(stops(misrata).stream()
                .allMatch(stop -> "market".equals(stop.get("category"))));
        assertFalse(codes(misrata).contains("INTEREST_NO_DATA"));

        ask.centre = LibyanPlaces.resolve("Ghadames");
        assertTrue(codes(planCity(ask)).contains("INTEREST_NO_DATA"));
    }

    @Test
    void parksAreForNatureLoversAndNotForHistoryLovers() {
        Set<String> parks = Set.of("guide-misrata-hilal-park", "guide-misrata-jawhara-park");
        Ask ask = ask();
        ask.interests = List.of("nature");
        assertTrue(ids(stops(planCity(ask))).containsAll(parks));

        // Even a long trip with room to spare does not send a history lover to a park.
        ask.interests = List.of("history");
        ask.pace = "packed";
        ask.days = 7;
        Map<String, Object> history = planCity(ask);
        assertFalse(stops(history).isEmpty());
        assertTrue(ids(stops(history)).stream().noneMatch(parks::contains));
    }
}
