package com.scoutly.api;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertNotEquals;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertTrue;

import java.util.HashSet;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;
import org.junit.jupiter.api.Test;

class LandmarkDatasetTest {
    private static final LandmarkDataset.Area TRIPOLI =
            new LandmarkDataset.Area("Tripoli", 32.8872, 13.1913, null, null, null, null);

    private final LandmarkDataset dataset = new LandmarkDataset();

    private static Map<String, Object> place(
            String name, double latitude, double longitude, String photo) {
        Map<String, Object> place = new LinkedHashMap<>();
        place.put("id", name + "@" + latitude);
        place.put("name", name);
        place.put("city", "Tripoli");
        place.put("country", "Libya");
        place.put("category", "historical");
        place.put("latitude", latitude);
        place.put("longitude", longitude);
        place.put("image_url", photo);
        return place;
    }

    private static List<Object> ids(List<Map<String, Object>> places) {
        return places.stream().map(place -> place.get("id")).toList();
    }

    @Test
    void everyBundledLandmarkIsInLibyaWithAShownCategoryAndItsPhotoIsCredited() {
        List<Map<String, Object>> all = dataset.complete(List.of(), null, "", true);

        assertTrue(all.size() >= 70, "landmarks: " + all.size());
        Set<Object> ids = new HashSet<>();
        Set<Object> photos = new HashSet<>();
        for (Map<String, Object> place : all) {
            assertTrue(LibyaScope.containsPlace(place), place.get("id") + " is outside Libya");
            assertTrue(ids.add(place.get("id")));
            assertTrue(Set.of("historical", "natural", "architecture", "landmark", "beach", "market",
                            "park")
                    .contains(place.get("category")));
            if (place.get("image_url") == null) {
                // Only a landmark with a checked record may go without a photo.
                assertFalse(((List<?>) place.get("sources")).isEmpty(), place.get("id") + "");
                assertNotNull(place.get("verified_at"));
                assertNull(place.get("image_credit"));
                continue;
            }
            assertTrue(photos.add(place.get("image_url")));
            assertTrue(place.get("image_url").toString()
                    .startsWith("https://upload.wikimedia.org/"));
            assertNotNull(place.get("image_credit"));
            assertNotNull(place.get("image_source_url"));
        }
    }

    @Test
    void misrataLandmarksHaveAnExactSourcedLocationAndNoTwoAreTheSameSpot() {
        List<Map<String, Object>> misrata = dataset.complete(List.of(),
                new LandmarkDataset.Area("Misrata", 32.3754, 15.0925, null, null, null, null),
                "", true);

        assertEquals(14, misrata.size());
        for (Map<String, Object> place : misrata) {
            assertFalse(((List<?>) place.get("sources")).isEmpty());
            if ("guide-misrata-qasr-ahmed-lighthouse".equals(place.get("id"))) {
                assertNull(place.get("latitude")); // its position is not confirmed
                continue;
            }
            assertNotNull(place.get("latitude"), place.get("id") + " has no exact location");
            assertTrue(place.get("source_attribution").toString().contains("OpenStreetMap"));
            for (Map<String, Object> other : misrata) {
                assertTrue(place == other || other.get("latitude") == null || LibyanPlaces.meters(
                        (Double) place.get("latitude"), (Double) place.get("longitude"),
                        (Double) other.get("latitude"), (Double) other.get("longitude")) > 50,
                        place.get("id") + " and " + other.get("id"));
            }
        }
    }

    @Test
    void openingHoursKeepUnknownTimesAndClosedDays() throws Exception {
        LandmarkDataset.OpeningHours hours = LandmarkDataset.openingHours(
                new com.fasterxml.jackson.databind.ObjectMapper().readTree("""
                        {"days":{"fri":{"opens":null,"closes":"13:00"},
                                 "sat":{"opens":"00:00","closes":"24:00"}},
                         "source":"https://example.com"}"""));

        assertNull(hours.days().get(java.time.DayOfWeek.MONDAY));
        assertNull(hours.days().get(java.time.DayOfWeek.FRIDAY).opens());
        assertEquals(java.time.LocalTime.of(13, 0),
                hours.days().get(java.time.DayOfWeek.FRIDAY).closes());
        assertEquals(java.time.LocalTime.MAX,
                hours.days().get(java.time.DayOfWeek.SATURDAY).closes());
    }

