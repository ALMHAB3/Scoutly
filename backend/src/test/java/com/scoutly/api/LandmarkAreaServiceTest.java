package com.scoutly.api;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyBoolean;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.times;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import com.scoutly.api.OpenTripMapAttractionService.SearchOutcome;
import java.time.Duration;
import java.util.ArrayDeque;
import java.util.ArrayList;
import java.util.Deque;
import java.util.HashMap;
import java.util.HashSet;
import java.util.List;
import java.util.Map;
import java.util.function.Supplier;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.http.HttpStatus;
import org.springframework.web.server.ResponseStatusException;

class LandmarkAreaServiceTest {
    private static final Duration MONTH = Duration.ofDays(30);
    private static final LibyanPlaces.Place NALUT = LibyanPlaces.resolve("Nalut");

    private record Later(Runnable task, Duration after) {}

    private final LandmarkProvider provider = mock(LandmarkProvider.class);
    private final LandmarkCatalogService catalog = mock(LandmarkCatalogService.class);
    private final Deque<Later> background = new ArrayDeque<>();
    private final Map<String, Map<String, Object>> saved = new HashMap<>();
    private final Map<String, Duration> savedFor = new HashMap<>();
    private final Map<String, Map<String, Object>> expired = new HashMap<>();
    private final LandmarkAreaService areas = service(true);

    private LandmarkAreaService service(boolean warmUp) {
        return new LandmarkAreaService(provider, catalog, null,
                new FeaturedLandmarkService.DatabaseAccess() {
                    @Override
                    public <T> T run(Supplier<T> work) {
                        return work.get();
                    }
                }, (task, after) -> background.add(new Later(task, after)), warmUp);
    }

    @BeforeEach
    void setUp() {
        when(catalog.cacheKey(any())).thenAnswer(call -> new java.util.TreeMap<String, Object>(
                call.<Map<String, Object>>getArgument(0)).toString());
        when(catalog.cachedArea(any(), anyBoolean())).thenAnswer(call -> {
            Map<String, Object> area = saved.get(call.<String>getArgument(0));
            return area == null && call.<Boolean>getArgument(1)
                    ? expired.get(call.<String>getArgument(0)) : area;
        });
        when(catalog.freshAreas(any())).thenAnswer(call -> {
            var fresh = new HashSet<String>(call.<java.util.Collection<String>>getArgument(0));
            fresh.retainAll(saved.keySet());
            return fresh;
        });
        when(catalog.persistAndCanonicalize(any())).thenAnswer(call -> call.getArgument(0));
        org.mockito.Mockito.doAnswer(call -> {
            saved.put(call.getArgument(0), call.getArgument(2));
            savedFor.put(call.getArgument(0), call.getArgument(3));
            return null;
        }).when(catalog).cacheArea(any(), any(), any(), any());
        providerAnswers(outcome(0, "Fort", "Museum"));
    }

    private void providerAnswers(SearchOutcome first, SearchOutcome... next) {
        when(provider.searchAttractionsWithStatus(any(), any(), any(), any(), any(), any(),
                any(), any(), any(), any(), any())).thenReturn(first, next);
    }

    private void verifySearches(int count) {
        verify(provider, times(count)).searchAttractionsWithStatus(any(), any(), any(), any(),
                any(), any(), any(), any(), any(), any(), any());
    }

    private static SearchOutcome outcome(int missingDetails, String... names) {
        List<Map<String, Object>> places = java.util.Arrays.stream(names)
                .map(name -> Map.<String, Object>of("id", name, "name", name)).toList();
        return new SearchOutcome(places, true, places.size() + missingDetails, Map.of(),
                List.of(), List.of(), places.size(), missingDetails);
    }

    private static LandmarkAreaService.Area nalut(String city, String country, String language) {
        return LandmarkAreaService.Area.around(
                city, country, language, "", NALUT.latitude(), NALUT.longitude());
    }

    private static List<?> names(Map<String, Object> area) {
        return ((List<?>) area.get("attractions")).stream()
                .map(place -> ((Map<?, ?>) place).get("name")).toList();
    }

