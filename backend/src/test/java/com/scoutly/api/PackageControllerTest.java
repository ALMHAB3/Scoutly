package com.scoutly.api;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyLong;
import static org.mockito.ArgumentMatchers.anyMap;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.ArgumentMatchers.contains;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import java.math.BigDecimal;
import java.time.LocalDate;
import java.util.HashMap;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.mock.web.MockHttpServletRequest;
import org.springframework.web.server.ResponseStatusException;

class PackageControllerTest {
    private final JdbcTemplate jdbc = mock(JdbcTemplate.class);
    private final ApiController bookings = mock(ApiController.class);
    private final ZenTravelTools tools = mock(ZenTravelTools.class);
    private final AppSettingsService settings = mock(AppSettingsService.class);
    private final ExchangeRateService rates = mock(ExchangeRateService.class);
    private final PackageController controller =
            new PackageController(jdbc, bookings, tools, settings, rates);
    private final String packageId = UUID.randomUUID().toString();
    private final String day = LocalDate.now().plusDays(10).toString();
    private final String later = LocalDate.now().plusDays(13).toString();

    private static MockHttpServletRequest user() {
        MockHttpServletRequest request = new MockHttpServletRequest();
        request.setAttribute("authUserId", 42L);
        return request;
    }

    private Map<String, Object> flight(String price) {
        return Map.of("type", "flight", "ref", "F1", "summary", "LN-7 MJI → BEN",
                "price", price, "details", Map.of("listing_id", 7, "seat_class", "economy",
                        "passengers", 2, "departure_time", day + "T08:00:00",
                        "arrival_time", day + "T09:05:00"));
    }

    private Map<String, Object> hotel(String price) {
        return Map.of("type", "hotel", "ref", "H2", "summary", "Al-Masa Hotel",
                "price", price, "details", Map.of("listing_id", 11, "name", "Al-Masa Hotel",
                        "city", "Benghazi", "check_in", day, "check_out", later));
    }

    private Map<String, Object> car(String price) {
        return Map.of("type", "car", "ref", "C3", "summary", "Toyota Corolla",
                "price", price, "details", Map.of("listing_id", 21, "name", "Toyota Corolla",
                        "city", "Benghazi", "pickup_date", day, "dropoff_date", later));
    }

    private static Map<String, Object> visa() {
        Map<String, Object> visa = new HashMap<>();
        visa.put("type", "visa");
        visa.put("summary", "Libyan visa assistance request");
        visa.put("price", null);
        visa.put("details", Map.of("country", "LY"));
        return visa;
    }

    private Map<String, Object> body(List<Map<String, Object>> items) {
        Map<String, Object> body = new LinkedHashMap<>();
        body.put("package", Map.of("package_id", packageId, "items", items, "travelers", 2));
        body.put("flights", List.of(Map.of("seats", List.of("3A", "3B"))));
        body.put("visa", Map.of("applicant_name", "Maria Rossi", "nationality", "Italy"));
        body.put("payment_attempt_id", 99);
        return body;
    }

    @BeforeEach
    void liveInventory() {
        when(jdbc.queryForList(contains("details ->> 'package_id'"), eq(42L), anyString()))
                .thenReturn(List.of());
        when(bookings.quoteFlight(7L, "economy", 2)).thenReturn(new BigDecimal("321.12"));
        when(bookings.quotePartnerListing(eq(11L), eq("hotel"), any(), any()))
                .thenReturn(new BigDecimal("268.80"));
        when(bookings.quotePartnerListing(eq(21L), eq("car"), any(), any()))
                .thenReturn(new BigDecimal("134.00"));
        when(bookings.paymentLedgerAvailable()).thenReturn(true);
        when(bookings.lockPackagePayment(anyMap(), eq(42L))).thenReturn(Map.of(
                "id", 99L, "amount", new BigDecimal("723.92"), "currency", "USD"));
        org.mockito.Mockito.doReturn(ResponseEntity.status(HttpStatus.CREATED).body(Map.of(
                        "booking", Map.of("reference", "ZT-ABC", "seats", List.of("3A", "3B"),
                                "total_price", new BigDecimal("321.12")),
                        "trip_id", 501L)))
                .when(bookings).flightBookingForPackage(eq(42L), anyMap());
        when(bookings.bookingForPackage(eq(42L), anyMap())).thenAnswer(invocation -> {
            Map<?, ?> request = invocation.getArgument(1);
            String price = "hotel".equals(request.get("type")) ? "268.80" : "134.00";
            return ResponseEntity.status(HttpStatus.CREATED).body(Map.of(
                    "booking", Map.of("id", "hotel".equals(request.get("type")) ? "601" : "602",
                            "price", new BigDecimal(price))));
        });
        when(jdbc.queryForObject(contains("'visa', 'requested'"), eq(Long.class), any(Object[].class)))
                .thenReturn(700L);
        when(jdbc.queryForObject(contains("'package', 'upcoming'"), eq(Long.class), any(Object[].class)))
                .thenReturn(800L);
    }