    @Test
    void aVisitDurationIsEstimatedUnlessItHasASource() {
        assertEquals(new LandmarkDataset.VisitDuration(120, true),
                LandmarkDataset.visitDuration("beach", null));
        assertEquals(new LandmarkDataset.VisitDuration(40, false),
                LandmarkDataset.visitDuration("beach", 40));
    }

    @Test
    void aProviderLandmarkWithoutAPhotoTakesOneAndIsNotListedTwice() {
        Map<String, Object> gurgi = place("Gurji Mosque", 32.8993, 13.1755, null);

        List<Map<String, Object>> places =
                dataset.complete(List.of(gurgi), TRIPOLI, "", true);

        Map<String, Object> shown = places.stream()
                .filter(item -> item.get("id").equals(gurgi.get("id"))).findFirst().orElseThrow();
        assertTrue(shown.get("image_url").toString().contains("wikimedia"));
        assertEquals("جامع قرجي", shown.get("name_ar"));
        assertNotNull(shown.get("image_credit"));
        assertFalse(ids(places).contains("guide-gurgi-mosque"));
        assertTrue(ids(places).contains("guide-al-naqah-mosque"));
        // The provider's own row is not changed: it is also kept in the cache.
        assertNull(gurgi.get("image_url"));
    }

    @Test
    void aMapIsNotShownAsAPhoto() {
        List<Map<String, Object>> places = dataset.complete(List.of(
                place("Some Oasis", 24.18, 23.31, "https://upload.wikimedia.org/wikipedia/"
                        + "commons/thumb/a/ab/Libya_-_Kufra.svg/640px-Libya_-_Kufra.svg.png"),
                place("Marcus Aurelius Arch", 32.8998, 13.1759,
                        "https://commons.wikimedia.org/wiki/Special:FilePath/Map.svg?width=960")),
                null, "", false);

        assertTrue(places.getFirst().get("image_url").toString().contains("wikimedia"));
        assertFalse(places.getFirst().get("image_url").toString().contains("svg"));
        assertFalse(LandmarkDataset.hasPhoto(places.getLast()));
    }

    @Test
    void aProviderPhotoIsKept() {
        String photo = "https://example.com/arch.jpg";
        List<Map<String, Object>> places = dataset.complete(
                List.of(place("Marcus Aurelius Arch", 32.8998, 13.1759, photo)),
                TRIPOLI, "", true);

        assertEquals(photo, places.getFirst().get("image_url"));
        assertNull(places.getFirst().get("image_credit"));
        assertFalse(ids(places).contains("guide-marcus-aurelius-arch"));
    }

    @Test
    void aPhotoLinkThatWikimediaRefusesIsReplacedByOursOrCorrected() {
        String refused = "https://upload.wikimedia.org/wikipedia/commons/thumb/1/12/"
                + "Provider.jpg/266px-Provider.jpg";
        List<Map<String, Object>> places = dataset.complete(List.of(
                place("Marcus Aurelius Arch", 32.8998, 13.1759, refused),
                place("Some Cave", 32.9, 22.05, refused.replace("Provider", "Cave"))),
                null, "", false);

        assertTrue(places.getFirst().get("image_url").toString().contains("/960px-"));
        assertNotNull(places.getFirst().get("image_credit"));
        assertEquals("https://upload.wikimedia.org/wikipedia/commons/thumb/1/12/"
                + "Cave.jpg/500px-Cave.jpg", places.getLast().get("image_url"));
    }

    @Test
    void aPlaceThatOnlyTheMapKnowsIsUnknown() {
        Map<String, Object> ruin = place("Qaşr al Qāţiris", 32.5, 20.9, null);
        assertFalse(dataset.isUnknown(ruin)); // from our own catalog
        ruin.put("source_provider", "opentripmap");
        assertTrue(dataset.isUnknown(ruin));

        Map<String, Object> withArticle = new LinkedHashMap<>(ruin);
        withArticle.put("wikipedia_url", "https://en.wikipedia.org/wiki/Tripoli_Zoo");
        assertFalse(dataset.isUnknown(withArticle));
        Map<String, Object> withPhoto = new LinkedHashMap<>(ruin);
        withPhoto.put("image_url", "https://example.com/a.jpg");
        assertFalse(dataset.isUnknown(withPhoto));

        // Bundled without a photo, but checked.
        Map<String, Object> bundled = dataset.complete(List.of(), null, "", true).stream()
                .filter(item -> "guide-misrata-nasr-square".equals(item.get("id")))
                .findFirst().orElseThrow();
        Map<String, Object> square = place("Al-Nasr Square",
                (Double) bundled.get("latitude"), (Double) bundled.get("longitude"), null);
        square.put("source_provider", "opentripmap");
        assertFalse(dataset.isUnknown(square));
    }

