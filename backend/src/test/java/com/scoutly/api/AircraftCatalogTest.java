package com.scoutly.api;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;

import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;
import org.junit.jupiter.api.Test;
import org.springframework.web.server.ResponseStatusException;

class AircraftCatalogTest {

    @Test
    void everyTypeHasAValidSeatMap() {
        assertTrue(AircraftCatalog.all().size() >= 17);
        for (AircraftCatalog.Type type : AircraftCatalog.all().values()) {
            assertNotNull(type.letters(), type.id());
            assertTrue(type.rows() >= 1 && type.rows() <= AircraftCatalog.MAX_ROWS, type.id());
            assertTrue(type.legroomRows().stream().allMatch(r -> r >= 1 && r <= type.rows()),
                    type.id());
        }
        assertEquals(256, AircraftCatalog.find("airbus_a330_200").capacity());
        assertEquals(88, AircraftCatalog.find("Bombardier CRJ900").capacity());
        assertEquals(192, AircraftCatalog.find("boeing-737-800").capacity());
        assertEquals(List.of("A", "C", "D", "E", "F", "G", "H", "K"),
                AircraftCatalog.lettersFor("2-4-2"));
    }

    @Test
    void partnerListingTakesTheAircraftsLayoutAndCapacity() {
        Map<String, Object> attributes = new HashMap<>(Map.of(
                "aircraft_model", "airbus_a330_200", "seats_available", 200));
        PartnerController.normalizeFlightAircraft(attributes);
        assertEquals("Airbus A330-200", attributes.get("aircraft_name"));
        assertEquals("2-4-2", attributes.get("seat_layout"));
        assertEquals(32, attributes.get("seat_rows"));
        assertEquals(256, attributes.get("seat_capacity"));

        Map<String, Object> regional = new HashMap<>(Map.of("aircraft_model", "crj900"));
        PartnerController.normalizeFlightAircraft(regional);
        assertEquals("2-2", regional.get("seat_layout"));
        assertEquals(88, regional.get("seats_available"));

        Map<String, Object> legacy = new HashMap<>(Map.of("seat_layout", "2-2"));
        PartnerController.normalizeFlightAircraft(legacy);
        assertEquals("atr72", legacy.get("aircraft_model"));

        assertThrows(ResponseStatusException.class, () -> PartnerController
                .normalizeFlightAircraft(new HashMap<>(Map.of("aircraft_model", "concorde"))));
        assertThrows(ResponseStatusException.class, () -> PartnerController
                .normalizeFlightAircraft(new HashMap<>(Map.of(
                        "aircraft_model", "atr42", "seat_layout", "3-3"))));
    }

    @Test
    void wideBodySeatMapUsesEightSeatsPerRow() {
        Map<String, Object> listing = Map.of(
                "seat_layout", "2-4-2", "row_count", 36, "seats_available", 280, "price", 200,
                "attributes", Map.of("aircraft_model", "airbus_a330_300"));
        Map<String, Object> map = FlightSeatConfiguration.response(listing, List.of("1K"), 0);
        assertEquals(List.of("A", "C", "D", "E", "F", "G", "H", "K"), map.get("seat_letters"));
        Map<?, ?> cabin = (Map<?, ?>) ((List<?>) map.get("cabins")).getFirst();
        assertEquals(288, cabin.get("total_seats"));
        assertEquals(Set.of(1, 16), map.get("extra_legroom_rows"));
    }
}
