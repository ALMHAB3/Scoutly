package com.scoutly.api;

import org.junit.jupiter.api.Test;
import org.springframework.web.server.ResponseStatusException;

import java.math.BigDecimal;
import java.util.Arrays;
import java.util.List;
import java.util.Map;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.when;

class UnifiedInventoryServiceTest {
    private final ExchangeRateService exchangeRates = mock(ExchangeRateService.class);
    private final UnifiedInventoryService service =
            new UnifiedInventoryService(exchangeRates);

    @Test
    void mergeNormalizesPartnerResultsAndHidesBookingReferences() {
        UnifiedInventoryService.SearchOutcome result = service.merge(
                "hotel",
                () -> Arrays.asList(
                        Map.of("id", "partner-1", "name", "Al-Masa Hotel",
                                "source", "liteapi", "booking_ref", "SECRET"),
                        null),
                "Partner unavailable");

        assertEquals(1, result.items().size());
        Map<String, Object> hotel = result.items().getFirst();
        assertEquals("partner", hotel.get("source"));
        assertEquals("hotel", hotel.get("type"));
        assertEquals("Al-Masa Hotel", hotel.get("title"));
        assertEquals(null, hotel.get("booking_ref"));
        assertEquals(Map.of("partner", 1L), result.sources());
        assertTrue(result.warnings().isEmpty());
    }

    @Test
    void partnerFailureReturnsAWarningInsteadOfAnError() {
        UnifiedInventoryService.SearchOutcome result = service.merge(
                "flight",
                () -> {
                    throw new IllegalStateException("database down");
                },
                "Partner unavailable");

        assertTrue(result.items().isEmpty());
        assertEquals(List.of("Partner unavailable"), result.warnings());
    }

    @Test
    void serverFiltersConvertCurrencyAndMatchAmenitiesRoomTypeAndPreferences() {
        when(exchangeRates.latest()).thenReturn(Map.of(
                "rates", List.of(Map.of(
                        "quote", "GBP",
                        "rate", new BigDecimal("0.80")))));
        Map<String, Object> matches = Map.of(
                "id", "liteapi-1",
                "source", "liteapi",
                "name", "Family hotel",
                "description", "Family-friendly accommodation",
                "price", new BigDecimal("80.00"),
                "currency", "GBP",
                "rating", 4.6,
                "amenities", List.of("Wi-Fi", "Breakfast"),
                "offers", List.of(Map.of(
                        "name", "Breakfast included",
                        "room_name", "Deluxe double room")));
        Map<String, Object> tooExpensive = Map.of(
                "id", "partner-2",
                "source", "partner",
                "name", "Other hotel",
                "price", new BigDecimal("120.00"),
                "currency", "USD",
                "rating", 4.9,
                "amenities", List.of("Wi-Fi"),
                "offers", List.of(Map.of("room_name", "Single room")));

        UnifiedInventoryService.FilterOutcome result = service.filterHotels(
                List.of(matches, tooExpensive),
                new UnifiedInventoryService.HotelFilters(
                        "USD",
                        new BigDecimal("95"),
                        new BigDecimal("105"),
                        new BigDecimal("4"),
                        "wifi",
                        "double",
                        "family,breakfast"));

        assertEquals(1, result.hotels().size());
        assertEquals("liteapi-1", result.hotels().getFirst().get("id"));
        assertTrue(result.warnings().isEmpty());
    }

    @Test
    void unsupportedDisplayCurrenciesAreRejected() {
        ResponseStatusException error = assertThrows(
                ResponseStatusException.class,
                () -> service.filterHotels(
                        List.of(),
                        new UnifiedInventoryService.HotelFilters(
                                "CAD", null, null, null, null, null, null)));

        assertEquals(400, error.getStatusCode().value());
        assertFalse(error.getReason().isBlank());
    }

    @Test
    void hotelPriceFiltersUseTheFixedLydReferenceRate() {
        when(exchangeRates.latest()).thenReturn(Map.of("rates", List.of()));
        Map<String, Object> hotel = Map.of(
                "id", "hotel-usd-100",
                "name", "USD hotel",
                "price", new BigDecimal("100.00"),
                "price_currency", "USD");

        UnifiedInventoryService.FilterOutcome result = service.filterHotels(
                List.of(hotel),
                new UnifiedInventoryService.HotelFilters(
                        "LYD",
                        new BigDecimal("640"),
                        new BigDecimal("640"),
                        null,
                        null,
                        null,
                        null));

        assertEquals(1, result.hotels().size());
        assertEquals("hotel-usd-100", result.hotels().getFirst().get("id"));
    }

    @Test
    void nullFilterInputIsHandledSafely() {
        UnifiedInventoryService.FilterOutcome filtered = service.filterHotels(
                null,
                new UnifiedInventoryService.HotelFilters(
                        "USD", null, null, null, null, null, null));

        assertTrue(filtered.hotels().isEmpty());
        assertTrue(filtered.warnings().isEmpty());
    }
}