    @Test
    void twoProviderRowsForOneLandmarkBecomeTheOneWithAPhoto() {
        List<Map<String, Object>> places = dataset.complete(List.of(
                place("Red Castle", 32.8961, 13.1804, "https://example.com/castle.jpg"),
                place("Assaraya al-Hamra", 32.8956, 13.1806, null)), null, "", false);

        assertEquals(List.of("Red Castle@32.8961"), ids(places));
    }

    @Test
    void differentLandmarksThatShareWordsStaySeparate() {
        List<Map<String, Object>> places = dataset.complete(List.of(
                place("Leptis Magna Museum", 32.6350, 14.2900, null),
                place("Tripoli Clock Tower", 32.8964, 13.1789, null),
                // Same name as the mosque in Awjila, in another city.
                place("Atiq Mosque", 32.3754, 15.0925, null)), null, "", true);

        assertTrue(ids(places).containsAll(List.of("guide-leptis-magna",
                "Leptis Magna Museum@32.635", "guide-tripoli-tower",
                "guide-awjila-atiq-mosque", "guide-benghazi-atiq-mosque",
                "Atiq Mosque@32.3754")));
        assertFalse(ids(places).contains("guide-ottoman-clock-tower"));
        assertFalse(LandmarkDataset.hasPhoto(places.getLast()));
    }

    @Test
    void aPhotoAlreadyShownForAnotherLandmarkIsNotRepeated() {
        String zeus = "https://commons.wikimedia.org/wiki/Special:FilePath/"
                + "CireneTempioZeus1999.jpg?width=960";
        List<Map<String, Object>> places = dataset.complete(
                List.of(place("Temple of Zeus", 32.8240, 21.8640, zeus)), null, "", true);

        Object cyrene = places.stream().filter(item -> "guide-cyrene".equals(item.get("id")))
                .findFirst().orElseThrow().get("image_url");
        assertNotEquals(LandmarkDataset.photoFile(zeus), LandmarkDataset.photoFile(cyrene));
    }

    @Test
    void onlyLandmarksOfTheSearchedAreaAndCategoryAreAdded() {
        assertTrue(dataset.complete(List.of(), TRIPOLI, "", true).stream()
                .allMatch(item -> List.of("Tripoli", "Tajura").contains(item.get("city"))));
        assertTrue(dataset.complete(List.of(), null, "natural", true).stream()
                .allMatch(item -> "natural".equals(item.get("category"))));
        assertEquals(List.of("guide-gaberoun"), ids(dataset.complete(List.of(),
                new LandmarkDataset.Area("", null, null, 26.75, 13.5, 26.85, 13.6), "", true)));
        assertEquals(List.of(), dataset.complete(List.of(), TRIPOLI, "", false));
    }

    @Test
    void aCityCentreIsNotGivenAsTheLandmarksPosition() {
        Map<String, Object> slonta = dataset.complete(List.of(), null, "", true).stream()
                .filter(item -> "guide-slonta-temple".equals(item.get("id")))
                .findFirst().orElseThrow();
        assertNull(slonta.get("latitude"));
    }

    @Test
    void landmarksAreFoundByFullOrPartialNameInBothLanguages() {
        for (String name : List.of("قرزة", "Ghirza", "ghirza")) {
            assertEquals("Ghirza", dataset.named(name).name());
        }
        assertEquals("Sabha Castle", dataset.guess("قلعة سب").name());
        assertNull(dataset.guess("Eiffel"));
        assertEquals("قلعة غات",
                dataset.suggest("قلعة غ", "ar", 5).getFirst().get("label"));
    }

    @Test
    void theParksFilterFindsTheParksOfMisrata() {
        LandmarkDataset.Area misrata = new LandmarkDataset.Area(
                "Misrata", null, null, null, null, null, null);
        assertEquals(Set.of("Al-Hilal Park", "Al-Jawhara Park"),
                dataset.complete(List.of(), misrata, "park", true).stream()
                        .map(place -> place.get("name")).collect(java.util.stream.Collectors.toSet()));
        assertTrue(dataset.complete(List.of(), misrata, "landmark", true).stream()
                .noneMatch(place -> "park".equals(place.get("category"))));
    }
}