    @Test
    void confirmsAFullPackageWithOnePaymentAndOneNotification() {
        ResponseEntity<?> response = controller.confirm(body(List.of(
                flight("321.12"), hotel("268.80"), car("134.00"), visa())), user());

        assertEquals(201, response.getStatusCode().value());
        Map<?, ?> result = (Map<?, ?>) response.getBody();
        assertEquals(new BigDecimal("723.92"), result.get("total"));
        assertEquals(4, ((List<?>) result.get("bookings")).size());
        Map<?, ?> visaEntry = (Map<?, ?>) ((List<?>) result.get("bookings")).get(3);
        assertEquals("requested", visaEntry.get("status"));
        assertNull(visaEntry.get("price"));
        verify(bookings).linkPackagePayment(99L, 42L, 800L);
        verify(bookings).notifyPackageBooking(eq(42L), eq(800L), anyString(), anyString(),
                anyString());
    }

    @Test
    void acceptsEverySubsetOfServices() {
        for (List<Map<String, Object>> items : List.of(
                List.of(flight("321.12")),
                List.of(hotel("268.80")),
                List.of(car("134.00")),
                List.of(flight("321.12"), hotel("268.80")),
                List.of(hotel("268.80"), car("134.00")))) {
            when(bookings.lockPackagePayment(anyMap(), eq(42L))).thenReturn(Map.of(
                    "id", 99L, "amount", new BigDecimal("723.92"), "currency", "USD"));
            assertEquals(201, controller.confirm(body(items), user()).getStatusCode().value());
        }
    }

    @Test
    void visaOnlyWithoutAFeeNeedsNoPayment() {
        when(bookings.lockPackagePayment(anyMap(), eq(42L))).thenReturn(null);
        Map<String, Object> body = body(List.of(visa()));
        body.remove("payment_attempt_id");

        ResponseEntity<?> response = controller.confirm(body, user());

        assertEquals(201, response.getStatusCode().value());
        assertEquals(new BigDecimal("0.00"), ((Map<?, ?>) response.getBody()).get("total"));
        verify(bookings, never()).linkPackagePayment(anyLong(), anyLong(), anyLong());
    }

    @Test
    void changedPricesAreReportedAndNothingIsBookedOrCharged() {
        when(bookings.quotePartnerListing(eq(11L), eq("hotel"), any(), any()))
                .thenReturn(new BigDecimal("290.00"));

        ResponseEntity<?> response = controller.confirm(
                body(List.of(flight("321.12"), hotel("268.80"))), user());

        assertEquals(409, response.getStatusCode().value());
        Map<?, ?> result = (Map<?, ?>) response.getBody();
        assertEquals("PACKAGE_PRICE_CHANGED", result.get("message"));
        assertEquals(new BigDecimal("611.12"), result.get("total"));
        verify(bookings, never()).lockPackagePayment(anyMap(), anyLong());
        verify(bookings, never()).flightBookingForPackage(anyLong(), anyMap());
    }

    @Test
    void aNegativelyPricedCarCannotTurnThePackageIntoAFreeOne() {
        when(bookings.quotePartnerListing(eq(21L), eq("car"), any(), any()))
                .thenReturn(new BigDecimal("-268.80"));

        ResponseEntity<?> response = controller.confirm(
                body(List.of(hotel("268.80"), car("-268.80"))), user());

        assertEquals(409, response.getStatusCode().value());
        assertEquals("PACKAGE_ITEM_UNAVAILABLE", ((Map<?, ?>) response.getBody()).get("message"));
        verify(bookings, never()).lockPackagePayment(anyMap(), anyLong());
    }