    /** Runs what is waiting in the background, without what that adds. */
    private void runWaiting() {
        List<Later> waiting = new ArrayList<>(background);
        background.clear();
        waiting.forEach(later -> later.task().run());
    }

    @Test
    void theReplyDoesNotWaitForTheDatabase() {
        assertEquals(List.of("Fort", "Museum"),
                names(areas.find(nalut("Nalut", "LY", "en"))));
        verify(catalog, never()).persistAndCanonicalize(any());

        // The next page of the same search, before the save.
        assertEquals(List.of("Fort", "Museum"),
                names(areas.find(nalut("Nalut", "LY", "en"))));
        verifySearches(1);
        assertEquals(1, background.size());

        runWaiting();
        verify(catalog).persistAndCanonicalize(any());
        assertEquals(List.of(MONTH), List.copyOf(savedFor.values()));

        areas.find(nalut("Nalut", "LY", "en"));
        verifySearches(1);
        assertTrue(background.isEmpty());
    }

    @Test
    void anIncompleteResultIsNotSavedButCompletedInTheBackground() {
        providerAnswers(outcome(5, "Fort"), outcome(0, "Fort", "Museum"));

        assertEquals(List.of("Fort"), names(areas.find(nalut("Nalut", "LY", "en"))));
        runWaiting();
        assertTrue(saved.isEmpty());
        assertEquals(1, background.size());
        assertTrue(background.getFirst().after().toSeconds() >= 30);

        runWaiting();
        assertEquals(List.of("Fort", "Museum"), names(saved.values().iterator().next()));
        assertEquals(List.of("Fort", "Museum"),
                names(areas.find(nalut("Nalut", "LY", "en"))));
        verifySearches(2);
        assertTrue(background.isEmpty());
    }

    @Test
    void aResultThatStaysIncompleteIsNeverSaved() {
        providerAnswers(outcome(5, "Fort"));

        areas.find(nalut("Nalut", "LY", "en"));
        for (int run = 0; run < 10; run++) runWaiting();

        assertTrue(background.isEmpty());
        assertTrue(saved.isEmpty());
        verifySearches(4);
        // A later search tries again.
        areas.find(nalut("Nalut", "LY", "en"));
        verifySearches(5);
        assertEquals(1, background.size());
    }

    @Test
    void aFewRecordsThatTheProviderCanNeverReadDoNotKeepACitySlow() {
        providerAnswers(outcome(2, "Fort"));

        areas.find(nalut("Nalut", "LY", "en"));
        for (int run = 0; run < 10; run++) runWaiting();

        assertEquals(List.of(Duration.ofDays(1)), List.copyOf(savedFor.values()));
    }

    @Test
    void photosThatAreStillExpectedKeepAResultFromBeingSaved() {
        providerAnswers(new SearchOutcome(List.of(Map.of("id", "Fort", "name", "Fort")),
                true, 1, Map.of(), List.of(),
                List.of("Some landmark photos could not be loaded."), 1));

        areas.find(nalut("Nalut", "LY", "en"));
        for (int run = 0; run < 10; run++) runWaiting();

        assertTrue(saved.isEmpty());
    }

    @Test
    void anExpiredAreaAnswersAtOnceAndIsRenewedInTheBackground() {
        areas.find(nalut("Nalut", "LY", "en"));
        runWaiting();
        expired.putAll(saved);
        saved.clear();
        providerAnswers(outcome(0, "Fort", "Museum", "Mosque"));

        assertEquals(List.of("Fort", "Museum"),
                names(areas.find(nalut("Nalut", "LY", "en"))));
        areas.find(nalut("Nalut", "LY", "en"));
        assertEquals(1, background.size());

        runWaiting();
        assertEquals(List.of("Fort", "Museum", "Mosque"),
                names(areas.find(nalut("Nalut", "LY", "en"))));
        verifySearches(2);
    }

    @Test
    void oneSavedCityServesEveryLanguageAndSpelling() {
        areas.find(nalut("Nalut", "LY", "en"));
        runWaiting();

        areas.find(nalut("نالوت", "ليبيا", "ar"));
        areas.find(nalut("نالوت", "", "ar"));
        verifySearches(1);
    }

