package com.scoutly.api;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertTrue;

import java.util.HashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.stream.Stream;
import org.junit.jupiter.api.Test;

class LibyanPlacesTest {
    @Test
    void everyPlaceIsInLibyaAndEveryNameIsUnique() {
        Set<String> names = new HashSet<>();
        Stream.concat(LibyanPlaces.CITIES.stream(), LibyanPlaces.LANDMARKS.stream())
                .forEach(place -> {
                    assertTrue(LibyaScope.contains(place.latitude(), place.longitude()),
                            place.name());
                    place.keys().forEach(key -> assertTrue(names.add(key), key));
                });
        for (LibyanPlaces.Place landmark : LibyanPlaces.LANDMARKS) {
            assertTrue(LibyanPlaces.CITIES.stream()
                    .anyMatch(city -> city.name().equals(landmark.city())), landmark.name());
        }
    }

    @Test
    void understandsSpellingVariantsAndPartialNames() {
        assertEquals("Al Bayda", LibyanPlaces.resolve("البيضا").name());
        assertEquals("Zawiya", LibyanPlaces.resolve("الزاويه").name());
        assertEquals("Tripoli", LibyanPlaces.resolve("متاحف طرابلس").name());
        assertEquals("Leptis Magna", LibyanPlaces.resolve("لبدة").name());
        assertEquals("Sabratha", LibyanPlaces.resolve("صبراتة").name());
        assertEquals("Benghazi", LibyanPlaces.guess("بنغا").name());
        assertNull(LibyanPlaces.guess("Paris"));
        assertNull(LibyanPlaces.guess(null));
    }

    @Test
    void suggestsTheCityBeforeItsLandmarks() {
        List<Map<String, Object>> rows = LibyanPlaces.suggest("طراب", "ar", 8);
        assertEquals("طرابلس", rows.getFirst().get("label"));
        assertEquals("city", rows.getFirst().get("result_type"));
        assertTrue(rows.stream().anyMatch(row -> "قوس ماركوس أوريليوس".equals(row.get("label"))));
        assertNotNull(rows.getFirst().get("latitude"));
    }
}