    @Test
    void aRepeatedConfirmationReturnsTheFirstResult() {
        when(jdbc.queryForList(contains("details ->> 'package_id'"), eq(42L), eq(packageId)))
                .thenReturn(List.of(Map.of("id", 800L, "ref_code", "PK-1", "price",
                        new BigDecimal("268.80"), "details",
                        "{\"items\":[{\"type\":\"hotel\",\"booking_id\":\"601\"}]}")));

        ResponseEntity<?> response = controller.confirm(body(List.of(hotel("268.80"))), user());

        assertEquals(200, response.getStatusCode().value());
        assertEquals(true, ((Map<?, ?>) response.getBody()).get("already_confirmed"));
        verify(bookings, never()).lockPackagePayment(anyMap(), anyLong());
        verify(bookings, never()).bookingForPackage(anyLong(), anyMap());
    }

    @Test
    void aFailingItemAbortsTheWholePackage() {
        org.mockito.Mockito.doReturn(ResponseEntity.status(HttpStatus.CONFLICT)
                        .body(Map.of("message", "BOOKING_SCHEDULE_CONFLICT")))
                .when(bookings).bookingForPackage(eq(42L), anyMap());

        ResponseStatusException error = assertThrows(ResponseStatusException.class,
                () -> controller.confirm(body(List.of(flight("321.12"), hotel("268.80"))), user()));

        // The exception rolls the request transaction back, flight included.
        assertEquals(409, error.getStatusCode().value());
        assertEquals("BOOKING_SCHEDULE_CONFLICT", error.getReason());
        verify(jdbc, never()).queryForObject(contains("'package', 'upcoming'"), eq(Long.class),
                any(Object[].class));
        verify(bookings, never()).linkPackagePayment(anyLong(), anyLong(), anyLong());
    }

    @Test
    void thePaymentMustCoverTheTotal() {
        when(bookings.lockPackagePayment(anyMap(), eq(42L))).thenReturn(Map.of(
                "id", 99L, "amount", new BigDecimal("100.00"), "currency", "USD"));
        ResponseStatusException error = assertThrows(ResponseStatusException.class,
                () -> controller.confirm(body(List.of(hotel("268.80"))), user()));
        assertEquals("PAYMENT_AMOUNT_MISMATCH", error.getReason());

        when(settings.lydPerUsd()).thenReturn(new BigDecimal("6.4"));
        assertTrue(controller.covers(Map.of("amount", "1720.32", "currency", "LYD"),
                new BigDecimal("268.80")));

        when(rates.perUsd("EUR")).thenReturn(new BigDecimal("0.90"));
        assertTrue(controller.covers(Map.of("amount", "90", "currency", "EUR"),
                new BigDecimal("100")));
        org.junit.jupiter.api.Assertions.assertFalse(controller.covers(Map.of("amount", "80", "currency", "EUR"),
                new BigDecimal("100")));
        org.junit.jupiter.api.Assertions.assertFalse(controller.covers(Map.of("amount", "80", "currency", "XXX"),
                new BigDecimal("1")));
    }

    @Test
    void paidPackagesRequireAPayment() {
        when(bookings.lockPackagePayment(anyMap(), eq(42L))).thenReturn(null);
        ResponseStatusException error = assertThrows(ResponseStatusException.class,
                () -> controller.confirm(body(List.of(hotel("268.80"))), user()));
        assertEquals(402, error.getStatusCode().value());
    }

    @Test
    void rejectsInvalidPackages() {
        for (List<Map<String, Object>> items : List.of(
                List.<Map<String, Object>>of(),
                List.of(Map.<String, Object>of("type", "cruise")),
                List.of(hotel("268.80"), hotel("268.80")),
                List.of(flight("321.12"), flight("321.12"), flight("321.12")))) {
            ResponseStatusException error = assertThrows(ResponseStatusException.class,
                    () -> controller.confirm(body(items), user()));
            assertEquals(422, error.getStatusCode().value());
        }
        Map<String, Object> noId = body(List.of(hotel("268.80")));
        noId.put("package", Map.of("package_id", "x", "items", List.of(hotel("268.80"))));
        assertThrows(ResponseStatusException.class, () -> controller.confirm(noId, user()));
    }

    @Test
    void quoteReportsChangesWithoutBookingOrCharging() {
        assertEquals(200, controller.quote(body(List.of(hotel("268.80"))), user())
                .getStatusCode().value());
        ResponseEntity<?> changed = controller.quote(body(List.of(hotel("200.00"))), user());
        assertEquals(409, changed.getStatusCode().value());
        assertEquals(new BigDecimal("268.80"), ((Map<?, ?>) changed.getBody()).get("total"));
        verify(bookings, never()).lockPackagePayment(anyMap(), anyLong());
        verify(bookings, never()).bookingForPackage(anyLong(), anyMap());
    }
}