    /** As the provider describes them: the kinds decide the category. */
    private static Map<String, Object> place(String name, String category, String... kinds) {
        return Map.of("id", name, "xid", name, "name", name, "category", category,
                "tags", List.of(kinds));
    }

    private static final List<Map<String, Object>> KNOWN_KINDS = List.of(
            place("Fort", "historical", "historic", "fortifications"),
            place("Mosque", "architecture", "architecture", "historic_architecture"),
            place("Museum", "museum", "museums", "history_museums"),
            place("Spring", "natural", "natural", "natural_springs"));

    /** {@code unread} landmarks are beyond what the provider is asked about. */
    private static SearchOutcome known(int unread) {
        return new SearchOutcome(KNOWN_KINDS, true, KNOWN_KINDS.size() + 6 + unread,
                Map.of("business", 4, "no_identity", 2), List.of(), List.of(),
                KNOWN_KINDS.size());
    }

    private static LandmarkAreaService.Area nalut(String category) {
        return LandmarkAreaService.Area.around("نالوت", "ليبيا", "ar", category,
                NALUT.latitude(), NALUT.longitude());
    }

    @Test
    void theCategoriesOfACityComeFromItsLandmarks() {
        providerAnswers(known(0));
        areas.find(nalut("Nalut", "LY", "en"));

        // Also before the city is saved.
        assertEquals(List.of("Museum"), names(areas.find(nalut("museum"))));
        runWaiting();

        Map<String, List<String>> expected = Map.of(
                "historical", List.of("Fort"),
                "architecture", List.of("Mosque"),
                "museum", List.of("Museum"),
                "natural", List.of("Spring"),
                "landmark", List.of("Fort", "Mosque", "Museum"),
                "beach", List.of(),
                "cafe", List.of());
        expected.forEach((category, landmarks) -> {
            Map<String, Object> area = areas.find(nalut(category));
            assertEquals(landmarks, names(area), category);
            assertEquals(true, area.get("city_found"));
        });
        verifySearches(1);
        assertTrue(background.isEmpty());
    }

    @Test
    void aCategoryOfACityWithMoreLandmarksIsShownAtOnceAndCompletedInTheBackground() {
        providerAnswers(known(30), new SearchOutcome(
                List.of(place("Museum", "museum", "museums"),
                        place("Small museum", "museum", "museums")),
                true, 2, Map.of(), List.of(), List.of(), 2));
        areas.find(nalut("Nalut", "LY", "en"));
        runWaiting();

        assertEquals(List.of("Museum"), names(areas.find(nalut("museum"))));
        areas.find(nalut("museum"));
        verifySearches(1);
        assertEquals(1, background.size());

        runWaiting();
        verify(provider).searchAttractionsWithStatus(any(), any(), any(), eq("museum"),
                any(), any(), any(), any(), any(), any(), any());
        assertEquals(List.of("Museum", "Small museum"),
                names(areas.find(nalut("museum"))));
        verifySearches(2);
        assertTrue(background.isEmpty());
    }

    @Test
    void aFullPageOfTheProviderMayNotBeAll() {
        providerAnswers(new SearchOutcome(KNOWN_KINDS, true, 250,
                Map.of("no_identity", 246), List.of(), List.of(), KNOWN_KINDS.size()));
        areas.find(nalut("Nalut", "LY", "en"));
        runWaiting();

        assertEquals(List.of("Museum"), names(areas.find(nalut("museum"))));
        assertEquals(1, background.size());
    }

    @Test
    void aCategoryOfAPlaceThatNobodySearchedIsAskedFor() {
        providerAnswers(new SearchOutcome(List.of(KNOWN_KINDS.get(2)), true, 1,
                Map.of(), List.of(), List.of(), 1));

        assertEquals(List.of("Museum"), names(areas.find(nalut("museum"))));
        verifySearches(1);
        runWaiting();
        assertEquals(List.of("Museum"), names(areas.find(nalut("museum"))));
        verifySearches(1);
    }

