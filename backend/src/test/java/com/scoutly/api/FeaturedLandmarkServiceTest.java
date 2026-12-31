package com.scoutly.api;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyBoolean;
import static org.mockito.ArgumentMatchers.anyDouble;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.timeout;
import static org.mockito.Mockito.times;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import java.time.Duration;
import java.util.HashSet;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.http.HttpStatus;
import org.springframework.web.server.ResponseStatusException;

class FeaturedLandmarkServiceTest {
    private static final int CITY_COUNT = LibyanPlaces.CITIES.size();

    private final OpenTripMapAttractionService provider =
            mock(OpenTripMapAttractionService.class);
    private final LandmarkCatalogService catalog = mock(LandmarkCatalogService.class);
    private final FeaturedLandmarkService service = new FeaturedLandmarkService(
            provider, catalog, LandmarkDataset.empty(), false, Duration.ofSeconds(5),
            new FeaturedLandmarkService.DatabaseAccess() {
                @Override
                public <T> T run(java.util.function.Supplier<T> work) {
                    return work.get();
                }
            });

    @BeforeEach
    void setUp() {
        when(catalog.cacheKey(any())).thenAnswer(call ->
                String.valueOf(call.<Map<String, ?>>getArgument(0).get("city")));
        when(catalog.persistAndCanonicalize(any())).thenAnswer(call -> call.getArgument(0));
        when(provider.topLandmarksNear(anyDouble(), anyDouble())).thenAnswer(call -> {
            double latitude = call.getArgument(0);
            double longitude = call.getArgument(1);
            return outcome(List.of(
                    place(latitude, longitude, "A", "https://example.com/a.jpg"),
                    place(latitude, longitude, "B", "https://example.com/b.jpg"),
                    place(latitude, longitude, "C", null)), List.of());
        });
    }

    private static OpenTripMapAttractionService.SearchOutcome outcome(
            List<Map<String, Object>> places, List<String> warnings) {
        return new OpenTripMapAttractionService.SearchOutcome(
                places, true, places.size(), Map.of(), List.of(), warnings, places.size());
    }

    private static Map<String, Object> place(
            double latitude, double longitude, String name, String image) {
        Map<String, Object> place = new LinkedHashMap<>();
        place.put("id", name + latitude);
        place.put("name", name);
        place.put("city", "");
        place.put("latitude", latitude);
        place.put("longitude", longitude);
        place.put("image_url", image);
        return place;
    }

    private void loadAllCities() {
        service.featured(1, List.of());
        verify(catalog, timeout(5_000).times(CITY_COUNT)).cacheArea(any(), any(), any());
    }

    @Test
    void takesOneLandmarkWithAPhotoFromEachCityBeforeASecond() {
        loadAllCities();

        List<Map<String, Object>> places = service.featured(CITY_COUNT, List.of());

        Set<Object> cities = new HashSet<>();
        places.forEach(place -> {
            cities.add(place.get("city"));
            assertTrue(place.get("image_url") != null);
        });
        assertEquals(CITY_COUNT, places.size());
        assertEquals(CITY_COUNT, cities.size());
        assertTrue(places.stream().allMatch(place -> place.get("city_ar") != null));
    }

    @Test
    void changesTheSelectionBetweenCallsWithoutNewProviderRequests() {
        loadAllCities();

        Set<Object> selections = new HashSet<>();
        for (int i = 0; i < 5; i++) {
            selections.add(service.featured(8, List.of()).stream()
                    .map(place -> place.get("id")).toList());
        }

        assertTrue(selections.size() > 1);
        verify(provider, times(CITY_COUNT)).topLandmarksNear(anyDouble(), anyDouble());
    }

    @Test
    void leavesOutPlacesThatOnlyTheMapKnows() {
        Map<String, Object> unknown = place(32.9, 13.18, "Gasr Zagret", null);
        unknown.put("source_provider", "opentripmap");
        when(catalog.cachedArea(any(), eq(false))).thenReturn(Map.of("attractions",
                List.of(unknown, place(32.9, 13.18, "Stored", "https://example.com/s.jpg"))));

        assertEquals(List.of("Stored"), service.featured(5, List.of()).stream()
                .map(place -> place.get("name")).toList());
    }

    @Test
    void anIncompleteCityIsNotSaved() {
        when(provider.topLandmarksNear(anyDouble(), anyDouble())).thenReturn(
                new OpenTripMapAttractionService.SearchOutcome(
                        List.of(place(32.9, 13.18, "A", "https://example.com/a.jpg")),
                        true, 2, Map.of(), List.of(), List.of(), 1, 1));

        service.featured(1, List.of());

        verify(catalog, timeout(5_000).times(CITY_COUNT)).persistAndCanonicalize(any());
        verify(catalog, never()).cacheArea(any(), any(), any());
    }

    @Test
    void usesStoredCitiesWithoutAskingTheProvider() {
        when(catalog.cachedArea(any(), eq(false))).thenReturn(Map.of("attractions",
                List.of(place(32.9, 13.18, "Stored", "https://example.com/s.jpg"))));

        assertEquals("Stored", service.featured(5, List.of()).getFirst().get("name"));

        verify(provider, never()).topLandmarksNear(anyDouble(), anyDouble());
    }

    @Test
    void showsCuratedLandmarksWhenTheProviderIsUnavailable() {
        when(provider.topLandmarksNear(anyDouble(), anyDouble()))
                .thenThrow(new ResponseStatusException(HttpStatus.SERVICE_UNAVAILABLE));
        when(catalog.cachedArea(any(), anyBoolean())).thenReturn(null);
        Map<String, Object> curated = place(0, 0, "Cyrene", "https://example.com/c.jpg");
        curated.put("country", "Libya");
        curated.put("city", "Shahhat");
        Map<String, Object> foreign = place(0, 0, "Petra", "https://example.com/p.jpg");
        foreign.put("country", "Jordan");

        List<Map<String, Object>> places = service.featured(10, List.of(curated, foreign));

        assertEquals(1, places.size());
        assertEquals("قورينا", places.getFirst().get("name_ar"));
        verify(catalog, never()).cacheArea(any(), any(), any());
    }

    @Test
    void theDatasetFillsTheMixWhileTheProviderIsUnavailable() {
        FeaturedLandmarkService withDataset = new FeaturedLandmarkService(
                provider, catalog, new LandmarkDataset(), false, Duration.ofMillis(10),
                new FeaturedLandmarkService.DatabaseAccess() {
                    @Override
                    public <T> T run(java.util.function.Supplier<T> work) {
                        return work.get();
                    }
                });
        when(provider.topLandmarksNear(anyDouble(), anyDouble()))
                .thenThrow(new ResponseStatusException(HttpStatus.SERVICE_UNAVAILABLE));

        List<Map<String, Object>> places = withDataset.featured(20, List.of());

        assertEquals(20, places.size());
        Set<Object> cities = new HashSet<>();
        places.forEach(place -> {
            cities.add(place.get("city"));
            assertTrue(place.get("image_url") != null);
        });
        assertEquals(20, cities.size());
    }
}