    @Test
    void anExpiredCityStillAnswersForItsCategoriesAndIsRenewed() {
        providerAnswers(known(0));
        areas.find(nalut("Nalut", "LY", "en"));
        runWaiting();
        expired.putAll(saved);
        saved.clear();

        assertEquals(List.of("Museum"), names(areas.find(nalut("museum"))));
        verifySearches(1);
        runWaiting();
        verifySearches(2);
        assertEquals(1, saved.size());
    }

    @Test
    void everyCityIsPreparedBeforeAnyoneSearchesIt() {
        areas.find(nalut("Nalut", "LY", "en"));
        runWaiting();

        areas.prepareCities();
        for (int run = 0; run < 100 && !background.isEmpty(); run++) runWaiting();

        verifySearches(LibyanPlaces.CITIES.size());
        assertEquals(LibyanPlaces.CITIES.size(), saved.size());
        for (LibyanPlaces.Place city : LibyanPlaces.CITIES) {
            areas.find(LandmarkAreaService.Area.around(city.nameAr(), "LY", "ar", "",
                    city.latitude(), city.longitude()));
        }
        verifySearches(LibyanPlaces.CITIES.size());

        // A restart finds them all.
        service(true).prepareCities();
        runWaiting();
        assertTrue(background.isEmpty());
        verifySearches(LibyanPlaces.CITIES.size());
    }

    @Test
    void aCityThatFailsIsTriedAgainLaterAndDoesNotStopTheOthers() {
        when(provider.searchAttractionsWithStatus(any(), any(), any(), any(), any(), any(),
                any(), any(), any(), any(), any()))
                .thenThrow(new ResponseStatusException(HttpStatus.SERVICE_UNAVAILABLE))
                .thenReturn(outcome(0, "Fort"));

        areas.prepareCities();
        runWaiting();
        assertTrue(background.getFirst().after().toMinutes() >= 5);
        for (int run = 0; run < 100 && !background.isEmpty(); run++) runWaiting();

        assertEquals(LibyanPlaces.CITIES.size(), saved.size());
    }

    @Test
    void citiesAreNotPreparedWhenThatIsTurnedOff() {
        service(false).prepareCities();
        assertTrue(background.isEmpty());
    }

    @Test
    void aFailedSearchIsReportedAndCanBeRepeated() {
        when(provider.searchAttractionsWithStatus(any(), any(), any(), any(), any(), any(),
                any(), any(), any(), any(), any()))
                .thenThrow(new ResponseStatusException(HttpStatus.SERVICE_UNAVAILABLE))
                .thenReturn(outcome(0, "Fort"));

        assertThrows(ResponseStatusException.class,
                () -> areas.find(nalut("Nalut", "LY", "en")));
        assertEquals(List.of("Fort"), names(areas.find(nalut("Nalut", "LY", "en"))));
        assertFalse(background.isEmpty());
    }

    @Test
    void aCategoryThatTheProviderDoesNotHaveIsAnEmptyArea() {
        providerAnswers(new SearchOutcome(List.of(), null, 0, Map.of(), List.of(),
                List.of("OpenTripMap does not provide this category."), 0));

        assertEquals(List.of(), names(areas.find(nalut("Nalut", "LY", "en"))));
        runWaiting();
        assertEquals(1, saved.size());
    }

    @Test
    void theRatingFilterOfTheMapIsKept() {
        providerAnswers(new SearchOutcome(List.of(
                Map.of("id", "Fort", "name", "Fort", "rating", 3),
                Map.of("id", "Well", "name", "Well", "rating", 1)),
                true, 2, Map.of(), List.of(), List.of(), 2));

        assertEquals(List.of("Fort"), names(areas.find(new LandmarkAreaService.Area(
                "viewport", "", "", "en", "", null, null, 31.0, 10.0, 32.0, 11.0, null, 8, 2))));
        runWaiting();
        assertEquals(List.of("Fort"), names(saved.values().iterator().next()));
        verify(catalog).persistAndCanonicalize(eq(List.of(
                Map.of("id", "Fort", "name", "Fort", "rating", 3),
                Map.of("id", "Well", "name", "Well", "rating", 1))));
    }
}
