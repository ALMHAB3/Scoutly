package com.scoutly.api;

import java.math.BigDecimal;
import java.sql.Timestamp;
import java.util.List;
import java.util.Map;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertTrue;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyBoolean;
import static org.mockito.ArgumentMatchers.anyDouble;
import static org.mockito.ArgumentMatchers.contains;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.ArgumentMatchers.anyLong;
import static org.mockito.ArgumentMatchers.isNull;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.doThrow;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.times;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.verifyNoInteractions;
import static org.mockito.Mockito.when;
import org.springframework.http.ResponseEntity;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.mock.web.MockHttpServletRequest;
import org.springframework.security.crypto.bcrypt.BCryptPasswordEncoder;
import org.springframework.web.server.ResponseStatusException;
import org.springframework.http.HttpStatus;

class ApiControllerTest {
    private final JdbcTemplate jdbc = mock(JdbcTemplate.class);
    private final ProfilePhotoStorage photoStorage = mock(ProfilePhotoStorage.class);
    private final EmailCodeService emailCodes = mock(EmailCodeService.class);
    private final OpenTripMapAttractionService openTripMapAttractionService =
            mock(OpenTripMapAttractionService.class);
    private final LandmarkCatalogService landmarkCatalogService =
            mock(LandmarkCatalogService.class);
    private final ApiController controller = new ApiController(
            jdbc, "", photoStorage, emailCodes, openTripMapAttractionService,
            new CustomerInbox(jdbc, mock(PhoneMessages.class)));

    @BeforeEach
    void stubExistingBookingForeignKeyTargets() {
        controller.setTaxiEnabled(true);
        controller.setLandmarkCatalogService(landmarkCatalogService);
        when(landmarkCatalogService.cacheKey(any())).thenAnswer(
                invocation -> invocation.getArgument(0).toString());
        when(landmarkCatalogService.cachedArea(any(), anyBoolean())).thenReturn(null);
        searchAreasWith(null);
        when(jdbc.queryForObject(
                eq("SELECT COUNT(*) FROM users WHERE id = ?"), eq(Integer.class), eq(7L)))
                .thenReturn(1);
        when(jdbc.queryForObject(
                eq("SELECT COUNT(*) FROM partners WHERE id = ?"), eq(Integer.class), anyLong()))
                .thenReturn(1);
        when(jdbc.queryForObject(
                eq("SELECT COUNT(*) FROM partner_listings WHERE id = ?"),
                eq(Integer.class), anyLong()))
                .thenReturn(1);
    }

    private void searchAreasWith(GeoapifyAirportService geocoder) {
        controller.setLandmarkAreaService(new LandmarkAreaService(
                openTripMapAttractionService, landmarkCatalogService, geocoder,
                new FeaturedLandmarkService.DatabaseAccess() {
                    @Override
                    public <T> T run(java.util.function.Supplier<T> work) {
                        return work.get();
                    }
                }, (task, after) -> { }, false));
    }

    private List<Object> ids(Map<String, Object> methods, boolean availableOnly) {
        return ((List<?>) methods.get("methods")).stream()
                .map(method -> (Map<?, ?>) method)
                .filter(method -> !availableOnly || Boolean.TRUE.equals(method.get("available")))
                .map(method -> (Object) method.get("id"))
                .toList();
    }

    @Test
    void theFourLibyanWalletTilesAreShownByDefault() {
        controller.setPaymentMethods("");
        Map<String, Object> methods = controller.paymentMethods(authenticatedRequest());
        assertEquals(false, methods.get("live"));
        assertEquals(List.of("sadad", "edfaali", "yusr_pay", "masrafi_pay"), ids(methods, false));
        // Simulator: every tile can be used to try a booking.
        assertEquals(ids(methods, false), ids(methods, true));
    }

    @Test
    void paymentMethodsListOnlyKnownConfiguredMethodsWithTheirGroup() {
        controller.setPaymentMethods(" Sadad, masrafi_pay ,bitcoin,sadad,paypal");
        assertEquals(List.of(
                        Map.of("id", "sadad", "group", "wallets", "available", true),
                        Map.of("id", "masrafi_pay", "group", "wallets", "available", true)),
                controller.paymentMethods(authenticatedRequest()).get("methods"));
    }

    @Test
    void checkoutRejectsAPaymentMethodThatIsNotOffered() {
        controller.setPaymentMethods("sadad");
        ResponseStatusException error = assertThrows(ResponseStatusException.class,
                () -> controller.checkout(
                        Map.of("amount", 10, "currency", "LYD", "payment_method", "card"),
                        authenticatedRequest()));
        assertEquals(422, error.getStatusCode().value());
        assertEquals("sadad", ((Map<?, ?>) controller.checkout(
                Map.of("amount", 10, "currency", "LYD", "payment_method", "sadad"),
                authenticatedRequest()).getBody()).get("payment_method"));
    }

    @Test
    void withMyPayEveryWalletOpensMyPaysPage() {
        controller.setMyPayClient(new MyPayClient("http://127.0.0.1:1", "client", "secret"));
        try {
            controller.setPaymentMethods("");
            // Keys without a public https URL: real money on, but nowhere to return to.
            Map<String, Object> noUrl = controller.paymentMethods(authenticatedRequest());
            assertEquals(true, noUrl.get("live"));
            assertEquals(List.of(), ids(noUrl, true));

            controller.setPublicApiUrl("https://api.example.test/api");
            Map<String, Object> methods = controller.paymentMethods(authenticatedRequest());
            assertEquals(List.of("sadad", "edfaali", "yusr_pay", "masrafi_pay"), ids(methods, true));
            assertTrue(((List<?>) methods.get("methods")).stream()
                    .allMatch(method -> "redirect".equals(((Map<?, ?>) method).get("flow"))));
            assertEquals("mypay", controller.gatewayFor("yusr_pay"));
            assertNull(controller.gatewayFor("card"));

            // A tile left out of PAYMENT_METHODS cannot be paid.
            controller.setPaymentMethods("sadad");
            ResponseStatusException notOffered = assertThrows(ResponseStatusException.class,
                    () -> controller.checkout(
                            Map.of("amount", 10, "currency", "LYD", "payment_method", "yusr_pay"),
                            authenticatedRequest()));
            assertEquals(422, notOffered.getStatusCode().value());
        } finally {
            controller.setMyPayClient(new MyPayClient("", "", ""));
            controller.setPublicApiUrl("");
        }
    }

    @Test
    void simulatorModeKeepsLegacyCheckoutEvenWhenMyPayIsConfigured() {
        controller.setMyPayClient(new MyPayClient("http://127.0.0.1:1", "client", "secret"));
        controller.setPublicApiUrl("https://api.example.test/api");
        controller.setPaymentMode(" SIMULATOR ");
        try {
            Map<String, Object> methods = controller.paymentMethods(authenticatedRequest());
            assertEquals(false, methods.get("live"));
            assertEquals(ids(methods, false), ids(methods, true));

            ResponseEntity<?> response = controller.checkout(
                    Map.of("amount", 10, "currency", "LYD", "payment_method", "sadad"),
                    authenticatedRequest());
            Map<?, ?> session = (Map<?, ?>) response.getBody();
            assertEquals("simulated", session.get("flow"));
            assertEquals("sadad", session.get("payment_method"));
            assertTrue(session.get("session_id").toString().startsWith("mock_"));
        } finally {
            controller.setMyPayClient(new MyPayClient("", "", ""));
            controller.setPublicApiUrl("");
            controller.setPaymentMode("auto");
        }
    }

    @Test
    void libyanMobileNumbersAreNormalizedForMyPay() {
        assertEquals("0913632323", ApiController.libyanMobile("+218 91 363 2323"));
        assertEquals("0923632323", ApiController.libyanMobile("00218-92-3632323"));
        assertEquals("0913632323", ApiController.libyanMobile("913632323"));
        assertEquals("0913632323", ApiController.libyanMobile("0913632323"));
    }

    @Test
    void simulatedPaymentStillSucceedsWhenLedgerMigrationIsMissing() {
        when(jdbc.queryForObject(
                eq("SELECT to_regclass('public.payment_attempts') IS NOT NULL"),
                eq(Boolean.class)))
                .thenReturn(false);

        ResponseEntity<?> response = controller.recordPaymentAttempt(
                "mock_session-1",
                Map.of("paid", true, "amount", 120, "currency", "usd"),
                authenticatedRequest());

        assertEquals(201, response.getStatusCode().value());
        Map<?, ?> body = (Map<?, ?>) response.getBody();
        assertEquals(true, body.get("paid"));
        assertEquals("success", body.get("status"));
        assertEquals(false, body.get("recorded"));
        assertTrue(!body.containsKey("attempt_id"));
        verify(jdbc, never()).update(contains("INSERT INTO payment_attempts"),
                any(Object[].class));
    }

    @Test
    void fcmTokenRegistrationUsesOnlyTheAuthenticatedUserContext() {
        when(jdbc.queryForObject(
                eq("SELECT public.zentrip_register_user_push_token(?, ?)"),
                eq(Boolean.class), eq("device-token"), eq("android")))
                .thenReturn(true);

        ResponseEntity<?> response = controller.registerFcmToken(
                Map.of("token", "device-token", "platform", "android"),
                authenticatedRequest());

        assertEquals(200, response.getStatusCode().value());
        verify(jdbc).queryForObject(
                eq("SELECT public.zentrip_register_user_push_token(?, ?)"),
                eq(Boolean.class), eq("device-token"), eq("android"));
    }

    @Test
    void fcmTokenRemovalIsScopedToTheAuthenticatedUser() {
        when(jdbc.update(
                eq("DELETE FROM public.user_push_tokens WHERE user_id = ? AND token = ?"),
                eq(7L), eq("device-token")))
                .thenReturn(1);

        ResponseEntity<Void> response = controller.removeFcmToken(
                Map.of("token", "device-token"), authenticatedRequest());

        assertEquals(204, response.getStatusCode().value());
        verify(jdbc).update(
                eq("DELETE FROM public.user_push_tokens WHERE user_id = ? AND token = ?"),
                eq(7L), eq("device-token"));
    }

    @Test
    void notificationListingUsesAuthenticatedOwnerAndCapsRequestedLimit() {
        when(jdbc.queryForObject(
                eq("SELECT to_regclass('public.user_notifications') IS NOT NULL"),
                eq(Boolean.class)))
                .thenReturn(true);
        when(jdbc.queryForList(any(String.class), any(Object[].class)))
                .thenReturn(List.of(Map.of(
                        "id", 9L,
                        "kind", "booking",
                        "title_en", "Booking confirmed",
                        "title_ar", "تم تأكيد الحجز",
                        "body_en", "Your booking is confirmed.",
                        "body_ar", "تم تأكيد حجزك.",
                        "is_read", false)));

        Map<String, Object> response =
                controller.userNotifications(500, authenticatedRequest());

        assertEquals(1, ((List<?>) response.get("notifications")).size());
        verify(jdbc).queryForList(
                contains("WHERE user_id = ?"), eq(7L), eq(100));
    }

    @Test
    void notificationInboxReturnsServiceUnavailableUntilMigrationIsInstalled() {
        when(jdbc.queryForObject(
                eq("SELECT to_regclass('public.user_notifications') IS NOT NULL"),
                eq(Boolean.class)))
                .thenReturn(false);

        ResponseStatusException exception = assertThrows(
                ResponseStatusException.class,
                () -> controller.userNotifications(50, authenticatedRequest()));

        assertEquals(503, exception.getStatusCode().value());
        verify(jdbc, never()).queryForList(any(String.class), any(Object[].class));
    }

    @Test
    void notificationReadCannotUpdateAnotherUsersNotification() {
        when(jdbc.queryForObject(
                eq("SELECT to_regclass('public.user_notifications') IS NOT NULL"),
                eq(Boolean.class)))
                .thenReturn(true);
        when(jdbc.update(
                contains("WHERE id = ? AND user_id = ?"), eq(88L), eq(7L)))
                .thenReturn(0);

        ResponseEntity<?> response =
                controller.markNotificationRead(88L, authenticatedRequest());

        assertEquals(404, response.getStatusCode().value());
        verify(jdbc).update(
                contains("WHERE id = ? AND user_id = ?"), eq(88L), eq(7L));
    }

    @Test
    void markAllNotificationsReadUsesAuthenticatedUserOnly() {
        when(jdbc.queryForObject(
                eq("SELECT to_regclass('public.user_notifications') IS NOT NULL"),
                eq(Boolean.class)))
                .thenReturn(true);
        when(jdbc.update(
                contains("WHERE user_id = ? AND read_at IS NULL"), eq(7L)))
                .thenReturn(3);

        Map<String, Object> response =
                controller.markAllNotificationsRead(authenticatedRequest());

        assertEquals(3, response.get("updated"));
        verify(jdbc).update(
                contains("WHERE user_id = ? AND read_at IS NULL"), eq(7L));
    }

    @Test
    void bookingsReturnsEveryRecordForTheAuthenticatedCustomerWithLegacyPriceFallback() {
        List<Map<String, Object>> rows = List.of(
                Map.ofEntries(
                        Map.entry("id", 81L),
                        Map.entry("type", "hotel"),
                        Map.entry("title", "Harbor Hotel"),
                        Map.entry("subtitle", "Tunis"),
                        Map.entry("date", "2027-04-10T14:00:00Z"),
                        Map.entry("end_date", "2027-04-12T11:00:00Z"),
                        Map.entry("effective_price", new BigDecimal("120.00")),
                        Map.entry("ref_code", "HTL-81"),
                        Map.entry("partner_listing_id", 14L),
                        Map.entry("rooms", "2"),
                        Map.entry("status", "upcoming")),
                Map.of(
                        "id", 80L,
                        "type", "attraction",
                        "title", "Museum Visit",
                        "subtitle", "Tunis",
                        "date", "2027-04-08T10:00:00Z",
                        "end_date", "2027-04-08T11:00:00Z",
                        "effective_price", new BigDecimal("25.00"),
                        "ref_code", "TOUR-80",
                        "status", "upcoming"));
        when(jdbc.queryForList(
                contains("FROM bookings"), eq(7L))).thenReturn(rows);

        Map<String, Object> response = controller.bookings(authenticatedRequest());

        List<?> bookings = (List<?>) response.get("bookings");
        assertEquals(2, bookings.size());
        Map<?, ?> hotel = (Map<?, ?>) bookings.getFirst();
        assertEquals("81", hotel.get("id"));
        assertEquals(new BigDecimal("120.00"), hotel.get("price"));
        assertEquals(14L, hotel.get("partner_listing_id"));
        assertEquals("2", hotel.get("rooms"));
        verify(jdbc).queryForList(
                contains("WHERE user_id = ?"), eq(7L));
    }

    @Test
    void invalidLoginReturnsLaravelValidationResponse() {
        when(jdbc.queryForList("SELECT id, password FROM users WHERE email = ?", "user@example.com"))
                .thenReturn(List.of());

        ResponseEntity<?> response = controller.login(Map.of(
                "email", "user@example.com",
                "password", "incorrect-password"), new MockHttpServletRequest());

        assertEquals(422, response.getStatusCode().value());
        assertEquals(Map.of(
                "message", "The given data was invalid.",
                "errors", Map.of("email", List.of("The provided credentials are incorrect."))),
                response.getBody());
    }

    @Test
    void repeatedWrongPasswordsLockTheAccountForAWhile() {
        when(jdbc.queryForList("SELECT id, password FROM users WHERE email = ?", "user@example.com"))
                .thenReturn(List.of());
        for (int i = 0; i < ApiController.LOGIN_FAILURES_PER_ACCOUNT; i++) {
            MockHttpServletRequest request = new MockHttpServletRequest();
            request.setRemoteAddr("203.0.113." + i);
            assertEquals(422, controller.login(Map.of(
                    "email", "user@example.com", "password", "guess" + i), request)
                    .getStatusCode().value());
        }

        MockHttpServletRequest fresh = new MockHttpServletRequest();
        fresh.setRemoteAddr("198.51.100.7");
        ResponseEntity<?> locked = controller.login(Map.of(
                "email", "USER@example.com", "password", "another"), fresh);

        assertEquals(429, locked.getStatusCode().value());
    }

    @Test
    void forgotPasswordReturnsGenericResponseAndRequestsCode() {
        ResponseEntity<?> response = controller.forgotPassword(Map.of("email", " User@Example.com "));

        assertEquals(200, response.getStatusCode().value());
        verify(emailCodes).requestCode("User@Example.com");
        assertEquals(
                "If an account exists for that email, a reset code has been sent.",
                ((Map<?, ?>) response.getBody()).get("message"));
    }

    @Test
    void forgotPasswordSurfacesMissingMailConfiguration() {
        doThrow(new ResponseStatusException(
                        HttpStatus.SERVICE_UNAVAILABLE, "Mail is not configured"))
                .when(emailCodes)
                .requestCode("user@example.com");

        ResponseEntity<?> response =
                controller.forgotPassword(Map.of("email", "user@example.com"));

        assertEquals(503, response.getStatusCode().value());
        assertEquals("Mail is not configured", ((Map<?, ?>) response.getBody()).get("message"));
    }

    @Test
    void verificationReturnsValidationErrorForInvalidCode() {
        when(emailCodes.verifyCode("user@example.com", "000000"))
                .thenReturn(false);

        ResponseEntity<?> response = controller.verifyResetCode(Map.of(
                "email", "user@example.com",
                "code", "000000"), visitFrom("192.0.2.1"));

        assertEquals(422, response.getStatusCode().value());
    }

    @Test
    void oneClientsWrongResetGuessesAreLimitedWithoutBlockingOthers() {
        when(emailCodes.verifyCode(any(String.class), any(String.class)))
                .thenReturn(false);
        for (int i = 0; i < ApiController.ResetGuessLimiter.MAX_FAILURES; i++) {
            assertEquals(422, controller.verifyResetCode(Map.of(
                    "email", "user@example.com", "code", "000000"),
                    visitFrom("203.0.113.9")).getStatusCode().value());
        }
        assertEquals(429, controller.verifyResetCode(Map.of(
                "email", "user@example.com", "code", "000000"),
                visitFrom("203.0.113.9")).getStatusCode().value());
        assertEquals(422, controller.verifyResetCode(Map.of(
                "email", "user@example.com", "code", "000000"),
                visitFrom("198.51.100.4")).getStatusCode().value());
    }

    @Test
    void passwordResetRequiresMatchingValidCode() {
        when(emailCodes.resetPassword(
                "user@example.com", "123456", "new-password"))
                .thenReturn(true);

        ResponseEntity<?> response = controller.resetPassword(Map.of(
                "email", "user@example.com",
                "code", "123456",
                "password", "new-password",
                "password_confirmation", "new-password"), visitFrom("192.0.2.1"));

        assertEquals(200, response.getStatusCode().value());
        verify(emailCodes).resetPassword(
                "user@example.com", "123456", "new-password");
    }

        @Test
        void offersReturnsFieldsAndHighlightsExpectedByFlutter() {
                when(jdbc.queryForList(contains("FROM offers"))).thenReturn(List.of(
                                new java.util.LinkedHashMap<>(Map.ofEntries(
                                                Map.entry("id", "istanbul-dream"),
                                                Map.entry("title", "Istanbul Dream"),
                                                Map.entry("location", "Istanbul"),
                                                Map.entry("country", "Turkey"),
                                                Map.entry("destination_code", "IST"),
                                                Map.entry("description", "Historic city break"),
                                                Map.entry("image_url", "https://example.com/istanbul.jpg"),
                                                Map.entry("price_per_person", new java.math.BigDecimal("1290.00")),
                                                Map.entry("flight_price_per_person", new java.math.BigDecimal("420.00")),
                                                Map.entry("hotel_price_per_night", new java.math.BigDecimal("95.00")),
                                                Map.entry("duration_nights", 7),
                                                Map.entry("rating", new java.math.BigDecimal("4.80")),
                                                Map.entry("review_count", 2340),
                                                Map.entry("highlights", "[\"Blue Mosque\",\"Hagia Sophia\"]"),
                                                Map.entry("is_featured", true),
                                                Map.entry("category", "cultural")))));

                Map<String, Object> response = controller.offers();
                List<?> offers = (List<?>) response.get("offers");
                Map<?, ?> offer = (Map<?, ?>) offers.getFirst();

                assertEquals(false, response.get("flight_link_schema_ready"));
                assertEquals(1, offers.size());
                assertEquals("istanbul-dream", offer.get("id"));
                assertEquals("IST", offer.get("destination_code"));
                assertEquals(List.of("Blue Mosque", "Hagia Sophia"), offer.get("highlights"));
                assertEquals(true, offer.get("is_featured"));
                assertEquals("Featured Offer", offer.get("badge"));
                assertEquals(new BigDecimal("1085.00"), offer.get("total_price_per_person"));
        }

    @Test
    void estimatedUnlinkedOfferUsesStoredTotalInsteadOfFlightAndHotelBreakdown() {
        when(jdbc.queryForObject(contains("SELECT EXISTS"), eq(Boolean.class)))
                .thenReturn(true);
        Map<String, Object> estimatedRow = new java.util.LinkedHashMap<>(Map.ofEntries(
                Map.entry("id", "libya-estimated-tripoli"),
                Map.entry("title", "Tripoli Heritage Week"),
                Map.entry("location", "Tripoli"),
                Map.entry("country", "Libya"),
                Map.entry("destination_code", ""),
                Map.entry("description", "Seven-day indicative itinerary"),
                Map.entry("image_url", ""),
                Map.entry("price_per_person", new BigDecimal("500.00")),
                Map.entry("flight_price_per_person", BigDecimal.ZERO),
                Map.entry("hotel_price_per_night", BigDecimal.ZERO),
                Map.entry("duration_nights", 6),
                Map.entry("rating", BigDecimal.ZERO),
                Map.entry("review_count", 0),
                Map.entry("highlights", "[]"),
                Map.entry("highlights_ar", "[]"),
                Map.entry("itinerary", "[]"),
                Map.entry("is_featured", false),
                Map.entry("category", "cultural"),
                Map.entry("badge", "Estimated · تقديري")));
        when(jdbc.queryForList(contains("FROM offers"))).thenReturn(List.of(estimatedRow));

        Map<String, Object> response = controller.offers();
        List<?> offers = (List<?>) response.get("offers");
        Map<?, ?> offer = (Map<?, ?>) offers.getFirst();

        assertEquals(true, response.get("flight_link_schema_ready"));
        assertEquals(null, offer.get("flight"));
        assertEquals(BigDecimal.ZERO, offer.get("flight_price_per_person"));
        assertEquals(new BigDecimal("500.00"), offer.get("price_per_person"));
        assertEquals(new BigDecimal("500.00"), offer.get("total_price_per_person"));
        assertEquals("Estimated · تقديري", offer.get("badge"));
    }

    @Test
    void curatedSearchUsesStoredCountryWhenCoordinatesAreUnknown() {
        when(jdbc.queryForList(contains("FROM tourist_monuments monument"),
                eq(""), eq(""), eq(""), eq("")))
                .thenReturn(List.of(
                        Map.of("id", "tripoli-place", "title", "Tripoli place",
                                "city", "Tripoli", "country", "Libya",
                                "location", "Tripoli, Libya", "tags_json", "[]",
                                "visit_count", 1L, "country_visit_count", 2L),
                        Map.of("id", "benghazi-place", "title", "Benghazi place",
                                "city", "Benghazi", "country", "Libya",
                                "location", "Benghazi, Libya", "tags_json", "[]",
                                "visit_count", 1L, "country_visit_count", 2L),
                        Map.of("id", "foreign-place", "title", "Foreign place",
                                "city", "Tunis", "country", "Tunisia",
                                "location", "Tunis, Tunisia", "tags_json", "[]")));

        Map<String, Object> response = controller.searchMonuments(
                "", null, "", "en", null, null, null,
                null, null, null, null, null, 40, 0, false);
        List<?> places = (List<?>) response.get("attractions");

        assertEquals(2, places.size());
        assertEquals(2, response.get("total_count"));
        assertEquals("database", response.get("source"));
        assertEquals(List.of("tripoli-place", "benghazi-place"),
                places.stream().map(place -> ((Map<?, ?>) place).get("id")).toList());
        for (Object raw : places) {
            Map<?, ?> place = (Map<?, ?>) raw;
            assertTrue(place.containsKey("latitude"));
            assertTrue(place.containsKey("longitude"));
            assertNull(place.get("latitude"));
            assertNull(place.get("longitude"));
            assertEquals(1L, place.get("visit_count"));
            assertEquals(2L, place.get("country_visit_count"));
        }
        verifyNoInteractions(openTripMapAttractionService);
    }

    @Test
    void monumentSearchReturnsVerifiedProviderPlacesAndCityStatus() {
        when(openTripMapAttractionService.searchAttractionsWithStatus(
                eq("Khoms"), eq("Libya"), eq("en"), eq(""), any(), any(), any(),
                any(), any(), any(), any()))
                .thenReturn(new OpenTripMapAttractionService.SearchOutcome(
                        List.of(Map.of(
                                "id", "N12345",
                                "name", "Leptis Magna",
                                "city", "Khoms",
                                "country", "Libya",
                                "category_tag", "historical",
                                "source_provider", "opentripmap",
                                "wikidata_id", "Q183733")),
                        true, 1, Map.of(), List.of(), List.of(), 1));

        Map<String, Object> response =
                controller.searchMonuments("Khoms", null, "Libya", "en");
        Map<?, ?> monument = (Map<?, ?>) ((List<?>) response.get("attractions")).getFirst();

        assertEquals("Leptis Magna", monument.get("name"));
        assertEquals("Khoms", monument.get("city"));
        assertEquals("Libya", monument.get("country"));
        assertEquals("historical", monument.get("category_tag"));
        assertEquals("Q183733", monument.get("wikidata_id"));
        assertEquals(true, response.get("city_found"));
        assertEquals("opentripmap", response.get("source"));
        assertEquals(List.of("opentripmap"), response.get("providers"));
        verify(openTripMapAttractionService).searchAttractionsWithStatus(
                "Khoms", "Libya", "en", "", null, null, null, null, null, null, null);
    }

    @Test
    void unifiedPlacesEndpointPassesFiltersAndPaginationToTheCatalog() {
        Map<String, Object> expected = Map.of(
                "places", List.of(Map.of("canonical_name", "Leptis Magna",
                        "country_code", "LY")),
                "total_count", 1L,
                "limit", 10,
                "offset", 20,
                "has_more", false);
        when(landmarkCatalogService.listCanonicalPlaces(
                "Leptis", "Khoms", "Libya", "historic", "en", 10, 20))
                .thenReturn(expected);

        Map<String, Object> actual = controller.listCanonicalPlaces(
                "Leptis", "Khoms", "Libya", "historic", "en", 10, 20);

        assertEquals(expected, actual);
        verify(landmarkCatalogService).listCanonicalPlaces(
                "Leptis", "Khoms", "Libya", "historic", "en", 10, 20);
    }

    @Test
    void placeIngestionUsesTheConfiguredOpenTripMapSource() {
        List<Map<String, Object>> records = List.of(Map.of(
                "xid", "N12345",
                "name", "Leptis Magna",
                "latitude", 32.64,
                "longitude", 14.29));
        when(landmarkCatalogService.ingestBatch("opentripmap", records))
                .thenReturn(records);

        Map<String, Object> response = controller.ingestCanonicalPlaces(
                Map.of("source", "opentripmap", "places", records));

        assertEquals(1, response.get("count"));
        assertEquals("opentripmap", response.get("source"));
        assertEquals(records, response.get("places"));
        verify(landmarkCatalogService).ingestBatch("opentripmap", records);
    }

    @Test
    void cityNotFoundIsDistinguishedFromAnEmptyLandmarkResult() {
        when(openTripMapAttractionService.searchAttractionsWithStatus(
                eq("No Such City"), eq("Libya"), eq("ar"), eq(""), any(), any(), any(),
                any(), any(), any(), any()))
                .thenReturn(new OpenTripMapAttractionService.SearchOutcome(
                        List.of(), false, 0, Map.of(), List.of(), List.of(), 0));

        Map<String, Object> response =
                controller.searchMonuments("No Such City", null, "Libya", "ar");

        assertEquals("opentripmap", response.get("source"));
        assertEquals(false, response.get("city_found"));
        assertEquals(List.of(), response.get("attractions"));
        verify(openTripMapAttractionService).searchAttractionsWithStatus(
                "No Such City", "Libya", "ar", "", null, null, null, null, null, null, null);
    }

    @Test
    void arabicCitySearchUsesCountryFilteredGeocodingBeforeOpenTripMap() {
        GeoapifyAirportService geocoder = mock(GeoapifyAirportService.class);
        searchAreasWith(geocoder);
        when(geocoder.resolveLocation("طرابلس", "ly"))
                .thenReturn(new GeoapifyAirportService.GeocodedPlace(
                        "Tripoli", "Tripoli", "Libya", "ly", "Tripoli District",
                        "Tripoli, Libya", "city", "geo-place", null, 32.89, 13.19));
        when(openTripMapAttractionService.searchAttractionsWithStatus(
                eq("Tripoli"), eq("Libya"), eq("ar"), eq(""),
                eq(32.89), eq(13.19),
                isNull(), isNull(), isNull(), isNull(), isNull()))
                .thenReturn(new OpenTripMapAttractionService.SearchOutcome(
                        List.of(Map.of(
                                "id", "P123",
                                "name", "Tripoli landmark",
                                "source_provider", "opentripmap")),
                        true, 1, Map.of(), List.of(), List.of(), 1));

        Map<String, Object> response =
                controller.searchMonuments("طرابلس", null, "ly", "ar");

        assertEquals("opentripmap", response.get("source"));
        assertEquals(1, ((List<?>) response.get("attractions")).size());
        verify(geocoder).resolveLocation("طرابلس", "ly");
        verify(openTripMapAttractionService).searchAttractionsWithStatus(
                "Tripoli", "Libya", "ar", "", 32.89, 13.19,
                null, null, null, null, null);
    }

    @Test
    void attractionSuggestionsUseTheOpenTripMapServerAdapter() {
        when(openTripMapAttractionService.suggestPlaces("Trip", "ar", null, null))
                .thenReturn(List.of(
                        Map.of("label", "طرابلس", "result_type", "city",
                                "latitude", 32.89, "longitude", 13.19),
                        Map.of("label", "Tunis", "result_type", "city",
                                "country_code", "TN"),
                        Map.of("label", "Somewhere", "result_type", "landmark")));

        Map<String, Object> response =
                controller.suggestAttractionPlaces("Trip", "ar");

        // The city is listed once, then its known landmarks. The provider's
        // copy of it, a place outside the country and one with no location at
        // all are left out.
        List<?> labels = ((List<?>) response.get("suggestions")).stream()
                .map(item -> ((Map<?, ?>) item).get("label")).toList();
        assertEquals("طرابلس", labels.getFirst());
        assertEquals(1, labels.stream().filter("طرابلس"::equals).count());
        assertTrue(labels.contains("السرايا الحمراء"));
        assertFalse(labels.contains("Tunis"));
        assertFalse(labels.contains("Somewhere"));
        verify(openTripMapAttractionService).suggestPlaces("Trip", "ar", null, null);
    }

    private Map<String, Object> searchFor(String city, String query) {
        return controller.searchMonuments(
                city, null, "", "ar", query, null, null, null, null, null, null,
                null, 40, 0, false);
    }

    private void providerReturns(double latitude, double longitude, String... names) {
        List<Map<String, Object>> places = java.util.Arrays.stream(names)
                .map(name -> Map.<String, Object>of(
                        "id", name, "name", name, "city", "", "category", "historical",
                        "latitude", latitude, "longitude", longitude))
                .toList();
        when(openTripMapAttractionService.searchAttractionsWithStatus(
                any(), any(), any(), any(), eq(latitude), eq(longitude),
                isNull(), isNull(), isNull(), isNull(), isNull()))
                .thenReturn(new OpenTripMapAttractionService.SearchOutcome(
                        places, true, places.size(), Map.of(), List.of(), List.of(),
                        places.size()));
    }

    @Test
    void anArabicCityNameFindsThatCityWithoutACountry() {
        providerReturns(32.3754, 15.0925, "Old Market Mosque");

        for (String typed : List.of("مصراتة", "مصراته", "مدينة مصراتة", "misurata")) {
            Map<?, ?> place = (Map<?, ?>) ((List<?>)
                    searchFor(typed, typed).get("attractions")).getFirst();
            assertEquals("Old Market Mosque", place.get("name"));
            assertEquals("مصراتة", place.get("city_ar"));
        }
    }

    @Test
    void anArabicLandmarkNameListsThatLandmarkFirst() {
        providerReturns(32.8983, 13.1753, "Gurgi Mosque", "Arch of Marcus Aurelius");

        for (String typed : List.of("قوس ماركوس", "marcus aurelius arch", "marcus")) {
            Map<String, Object> response = searchFor(typed, typed);
            List<?> places = (List<?>) response.get("attractions");
            assertEquals(2, places.size());
            assertEquals(2, response.get("total_count"));
            Map<?, ?> first = (Map<?, ?>) places.getFirst();
            assertEquals("Arch of Marcus Aurelius", first.get("name"));
            assertEquals("قوس ماركوس أوريليوس", first.get("name_ar"));
        }
    }

    private static List<?> valuesOf(Map<String, Object> response, String list, String field) {
        return ((List<?>) response.get(list)).stream()
                .map(item -> ((Map<?, ?>) item).get(field)).toList();
    }

    @Test
    void theDatasetAddsPhotosAndLandmarksToACitySearchWithoutDuplicates() {
        controller.setLandmarkDataset(new LandmarkDataset());
        providerReturns(32.8872, 13.1913, "Gurgi Mosque", "Unknown Ruin");

        Map<String, Object> response = searchFor("طرابلس", "طرابلس");

        List<?> names = valuesOf(response, "attractions", "name");
        assertEquals(1, names.stream().filter("Gurgi Mosque"::equals).count());
        assertTrue(names.contains("Tripoli Clock Tower"));
        assertFalse(names.contains("Ghirza"));
        // Without a photo from either source it is listed after the others.
        assertEquals("Unknown Ruin", names.getLast());
        assertEquals(names.size(), response.get("total_count"));
    }

    @Test
    void aCityChosenInArabicHasTheLandmarksItHasInEnglish() {
        controller.setLandmarkDataset(new LandmarkDataset());
        for (LibyanPlaces.Place city : LibyanPlaces.CITIES) {
            providerReturns(city.latitude(), city.longitude());
            List<List<?>> lists = List.of(city.name(), city.nameAr()).stream()
                    .<List<?>>map(name -> valuesOf(controller.searchMonuments(
                            name, null, "LY", "ar", null, city.latitude(), city.longitude(),
                            null, null, null, null, null, 100, 0, false),
                            "attractions", "id"))
                    .toList();
            assertEquals(lists.getFirst(), lists.getLast(), city.name());
        }
    }

    /** Three places of the map in Tripoli; the first has neither photo nor article. */
    private void providerReturnsAnUnknownPlace(String chosen) {
        List<Map<String, Object>> places = java.util.stream.Stream.of(
                Map.<String, Object>of("id", "Q1", "xid", "Q1", "name", "Turris ad Algam"),
                Map.<String, Object>of("id", "Q2", "xid", "Q2", "name", "Tripoli Zoo",
                        "wikipedia_url", "https://en.wikipedia.org/wiki/Tripoli_Zoo"),
                Map.<String, Object>of("id", "Q3", "xid", "Q3", "name", "Sghedeida"))
                .map(place -> {
                    Map<String, Object> row = new java.util.LinkedHashMap<>(place);
                    row.putAll(Map.of("city", "Tripoli", "category", "historical",
                            "source_provider", "opentripmap",
                            "latitude", 32.8872, "longitude", 13.1913));
                    return row;
                }).toList();
        when(openTripMapAttractionService.searchAttractionsWithStatus(
                any(), any(), any(), any(), any(), any(), any(), any(), any(), any(), eq(chosen)))
                .thenReturn(new OpenTripMapAttractionService.SearchOutcome(
                        places, true, 3, Map.of(), List.of(), List.of(), 3));
        when(openTripMapAttractionService.searchNearby(
                anyDouble(), anyDouble(), anyDouble(), any(), any())).thenReturn(places);
    }

    @Test
    void placesThatOnlyTheMapKnowsAreLeftOutOfListsAndTheirCount() {
        providerReturnsAnUnknownPlace(null);

        Map<String, Object> city = searchFor("طرابلس", "طرابلس");
        assertEquals(List.of("Tripoli Zoo"), valuesOf(city, "attractions", "name"));
        assertEquals(1, city.get("total_count"));
        assertEquals(List.of("Tripoli Zoo"), valuesOf(controller.nearbyAttractions(
                32.8872, 13.1913, 5000, null, "ar"), "attractions", "name"));
    }

    @Test
    void aPlaceThatIsChosenFromTheSuggestionsIsShownWhateverIsKnownOfIt() {
        providerReturnsAnUnknownPlace("Q1");

        Map<String, Object> chosen = controller.searchMonuments(
                "Tripoli", null, "LY", "en", null, 32.8872, 13.1913,
                null, null, null, null, "Q1", 40, 0, false);
        assertEquals(java.util.Set.of("Turris ad Algam", "Tripoli Zoo"),
                new java.util.HashSet<>(valuesOf(chosen, "attractions", "name")));
    }

    @Test
    void aLandmarkOnlyInTheDatasetIsFoundAndListedFirst() {
        controller.setLandmarkDataset(new LandmarkDataset());
        providerReturns(30.94691, 14.55125, "Desert Well");

        for (String typed : List.of("قرزة", "Ghirza", "ghirz")) {
            Map<String, Object> response = searchFor(typed, typed);
            assertEquals("Ghirza", valuesOf(response, "attractions", "name").getFirst());
            assertEquals(true, response.get("city_found"));
        }
        // The same landmark chosen from the suggestions, with its position.
        Map<String, Object> chosen = controller.searchMonuments(
                "بني وليد", null, "LY", "ar", "قرزة", 30.94691, 14.55125,
                null, null, null, null, null, 40, 0, false);
        assertEquals("Ghirza", valuesOf(chosen, "attractions", "name").getFirst());
    }

    @Test
    void theDatasetAnswersWhileTheProviderIsUnavailable() {
        controller.setLandmarkDataset(new LandmarkDataset());
        when(openTripMapAttractionService.searchAttractionsWithStatus(
                any(), any(), any(), any(), any(), any(), any(), any(), any(), any(), any()))
                .thenThrow(new ResponseStatusException(HttpStatus.SERVICE_UNAVAILABLE));

        assertTrue(valuesOf(searchFor("غات", "غات"), "attractions", "name")
                .contains("Ghat Fortress"));
    }

    @Test
    void suggestionsListADatasetLandmarkOnce() {
        controller.setLandmarkDataset(new LandmarkDataset());
        when(openTripMapAttractionService.suggestPlaces(any(), any(), any(), any()))
                .thenReturn(List.of(Map.of("label", "Red Castle Museum",
                        "result_type", "landmark", "place_id", "N1",
                        "latitude", 32.8956, "longitude", 13.1806)));

        assertEquals(List.of("Red Castle"), valuesOf(
                controller.suggestAttractionPlaces("red castle", "en"), "suggestions", "label"));
        assertEquals("قرزة", valuesOf(
                controller.suggestAttractionPlaces("قرز", "ar"), "suggestions", "label")
                .getFirst());
    }

    @Test
    void countryOnlySearchUsesOnlyOpenTripMap() {
        when(openTripMapAttractionService.searchAttractionsWithStatus(
                eq(""), eq("Indonesia"), eq("en"), eq(""), any(), any(), any(),
                any(), any(), any(), any()))
                .thenReturn(new OpenTripMapAttractionService.SearchOutcome(
                        List.of(Map.of("id", "N6789", "name", "Bali place")),
                        true, 1, Map.of(), List.of(), List.of(), 1));

        Map<String, Object> response =
                controller.searchMonuments("", null, "Indonesia", "en");

        assertEquals("opentripmap", response.get("source"));
        verify(openTripMapAttractionService).searchAttractionsWithStatus(
                "", "Indonesia", "en", "", null, null, null, null, null, null, null);
    }

    @Test
    void attractionVisitStoresOnlyAHashAndIncrementsTheCountOnce() {
        String visitorId = "0123456789abcdef0123456789abcdef";
        when(jdbc.queryForObject(
                contains("FROM tourist_monuments"), eq(Boolean.class), eq("place-1")))
                .thenReturn(true);
        when(jdbc.update(
                contains("INSERT INTO attraction_visit_dedup"),
                eq("place-1"), any(String.class)))
                .thenReturn(1);

        Map<String, Object> result = controller.recordAttractionVisit(
                "place-1", Map.of("visitor_id", visitorId), visitFrom("192.0.2.1"));

        assertEquals(Boolean.TRUE, result.get("counted"));
        verify(jdbc).update(
                contains("INSERT INTO attraction_visit_dedup"),
                eq("place-1"),
                org.mockito.ArgumentMatchers.<String>argThat(
                        hash -> hash.matches("^[a-f0-9]{64}$") && !hash.equals(visitorId)));
        verify(jdbc).update(contains("INSERT INTO attraction_visit_counts"), eq("place-1"));
    }

    @Test
    void duplicateAttractionVisitDoesNotIncrementTheAggregate() {
        String visitorId = "0123456789abcdef0123456789abcdef";
        when(jdbc.queryForObject(
                contains("FROM tourist_monuments"), eq(Boolean.class), eq("place-1")))
                .thenReturn(true);
        when(jdbc.update(
                contains("INSERT INTO attraction_visit_dedup"),
                eq("place-1"), any(String.class)))
                .thenReturn(0);

        Map<String, Object> result = controller.recordAttractionVisit(
                "place-1", Map.of("visitor_id", visitorId), visitFrom("192.0.2.1"));

        assertEquals(Boolean.FALSE, result.get("counted"));
        verify(jdbc, never()).update(
                contains("INSERT INTO attraction_visit_counts"), eq("place-1"));
    }

    @Test
    void oneClientCannotInflateAPlaceByRotatingVisitorIds() {
        when(jdbc.queryForObject(
                contains("FROM tourist_monuments"), eq(Boolean.class), eq("place-1")))
                .thenReturn(true);
        when(jdbc.update(
                contains("INSERT INTO attraction_visit_dedup"),
                eq("place-1"), any(String.class)))
                .thenReturn(1);

        int counted = 0;
        for (int i = 0; i < 8; i++) {
            Map<String, Object> result = controller.recordAttractionVisit(
                    "place-1", Map.of("visitor_id", String.format("%032x", i + 1)),
                    visitFrom("203.0.113.7"));
            if (Boolean.TRUE.equals(result.get("counted"))) counted++;
        }

        assertEquals(ApiController.VisitClientLimiter.MAX_COUNTED_PER_PLACE, counted);
        verify(jdbc, times(counted)).update(
                contains("INSERT INTO attraction_visit_counts"), eq("place-1"));
        Map<String, Object> other = controller.recordAttractionVisit(
                "place-1", Map.of("visitor_id", String.format("%032x", 99)),
                visitFrom("198.51.100.4"));
        assertEquals(Boolean.TRUE, other.get("counted"));
    }

    @Test
    void oneClientsBurstDoesNotBlockOtherClients() {
        when(jdbc.queryForObject(
                contains("FROM tourist_monuments"), eq(Boolean.class), any(String.class)))
                .thenReturn(true);
        when(jdbc.update(
                contains("INSERT INTO attraction_visit_dedup"),
                any(String.class), any(String.class)))
                .thenReturn(1);

        for (int i = 0; i < 10; i++) {
            controller.recordAttractionVisit(
                    "place-" + i, Map.of("visitor_id", String.format("%032x", i + 1)),
                    visitFrom("203.0.113.7"));
        }
        ResponseStatusException error = assertThrows(ResponseStatusException.class,
                () -> controller.recordAttractionVisit(
                        "place-x", Map.of("visitor_id", String.format("%032x", 77)),
                        visitFrom("203.0.113.7")));
        assertEquals(HttpStatus.TOO_MANY_REQUESTS, error.getStatusCode());

        Map<String, Object> other = controller.recordAttractionVisit(
                "place-1", Map.of("visitor_id", String.format("%032x", 78)),
                visitFrom("198.51.100.4"));
        assertEquals(Boolean.TRUE, other.get("counted"));
    }

    private static MockHttpServletRequest visitFrom(String address) {
        MockHttpServletRequest request = new MockHttpServletRequest();
        request.setRemoteAddr(address);
        return request;
    }

    @Test
    void attractionVisitRejectsMalformedVisitorIdentifiersBeforeDatabaseWrites() {
        ResponseStatusException error = assertThrows(ResponseStatusException.class,
                () -> controller.recordAttractionVisit(
                        "place-1", Map.of("visitor_id", "not-a-random-device-token"),
                        visitFrom("192.0.2.1")));

        assertEquals(HttpStatus.UNPROCESSABLE_ENTITY, error.getStatusCode());
        verifyNoInteractions(jdbc);
    }

    private ResponseEntity<?> askForSignUpCode(String email, String address) {
        MockHttpServletRequest request = new MockHttpServletRequest();
        request.setRemoteAddr(address);
        return controller.sendSignUpCode(Map.of("email", email), request);
    }

    @Test
    void aSignUpCodeIsSentOnlyToAWellFormedNewAddress() {
        assertEquals(422, askForSignUpCode("not-an-email", "192.0.2.1").getStatusCode().value());
        verifyNoInteractions(emailCodes);

        when(emailCodes.requestSignUpCode("new@example.com")).thenReturn(true);
        assertEquals(200, askForSignUpCode(" new@example.com ", "192.0.2.1").getStatusCode().value());

        when(emailCodes.requestSignUpCode("user@example.com")).thenReturn(false);
        ResponseEntity<?> taken = askForSignUpCode("user@example.com", "192.0.2.1");
        assertEquals(422, taken.getStatusCode().value());
        assertEquals(Map.of("email", List.of("The email has already been taken.")),
                ((Map<?, ?>) taken.getBody()).get("errors"));
    }

    @Test
    void noSignUpCodeIsSentForAUserNameThatCannotBeUsed() {
        when(emailCodes.requestSignUpCode(any())).thenReturn(true);
        when(jdbc.queryForObject(contains("attname = 'username'"), eq(Boolean.class))).thenReturn(true);
        when(jdbc.queryForObject("SELECT COUNT(*) FROM users WHERE username = ?",
                Integer.class, "ali_99")).thenReturn(1);
        for (var refused : Map.of("1 bad", "USERNAME_INVALID", " Ali_99 ", "USERNAME_TAKEN").entrySet()) {
            ResponseStatusException error = assertThrows(ResponseStatusException.class,
                    () -> controller.sendSignUpCode(
                            Map.of("email", "new@example.com", "username", refused.getKey()),
                            new MockHttpServletRequest()));
            assertEquals(refused.getValue(), error.getReason());
        }
        verify(emailCodes, never()).requestSignUpCode(any());

        assertEquals(200, controller.sendSignUpCode(
                Map.of("email", "new@example.com", "username", "free_name"),
                new MockHttpServletRequest()).getStatusCode().value());
    }

    @Test
    void signUpCodesSayWhyTheyWereNotSent() {
        when(emailCodes.requestSignUpCode(any())).thenThrow(new ResponseStatusException(
                HttpStatus.SERVICE_UNAVAILABLE, "EMAIL_NOT_CONFIGURED"));

        ResponseEntity<?> response = askForSignUpCode("new@example.com", "192.0.2.1");

        assertEquals(503, response.getStatusCode().value());
        assertEquals(Map.of("message", "EMAIL_NOT_CONFIGURED"), response.getBody());
    }

    @Test
    void oneAddressCannotSendCodesToEveryone() {
        when(emailCodes.requestSignUpCode(any())).thenReturn(true);
        for (int i = 0; i < ApiController.SIGN_UP_CODES_PER_HOUR; i++) {
            assertEquals(200, askForSignUpCode("a" + i + "@example.com", "192.0.2.9")
                    .getStatusCode().value());
        }
        assertEquals(429, askForSignUpCode("last@example.com", "192.0.2.9").getStatusCode().value());
        assertEquals(200, askForSignUpCode("last@example.com", "192.0.2.10").getStatusCode().value());
    }

    private ResponseEntity<?> signUp(String code, String address) {
        MockHttpServletRequest request = new MockHttpServletRequest();
        request.setRemoteAddr(address);
        return controller.register("Test User", "new@example.com", "123456789",
                "password123", "password123", code, null, null, request);
    }

    @Test
    void noAccountIsOpenedWithoutTheCodeOfTheEmail() {
        for (String code : new String[] {null, "", "000000"}) {
            ResponseEntity<?> response = signUp(code, "192.0.2.20");
            assertEquals(422, response.getStatusCode().value());
            assertEquals(Map.of("code", List.of("The code is invalid or expired.")),
                    ((Map<?, ?>) response.getBody()).get("errors"));
        }
        verify(jdbc, never()).update(
                any(org.springframework.jdbc.core.PreparedStatementCreator.class),
                any(org.springframework.jdbc.support.KeyHolder.class));
    }

    @Test
    void wrongSignUpCodesAreLimitedPerAddress() {
        for (int i = 0; i < ApiController.ResetGuessLimiter.MAX_FAILURES; i++) {
            assertEquals(422, signUp("000000", "192.0.2.21").getStatusCode().value());
        }
        assertEquals(429, signUp("000000", "192.0.2.21").getStatusCode().value());
        verify(emailCodes, times(ApiController.ResetGuessLimiter.MAX_FAILURES))
                .useSignUpCode("new@example.com", "000000");
    }

    @Test
    void duplicateRegistrationEmailReturnsLaravelValidationResponse() {
        when(emailCodes.useSignUpCode(any(), eq("123456"))).thenReturn(true);
        when(jdbc.queryForObject("SELECT COUNT(*) FROM users WHERE LOWER(email) = ?", Integer.class, "user@example.com"))
                .thenReturn(1);

        ResponseEntity<?> response = controller.register(
                "Test User", "user@example.com", "123456789", "password123", "password123", "123456", null, null,
                new MockHttpServletRequest());

        assertEquals(422, response.getStatusCode().value());
        assertEquals(Map.of(
                "message", "The given data was invalid.",
                "errors", Map.of("email", List.of("The email has already been taken."))),
                response.getBody());
    }

    @Test
    void registrationRefusesAnInvalidUserName() {
        ResponseStatusException error = assertThrows(ResponseStatusException.class,
                () -> controller.register(
                        "Test User", "new@example.com", "123456789", "password123", "password123", "123456",
                        "1 bad", null, new MockHttpServletRequest()));

        assertEquals("USERNAME_INVALID", error.getReason());
        verifyNoInteractions(jdbc);
    }

    @Test
    void registrationHonoursTheSharedDatabaseLimit() {
        when(emailCodes.useSignUpCode(any(), eq("123456"))).thenReturn(true);
        SharedRateLimiter shared = org.mockito.Mockito.mock(SharedRateLimiter.class);
        when(shared.allowed(any(), any(), any(), org.mockito.ArgumentMatchers.anyInt()))
                .thenReturn(true);
        when(shared.tryAcquire(eq("register"), any(), any(), eq(5))).thenReturn(false);
        controller.setSharedRateLimiter(shared);

        ResponseStatusException error = assertThrows(ResponseStatusException.class,
                () -> controller.register(
                        "Test User", "new@example.com", "123456789", "password123", "password123", "123456",
                        null, null, new MockHttpServletRequest()));

        assertEquals(429, error.getStatusCode().value());
    }

    @Test
    void registrationTreatsACaseVariantOfAnExistingEmailAsTaken() {
        when(emailCodes.useSignUpCode(any(), eq("123456"))).thenReturn(true);
        when(jdbc.queryForObject("SELECT COUNT(*) FROM users WHERE LOWER(email) = ?", Integer.class, "supplier@acme.example"))
                .thenReturn(1);

        ResponseEntity<?> response = controller.register(
                "Look Alike", "  Supplier@ACME.example ", "123456789", "password123", "password123", "123456", null, null,
                new MockHttpServletRequest());

        assertEquals(422, response.getStatusCode().value());
        verify(jdbc, never()).update(
                any(org.springframework.jdbc.core.PreparedStatementCreator.class),
                any(org.springframework.jdbc.support.KeyHolder.class));
    }

    @Test
    void rejectsAFlightThatOverlapsAnExistingCustomerTrip() {
        when(jdbc.queryForList(contains("FOR UPDATE"), eq(7L)))
                .thenReturn(List.of(Map.of("id", 7L)));
        when(jdbc.queryForList(contains("FROM trips"), eq(7L)))
                .thenReturn(List.of(Map.of(
                        "departure_date", Timestamp.valueOf("2026-11-10 10:00:00"),
                        "arrival_date", "2026-11-10T17:00",
                        "status", "upcoming")));
        MockHttpServletRequest request = authenticatedRequest();

        ResponseEntity<?> response = controller.createTrip(Map.of(
                "origin_code", "JFK",
                "origin_city", "New York",
                "destination_code", "LHR",
                "destination_city", "London",
                "departure_date", "2026-11-10T10:00:00Z",
                "arrival_date", "2026-11-10T17:00:00Z",
                "flight_number", "ZT100"), request);

        assertEquals(409, response.getStatusCode().value());
        assertEquals(Map.of("message", "FLIGHT_SCHEDULE_CONFLICT"), response.getBody());
        verify(jdbc, never()).update(any(org.springframework.jdbc.core.PreparedStatementCreator.class),
                any(org.springframework.jdbc.support.KeyHolder.class));
    }

    @Test
    void tripInsertBindsOffsetTimestampsAsUtcInstants() throws Exception {
        when(jdbc.queryForList(contains("FOR UPDATE"), eq(7L)))
                .thenReturn(List.of(Map.of("id", 7L)));
        when(jdbc.queryForList(contains("FROM trips"), eq(7L)))
                .thenReturn(List.of());
        when(jdbc.update(any(org.springframework.jdbc.core.PreparedStatementCreator.class),
                any(org.springframework.jdbc.support.KeyHolder.class)))
                .thenAnswer(invocation -> {
                    org.springframework.jdbc.support.KeyHolder holder = invocation.getArgument(1);
                    holder.getKeyList().add(Map.of("GENERATED_KEY", 99L));
                    return 1;
                });
        when(jdbc.queryForMap(contains("SELECT trips.*"), eq(99L)))
                .thenReturn(new java.util.LinkedHashMap<>(Map.of("id", 99L)));

        controller.createTrip(Map.of(
                "origin_code", "MRA",
                "origin_city", "Misrata",
                "destination_code", "MJI",
                "destination_city", "Tripoli",
                "departure_date", "2026-11-10T10:00:00+02:00",
                "arrival_date", "2026-11-10T13:00:00+02:00",
                "return_date", "2026-11-20T08:00:00-05:00",
                "flight_number", "ZT300"), authenticatedRequest());

        org.mockito.ArgumentCaptor<org.springframework.jdbc.core.PreparedStatementCreator> creator =
                org.mockito.ArgumentCaptor.forClass(
                        org.springframework.jdbc.core.PreparedStatementCreator.class);
        verify(jdbc).update(creator.capture(),
                any(org.springframework.jdbc.support.KeyHolder.class));
        java.sql.Connection connection = mock(java.sql.Connection.class);
        java.sql.PreparedStatement statement = mock(java.sql.PreparedStatement.class);
        when(connection.prepareStatement(any(String.class), org.mockito.AdditionalMatchers.aryEq(new String[]{"id"})))
                .thenReturn(statement);
        creator.getValue().createPreparedStatement(connection);

        verify(statement).setObject(8, java.time.OffsetDateTime.parse("2026-11-10T08:00Z"));
        verify(statement).setObject(9, java.time.OffsetDateTime.parse("2026-11-20T13:00Z"));
        verify(statement).setObject(18, "2026-11-10T11:00Z");
    }

    @Test
    void aFlightBookingCannotUseAHotelPartnerListing() {
        when(jdbc.queryForList(contains("FROM partner_listings l"), eq(51L)))
                .thenReturn(List.of(Map.of(
                        "id", 51L,
                        "partner_id", 9L,
                        "type", "hotel",
                        "active", true,
                        "price", 150)));

        ResponseStatusException error = assertThrows(
                ResponseStatusException.class,
                () -> controller.createTrip(Map.of(
                        "origin_code", "MJI",
                        "origin_city", "Tripoli",
                        "destination_code", "CAI",
                        "destination_city", "Cairo",
                        "departure_date", "2026-11-10T08:00:00",
                        "arrival_date", "2026-11-10T10:00:00",
                        "flight_number", "MANUAL-1",
                        "partner_listing_id", 51), authenticatedRequest()));

        assertEquals(422, error.getStatusCode().value());
        verify(jdbc, never()).update(any(
                org.springframework.jdbc.core.PreparedStatementCreator.class),
                any(org.springframework.jdbc.support.KeyHolder.class));
    }

    @Test
    void tripsEndpointRefusesPartnerFlightsSoNoSeatIsSoldBelowItsFare() {
        // It used to charge one economy seat yet reserve passenger_count
        // seats in any cabin. Partner seats are sold at /bookings/confirm.
        when(jdbc.queryForList(contains("FROM partner_listings l"), eq(51L)))
                .thenReturn(List.of(Map.of(
                        "id", 51L,
                        "partner_id", 9L,
                        "type", "flight",
                        "active", true,
                        "price", 150)));

        ResponseStatusException error = assertThrows(
                ResponseStatusException.class,
                () -> controller.createTrip(Map.of(
                        "origin_code", "MRA",
                        "origin_city", "Misrata",
                        "destination_code", "MJI",
                        "destination_city", "Tripoli",
                        "departure_date", "2026-11-10T08:00:00",
                        "arrival_date", "2026-11-10T10:00:00",
                        "flight_number", "YL-51",
                        "seat_class", "First",
                        "partner_listing_id", 51,
                        "passenger_count", 120), authenticatedRequest()));

        assertEquals(422, error.getStatusCode().value());
        verify(jdbc, never()).queryForObject(
                eq("SELECT public.zentrip_adjust_listing_inventory(?, ?, ?, ?)"),
                eq(Boolean.class), any(), any(), any(), any());
        verify(jdbc, never()).update(
                any(org.springframework.jdbc.core.PreparedStatementCreator.class),
                any(org.springframework.jdbc.support.KeyHolder.class));
    }

    @Test
    void rejectsAnotherFlightOnTheSameCalendarDateEvenWhenTimesDoNotOverlap() {
        when(jdbc.queryForList(contains("FOR UPDATE"), eq(7L)))
                .thenReturn(List.of(Map.of("id", 7L)));
        when(jdbc.queryForList(contains("FROM trips"), eq(7L)))
                .thenReturn(List.of(Map.of(
                        "departure_date", Timestamp.valueOf("2026-10-17 06:00:00"),
                        "arrival_date", "2026-10-17T08:00",
                        "airline", "First Airline",
                        "status", "upcoming")));

        ResponseEntity<?> response = controller.createTrip(Map.of(
                "origin_code", "JFK",
                "origin_city", "New York",
                "destination_code", "LHR",
                "destination_city", "London",
                "departure_date", "2026-10-17T17:00:00Z",
                "arrival_date", "2026-10-17T20:00:00Z",
                "flight_number", "ZT200",
                "airline", "Different Airline"), authenticatedRequest());

        assertEquals(409, response.getStatusCode().value());
        assertEquals(Map.of("message", "FLIGHT_SCHEDULE_CONFLICT"), response.getBody());
        verify(jdbc, never()).update(any(org.springframework.jdbc.core.PreparedStatementCreator.class),
                any(org.springframework.jdbc.support.KeyHolder.class));
    }

    @Test
    void rejectsFlightDuringExistingRoundTripReturnWindow() {
        when(jdbc.queryForList(contains("FOR UPDATE"), eq(7L)))
                .thenReturn(List.of(Map.of("id", 7L)));
        when(jdbc.queryForList(contains("FROM trips"), eq(7L)))
                .thenReturn(List.of(Map.of(
                        "departure_date", Timestamp.valueOf("2026-11-10 10:00:00"),
                        "arrival_date", "2026-11-10T17:00",
                        "return_date", Timestamp.valueOf("2026-11-20 00:00:00"),
                        "status", "upcoming")));

        ResponseEntity<?> response = controller.createTrip(Map.of(
                "origin_code", "DXB",
                "origin_city", "Dubai",
                "destination_code", "CAI",
                "destination_city", "Cairo",
                "departure_date", "2026-11-15T10:00:00Z",
                "arrival_date", "2026-11-15T13:00:00Z",
                "flight_number", "ZT200"), authenticatedRequest());

        assertEquals(409, response.getStatusCode().value());
        assertEquals(Map.of("message", "FLIGHT_SCHEDULE_CONFLICT"), response.getBody());
        verify(jdbc, never()).update(any(org.springframework.jdbc.core.PreparedStatementCreator.class),
                any(org.springframework.jdbc.support.KeyHolder.class));
    }

        @Test
        void genericBookingEndpointCannotBypassFlightScheduleChecks() {
                ResponseStatusException exception = assertThrows(
                                ResponseStatusException.class,
                                () -> controller.createBooking(Map.of(
                                                "type", "flight",
                                                "title", "New York to London",
                                                "subtitle", "ZT100",
                                                "date", "2026-11-10T10:00:00Z"), authenticatedRequest()));

                assertEquals(422, exception.getStatusCode().value());
                verifyNoInteractions(jdbc);
        }

        @Test
        void flightCancellationKeepsTripAndStartsRefundReview() {
                when(jdbc.queryForList(contains("FOR UPDATE"), eq(12L), eq(7L)))
                                .thenReturn(List.of(Map.of(
                                                "id", 12L,
                                                "status", "upcoming",
                                                                "partner_listing_id", 51L,
                                                                "passenger_count", "2",
                                                                "refund_status", "",
                                                                "refund_method", "")));
                when(jdbc.update(contains("jsonb_build_object"), eq(12L), eq(7L))).thenReturn(1);
                when(jdbc.queryForObject(
                                eq("SELECT public.zentrip_adjust_listing_inventory(?, ?, ?, ?)"),
                                eq(Boolean.class), eq(51L), eq("flight_seats"), eq(2), eq(true)))
                                .thenReturn(true);

                ResponseEntity<?> response = controller.deleteTrip(12L, authenticatedRequest());

                assertEquals(200, response.getStatusCode().value());
                assertEquals(Map.of(
                                "status", "cancelled",
                                "refund_status", "pending_airline_review",
                                "refund_method", "original_payment_method"), response.getBody());
                verify(jdbc).queryForObject(
                                eq("SELECT public.zentrip_adjust_listing_inventory(?, ?, ?, ?)"),
                                eq(Boolean.class), eq(51L), eq("flight_seats"), eq(2), eq(true));
                verify(jdbc, never()).update(contains("DELETE FROM trips"), eq(12L), eq(7L));
        }

        @Test
        void repeatedFlightCancellationDoesNotRestartRefundProcessing() {
                when(jdbc.queryForList(contains("FOR UPDATE"), eq(12L), eq(7L)))
                                .thenReturn(List.of(Map.of(
                                                "id", 12L,
                                                "status", "cancelled",
                                                "partner_listing_id", 51L,
                                                "passenger_count", "2",
                                                "refund_status", "pending_airline_review",
                                                "refund_method", "original_payment_method")));

                ResponseEntity<?> response = controller.deleteTrip(12L, authenticatedRequest());

                assertEquals(200, response.getStatusCode().value());
                assertEquals("pending_airline_review", ((Map<?, ?>) response.getBody()).get("refund_status"));
                verify(jdbc, never()).update(contains("jsonb_build_object"), eq(12L), eq(7L));
                verify(jdbc, never()).update(contains("$.seats_available"), eq(2), eq(51L));
        }

            @Test
            void rejectsHotelBookingThatOverlapsAnExistingStay() {
                when(jdbc.queryForList(contains("FOR UPDATE"), eq(7L)))
                        .thenReturn(List.of(Map.of("id", 7L)));
                when(jdbc.queryForList(contains("FROM bookings"), eq(7L), eq("hotel")))
                        .thenReturn(List.of(Map.of(
                                "title", "City Hotel",
                                "date", Timestamp.valueOf("2026-11-10 15:00:00"),
                                "end_date", "2026-11-14T11:00:00")));

                ResponseEntity<?> response = controller.createBooking(Map.of(
                        "type", "hotel",
                        "title", "Another Hotel",
                        "subtitle", "Cairo",
                        "date", "2026-11-12T15:00:00Z",
                        "end_date", "2026-11-15T11:00:00Z",
                        "price", 350), authenticatedRequest());

                assertEquals(409, response.getStatusCode().value());
                assertEquals(Map.of("message", "BOOKING_SCHEDULE_CONFLICT"), response.getBody());
                verify(jdbc, never()).update(any(org.springframework.jdbc.core.PreparedStatementCreator.class),
                        any(org.springframework.jdbc.support.KeyHolder.class));
            }

    @Test
    void rejectsCarRentalThatOverlapsAnExistingRental() {
        when(jdbc.queryForList(contains("FOR UPDATE"), eq(7L)))
                .thenReturn(List.of(Map.of("id", 7L)));
        when(jdbc.queryForList(contains("FROM bookings"), eq(7L), eq("car")))
                .thenReturn(List.of(Map.of(
                        "title", "Sedan",
                        "date", Timestamp.valueOf("2026-11-10 09:00:00"),
                        "end_date", "2026-11-12T09:00:00")));

        ResponseEntity<?> response = controller.createBooking(Map.of(
                "type", "car",
                "title", "SUV",
                "subtitle", "Airport",
                "date", "2026-11-11T12:00:00Z",
                "end_date", "2026-11-13T12:00:00Z",
                "price", 200), authenticatedRequest());

        assertEquals(409, response.getStatusCode().value());
        assertEquals(Map.of("message", "BOOKING_SCHEDULE_CONFLICT"), response.getBody());
    }

    @Test
    void cancelsOwnedHotelBookingAndRestoresReservedRooms() {
        when(jdbc.queryForList(contains("FROM bookings"), eq(18L), eq(7L)))
                .thenReturn(List.of(Map.of(
                        "status", "upcoming",
                        "type", "hotel",
                        "partner_listing_id", 42L,
                        "hotel_rooms_reserved", 2)));
        when(jdbc.update(contains("UPDATE bookings SET status = 'cancelled'"),
                eq(18L), eq(7L))).thenReturn(1);
        when(jdbc.queryForObject(
                eq("SELECT public.zentrip_adjust_listing_inventory(?, ?, ?, ?)"),
                eq(Boolean.class), eq(42L), eq("hotel_rooms"), eq(2), eq(true)))
                .thenReturn(true);

        ResponseEntity<?> response = controller.cancelBooking(18L, authenticatedRequest());

        assertEquals(200, response.getStatusCode().value());
        assertEquals(Map.of("status", "cancelled"), response.getBody());
        verify(jdbc).update(contains("UPDATE bookings SET status = 'cancelled'"),
                eq(18L), eq(7L));
        verify(jdbc).queryForObject(
                eq("SELECT public.zentrip_adjust_listing_inventory(?, ?, ?, ?)"),
                eq(Boolean.class), eq(42L), eq("hotel_rooms"), eq(2), eq(true));
    }

    @Test
    void cannotCancelAnotherUsersBooking() {
        when(jdbc.queryForList(contains("FROM bookings"), eq(18L), eq(7L)))
                .thenReturn(List.of());

        ResponseStatusException exception = assertThrows(
                ResponseStatusException.class,
                () -> controller.cancelBooking(18L, authenticatedRequest()));

        assertEquals(404, exception.getStatusCode().value());
        verify(jdbc, never()).update(contains("UPDATE bookings SET status = 'cancelled'"),
                eq(18L), eq(7L));
    }

    @Test
    void completedBookingCannotBeCancelled() {
        when(jdbc.queryForList(contains("FROM bookings"), eq(18L), eq(7L)))
                .thenReturn(List.of(Map.of("status", "completed")));

        ResponseStatusException exception = assertThrows(
                ResponseStatusException.class,
                () -> controller.cancelBooking(18L, authenticatedRequest()));

        assertEquals(409, exception.getStatusCode().value());
        verify(jdbc, never()).update(contains("UPDATE bookings SET status = 'cancelled'"),
                eq(18L), eq(7L));
    }

    @Test
    void closedTaxiServiceRefusesBookingsBeforePayment() {
        controller.setTaxiEnabled(false);
        ResponseStatusException check = assertThrows(ResponseStatusException.class,
                () -> controller.transferAvailability(
                        "2026-11-10T10:30:00", 30, authenticatedRequest()));
        ResponseStatusException booking = assertThrows(ResponseStatusException.class,
                () -> controller.createTransfer(
                        Map.of("pickup_time", "2026-11-10T10:30:00"), authenticatedRequest()));

        assertEquals(HttpStatus.SERVICE_UNAVAILABLE, check.getStatusCode());
        assertEquals("TAXI_COMING_SOON", check.getReason());
        assertEquals("TAXI_COMING_SOON", booking.getReason());
    }

    @Test
    void rejectsOverlappingTaxiBookingsForTheSameCustomer() {
        when(jdbc.queryForList(contains("FOR UPDATE"), eq(7L)))
                .thenReturn(List.of(Map.of("id", 7L)));
        when(jdbc.queryForList(contains("FROM transfers"), eq(7L)))
                .thenReturn(List.of(Map.of(
                        "pickup_time", java.time.OffsetDateTime.parse("2026-11-10T10:00:00Z"),
                        "duration_minutes", 45,
                        "status", "confirmed")));

        ResponseEntity<?> response = controller.createTransfer(Map.of(
                "provider_name", "Scoutly Taxi",
                "vehicle_type", "sedan",
                "pickup_location", "Airport",
                "dropoff_location", "Hotel",
                "pickup_time", "2026-11-10T10:30:00",
                "duration_minutes", 30,
                "price", 35,
                "passengers", 2), authenticatedRequest());

        assertEquals(409, response.getStatusCode().value());
        assertEquals(Map.of("message", "TAXI_SCHEDULE_CONFLICT"), response.getBody());
        verify(jdbc, never()).update(any(org.springframework.jdbc.core.PreparedStatementCreator.class),
                any(org.springframework.jdbc.support.KeyHolder.class));
    }

    @Test
    void partnerTransferRejectsAPartyLargerThanTheListedVehicle() {
        when(jdbc.queryForList(contains("FROM partner_listings l"), eq(31L)))
                .thenReturn(List.of(Map.of(
                        "id", 31L, "partner_id", 4L, "type", "transfer", "active", true,
                        "price", new BigDecimal("20.00"),
                        "partner_name", "Tripoli Cabs",
                        "vehicle_type", "sedan",
                        "pickup_location", "Tripoli",
                        "dropoff_location", "Tripoli International Airport",
                        "max_passengers", "4")));
        when(jdbc.queryForObject(contains("SELECT COUNT(*) FROM"), eq(Integer.class), any()))
                .thenReturn(1);

        ResponseStatusException error = assertThrows(ResponseStatusException.class,
                () -> controller.createTransfer(Map.of(
                        "provider_name", "Tripoli Cabs",
                        "vehicle_type", "bus",
                        "pickup_location", "Tripoli",
                        "dropoff_location", "Benghazi",
                        "pickup_time", "2026-11-10T10:30:00",
                        "duration_minutes", 30,
                        "price", 1,
                        "passengers", 40,
                        "partner_listing_id", "31"), authenticatedRequest()));

        assertEquals(HttpStatus.UNPROCESSABLE_ENTITY, error.getStatusCode());
        verify(jdbc, never()).update(any(org.springframework.jdbc.core.PreparedStatementCreator.class),
                any(org.springframework.jdbc.support.KeyHolder.class));
    }

    @Test
    void partnerTransferRouteKeepsTheListingCityAndTheCustomerAddress() {
        assertEquals("Tripoli", ApiController.routePoint("Tripoli", " tripoli "));
        assertEquals("Tripoli", ApiController.routePoint("Tripoli", ""));
        assertEquals("Tripoli — Benghazi", ApiController.routePoint("Tripoli", "Benghazi"));
        assertEquals("Hotel Corinthia", ApiController.routePoint("", "Hotel Corinthia"));
        assertEquals(255, ApiController.routePoint("Tripoli", "x".repeat(400)).length());
    }

    @Test
    void bookingDetailsStoreOnlyHttpCoverImages() throws Exception {
        java.time.OffsetDateTime end = java.time.OffsetDateTime.parse("2026-11-12T09:00:00Z");

        String withImage = ApiController.bookingDetailsJson(
                end, " https://example.com/car.jpg ", 2, true);
        String unsafe = ApiController.bookingDetailsJson(
                end, "javascript:alert(1)", 1, false);
        String missing = ApiController.bookingDetailsJson(end, null, 1, false);

        assertTrue(withImage.contains("\"image_url\":\"https://example.com/car.jpg\""));
        assertTrue(withImage.contains("\"end_date\":\"2026-11-12T09:00Z\""));
        assertTrue(withImage.contains("\"rooms\":2"));
        assertTrue(withImage.contains("\"hotel_rooms_reserved\":2"));
        assertTrue(!unsafe.contains("image_url"));
        assertTrue(!missing.contains("image_url"));
    }

    @Test
    void bookingDetailsKeepThePaidCurrencyAndAmount() {
        java.time.OffsetDateTime end = java.time.OffsetDateTime.parse("2026-11-27T00:00:00Z");
        ApiController.PaidDisplay paid = ApiController.paidDisplay(
                Map.of("booking_currency", "lyd", "booking_display_amount", 1984.0));
        String json = ApiController.bookingDetailsJson(end, null, 0, false, true, paid);

        assertEquals("LYD", paid.currency());
        assertTrue(json.contains("\"booking_currency\":\"LYD\""), json);
        assertTrue(json.contains("\"booking_display_amount\":1984"), json);
        assertEquals(null, ApiController.paidDisplay(Map.of("title", "BMW X5")));
        assertThrows(org.springframework.web.server.ResponseStatusException.class,
                () -> ApiController.paidDisplay(
                        Map.of("booking_currency", "dinar", "booking_display_amount", 10)));
        assertThrows(org.springframework.web.server.ResponseStatusException.class,
                () -> ApiController.paidDisplay(
                        Map.of("booking_currency", "LYD", "booking_display_amount", -5)));
    }

    @Test
    void hotelBookingRejectsWhenRequestedRoomsExceedListingInventory() {
        when(jdbc.queryForList(contains("FROM partner_listings l"), eq(42L)))
                .thenReturn(List.of(Map.of(
                        "id", 42L,
                        "partner_id", 9L,
                        "type", "hotel",
                        "active", true,
                        "price", new BigDecimal("120.00"))));
        when(jdbc.queryForList(contains("SELECT id FROM users WHERE id = ? FOR UPDATE"),
                eq(7L)))
                .thenReturn(List.of(Map.of("id", 7L)));
        when(jdbc.queryForList(contains("FROM bookings"), eq(7L), eq("hotel")))
                .thenReturn(List.of());
        when(jdbc.queryForObject(
                eq("SELECT public.zentrip_adjust_listing_inventory(?, ?, ?, ?)"),
                eq(Boolean.class), eq(42L), eq("hotel_rooms"), eq(2), eq(false)))
                .thenReturn(false);

        ResponseStatusException error = assertThrows(
                ResponseStatusException.class,
                () -> controller.createBooking(Map.of(
                        "type", "hotel",
                        "title", "Al-Masa Hotel",
                        "subtitle", "Tripoli",
                        "date", "2026-11-10T12:00:00Z",
                        "end_date", "2026-11-12T12:00:00Z",
                        "price", 240,
                        "partner_listing_id", 42,
                        "rooms", 2), authenticatedRequest()));

        assertEquals(409, error.getStatusCode().value());
        assertEquals("HOTEL_SOLD_OUT", error.getReason());
        verify(jdbc).queryForObject(
                eq("SELECT public.zentrip_adjust_listing_inventory(?, ?, ?, ?)"),
                eq(Boolean.class), eq(42L), eq("hotel_rooms"), eq(2), eq(false));
    }

    @Test
    void hotelQuotesUseThePartnersTaxAndFeesRateOrTheColumnDefault() {
        java.time.OffsetDateTime checkIn = java.time.OffsetDateTime.parse("2026-11-10T14:00:00Z");
        java.time.OffsetDateTime checkOut = java.time.OffsetDateTime.parse("2026-11-12T12:00:00Z");
        when(jdbc.queryForList(contains("FROM partner_listings l"), eq(42L)))
                .thenReturn(List.of(Map.of(
                        "id", 42L, "partner_id", 9L, "type", "hotel", "active", true,
                        "price", 100, "tax_and_fees_percentage", new BigDecimal("5.00"))));
        when(jdbc.queryForList(contains("FROM partner_listings l"), eq(43L)))
                .thenReturn(List.of(Map.of(
                        "id", 43L, "partner_id", 9L, "type", "hotel", "active", true,
                        "price", 100)));

        // 100 a night x 2 nights, plus the partner's 5%; 12% when it has none.
        assertEquals(new BigDecimal("210.00"),
                controller.quotePartnerListing(42L, "hotel", checkIn, checkOut));
        assertEquals(new BigDecimal("224.00"),
                controller.quotePartnerListing(43L, "hotel", checkIn, checkOut));
    }

    @Test
    void rejectsDuplicateAttractionTicketForSameCustomerAndDay() {
        when(jdbc.queryForList(contains("FOR UPDATE"), eq(7L)))
                .thenReturn(List.of(Map.of("id", 7L)));
        when(jdbc.queryForList(contains("FROM bookings"), eq(7L), eq("attraction")))
                .thenReturn(List.of(Map.of(
                        "title", "Museum of Cairo",
                        "date", Timestamp.valueOf("2026-11-10 00:00:00"),
                        "end_date", "2026-11-11T00:00:00")));

        ResponseEntity<?> response = controller.createBooking(Map.of(
                "type", "attraction",
                "title", "Museum of Cairo",
                "subtitle", "Cairo",
                "date", "2026-11-10T12:00:00Z",
                "end_date", "2026-11-11T12:00:00Z",
                "price", 25), authenticatedRequest());

        assertEquals(409, response.getStatusCode().value());
        assertEquals(Map.of("message", "BOOKING_SCHEDULE_CONFLICT"), response.getBody());
    }

    /** Seats are held before the customer pays, so the booking cannot fail after it. */
    @Test
    void seatsAreNotHeldWhenPassportsCannotBeSealed() {
        controller.setPassportDataEncryption(new PassportDataEncryptionService("", ""));
        ResponseStatusException failure = assertThrows(ResponseStatusException.class,
                () -> controller.reserveFlightSeatSelection(
                        5, Map.of("seats", List.of("1A")), authenticatedRequest()));
        assertEquals(HttpStatus.SERVICE_UNAVAILABLE, failure.getStatusCode());
    }

    @Test
    void seatMapRequiresAnAuthenticatedUser() {
        MockHttpServletRequest request = new MockHttpServletRequest();

        ResponseStatusException error = assertThrows(
                ResponseStatusException.class,
                () -> controller.flightSeats(42L, request));

        assertEquals(401, error.getStatusCode().value());
        verifyNoInteractions(jdbc);
    }

    @Test
    void seatReservationRejectsSeatsOutsideConfiguredAircraftLayout() {
        Map<String, Object> listing = new java.util.LinkedHashMap<>();
        listing.put("id", 42L);
        listing.put("partner_id", 9L);
        listing.put("title", "Tripoli to Istanbul");
        listing.put("city", "Tripoli");
        listing.put("price", new BigDecimal("180.00"));
        listing.put("partner_name", "Libyan Wings");
        listing.put("attributes", Map.of(
                "seat_layout", "2-2",
                "seat_rows", 16,
                "seats_available", 16));
        when(jdbc.queryForList(contains("FROM partner_listings l"), eq(42L)))
                .thenReturn(List.of(listing));

        ResponseStatusException error = assertThrows(
                ResponseStatusException.class,
                () -> controller.reserveFlightSeatSelection(
                        42L,
                        Map.of("seats", List.of("1E")),
                        authenticatedRequest()));

        assertEquals(422, error.getStatusCode().value());
        verify(jdbc, never()).update(contains("INSERT INTO flight_seat_holds"),
                eq(42L), eq(7L), eq("1E"));
    }

    @Test
    void flightConfirmationRetryReturnsTheExistingBooking() {
        Map<String, Object> listing = new java.util.LinkedHashMap<>();
        listing.put("id", 42L);
        listing.put("partner_id", 9L);
        listing.put("title", "Tripoli to Istanbul");
        listing.put("city", "Tripoli");
        listing.put("price", new BigDecimal("180.00"));
        listing.put("partner_name", "Libyan Wings");
        listing.put("attributes", Map.of(
                "seat_layout", "2-2",
                "seat_rows", 16,
                "seats_available", 16));
        when(jdbc.queryForList(contains("FROM partner_listings l"), eq(42L)))
                .thenReturn(List.of(listing));
        when(jdbc.queryForList(
                contains("FROM flight_seat_holds h"),
                any(Object[].class)))
                .thenReturn(List.of(Map.of(
                        "seat_number", "1A",
                        "trip_id", 88L,
                        "booking_ref", "ZT-12345678",
                        "price", new BigDecimal("213.36"),
                        "details", Map.of("extras", List.of("extra_baggage")))));
        when(jdbc.queryForMap(contains("FROM trips WHERE id = ?"), eq(88L)))
                .thenReturn(Map.of(
                        "id", 88L,
                        "booking_ref", "ZT-12345678",
                        "price", new BigDecimal("213.36")));

        ResponseEntity<?> response = controller.confirmFlightBooking(Map.of(
                "flight_id", 42,
                "seat_class", "economy",
                "extras", List.of("extra_baggage"),
                "seats", List.of("1A")), authenticatedRequest());

        assertEquals(200, response.getStatusCode().value());
        Map<?, ?> payload = (Map<?, ?>) response.getBody();
        Map<?, ?> booking = (Map<?, ?>) payload.get("booking");
        assertEquals("ZT-12345678", booking.get("reference"));
        assertEquals(List.of("1A"), booking.get("seats"));
        assertEquals(List.of("extra_baggage"), booking.get("extras"));
        verify(jdbc, never()).update(contains("SET attributes = jsonb_set"),
                any(Object[].class));
    }

        @Test
        void updateProfileChangesNameAndPhone() {
                MockHttpServletRequest request = authenticatedRequest();
                when(jdbc.update("UPDATE users SET name = ?, phone = ?, updated_at = NOW() WHERE id = ?",
                                "Updated User", "987654321", 7L)).thenReturn(1);
                when(jdbc.queryForMap(contains("LEFT JOIN partners"), eq(7L)))
                                .thenReturn(new java.util.LinkedHashMap<>(Map.of(
                                                "id", 7L,
                                                "name", "Updated User",
                                                "email", "user@example.com",
                                                "phone", "987654321",
                                                "role", "customer")));

                ResponseEntity<?> response = controller.updateProfile(
                                "Updated User", "987654321", null, null, request);

                assertEquals(200, response.getStatusCode().value());
                Map<?, ?> responseBody = (Map<?, ?>) response.getBody();
                assertNotNull(responseBody);
                Map<?, ?> user = (Map<?, ?>) responseBody.get("user");
                assertNotNull(user);
                assertEquals("Updated User", user.get("name"));
        }

        @Test
        void updateProfileRefusesAnInvalidOrNotYetSupportedUserName() {
                for (String name : List.of("ab", "ali", "1ali", "ali saif", "ali.s", "ali-s", "علي")) {
                        ResponseStatusException invalid = assertThrows(ResponseStatusException.class,
                                        () -> controller.updateProfile("Ali", "912345678", name, null,
                                                        authenticatedRequest()));
                        assertEquals("USERNAME_INVALID", invalid.getReason());
                }
                ResponseStatusException missing = assertThrows(ResponseStatusException.class,
                                () -> controller.updateProfile("Ali", "912345678", "ali_s", null,
                                                authenticatedRequest()));
                assertEquals("USERNAME_UNAVAILABLE", missing.getReason());
                verify(jdbc, never()).update(any(String.class), any(Object[].class));
        }

        @Test
        void changePasswordRejectsAnIncorrectCurrentPassword() {
                when(jdbc.queryForList("SELECT password FROM users WHERE id = ?", 7L))
                                .thenReturn(List.of(Map.of("password", new BCryptPasswordEncoder().encode("correct-password"))));
                MockHttpServletRequest request = authenticatedRequest();

                ResponseEntity<?> response = controller.changePassword(Map.of(
                                "current_password", "wrong-password",
                                "password", "new-password",
                                "password_confirmation", "new-password"), request);

                assertEquals(422, response.getStatusCode().value());
        Map<?, ?> responseBody = (Map<?, ?>) response.getBody();
        assertNotNull(responseBody);
        assertTrue(responseBody.containsKey("errors"));
        }

        @Test
        void reviewSubmissionPersistsUserRatingAndUsesServerUserName() {
                when(jdbc.queryForObject(contains("FROM bookings"), eq(Integer.class),
                                eq(7L), eq(42L))).thenReturn(1);
                when(jdbc.queryForMap(
                                contains("FROM user_reviews r"),
                                eq(7L),
                                eq("partner-42"),
                                eq("hotel")))
                                .thenReturn(Map.of(
                                                "id", "9",
                                                "item_id", "partner-42",
                                                "item_type", "hotel",
                                                "user_name", "Verified Customer",
                                                "rating", new BigDecimal("4.5"),
                                                "comment", "Great stay"));

                Map<String, Object> response = controller.submitReview(Map.of(
                                "item_id", "partner-42",
                                "item_type", "hotel",
                                "user_name", "Forged Name",
                                "rating", 4.5,
                                "comment", "Great stay"), authenticatedRequest());

                Map<?, ?> review = (Map<?, ?>) response.get("review");
                assertEquals("Verified Customer", review.get("user_name"));
                verify(jdbc).update(
                                contains("INSERT INTO user_reviews"),
                                eq(7L),
                                eq("partner-42"),
                                eq("hotel"),
                                eq(new BigDecimal("4.5")),
                                eq("Great stay"));
        }

        @Test
        void partnerListingCannotBeReviewedWithoutAStay() {
                when(jdbc.queryForObject(contains("FROM bookings"), eq(Integer.class),
                                eq(7L), eq(42L))).thenReturn(0);

                ResponseStatusException error = assertThrows(ResponseStatusException.class,
                                () -> controller.submitReview(Map.of(
                                                "item_id", "partner-42",
                                                "item_type", "hotel",
                                                "rating", 5,
                                                "comment", "Best hotel"), authenticatedRequest()));

                assertEquals(403, error.getStatusCode().value());
                assertEquals("REVIEW_REQUIRES_BOOKING", error.getReason());
                verify(jdbc, never()).update(contains("INSERT INTO user_reviews"),
                                any(), any(), any(), any(), any());
        }

        @Test
        void placesOutsideScoutlyInventoryCannotBeReviewed() {
                ResponseStatusException error = assertThrows(ResponseStatusException.class,
                                () -> controller.submitReview(Map.of(
                                                "item_id", "otm-N123456",
                                                "item_type", "attraction",
                                                "rating", 1,
                                                "comment", "Awful"), authenticatedRequest()));

                assertEquals(403, error.getStatusCode().value());
                assertEquals("REVIEW_REQUIRES_BOOKING", error.getReason());
                verify(jdbc, never()).update(contains("INSERT INTO user_reviews"),
                                any(), any(), any(), any(), any());
        }

        @Test
        void seatHoldsAcrossFlightsAreCappedPerAccount() {
                Map<String, Object> listing = new java.util.LinkedHashMap<>();
                listing.put("id", 42L);
                listing.put("partner_id", 9L);
                listing.put("title", "Tripoli to Istanbul");
                listing.put("city", "Tripoli");
                listing.put("price", new BigDecimal("180.00"));
                listing.put("partner_name", "Libyan Wings");
                listing.put("attributes", Map.of(
                                "seat_layout", "2-2",
                                "seat_rows", 16,
                                "seats_available", 16));
                when(jdbc.queryForList(contains("FROM partner_listings l"), eq(42L)))
                                .thenReturn(List.of(listing));
                when(jdbc.queryForObject(contains("flight_listing_id <> ?"), eq(Integer.class),
                                eq(7L), eq(42L))).thenReturn(ApiController.MAX_HELD_SEATS);

                ResponseStatusException error = assertThrows(ResponseStatusException.class,
                                () -> controller.reserveFlightSeatSelection(
                                                42L, Map.of("seats", List.of("1A")),
                                                authenticatedRequest()));

                assertEquals(409, error.getStatusCode().value());
                verify(jdbc, never()).update(contains("INSERT INTO flight_seat_holds"),
                                eq(42L), eq(7L), eq("1A"));
        }

        @Test
        void hourlyLimiterAllowsOnlyItsLimitPerKey() {
                ApiController.HourlyLimiter limiter = new ApiController.HourlyLimiter(2);
                assertTrue(limiter.tryAcquire("a"));
                assertTrue(limiter.tryAcquire("a"));
                assertFalse(limiter.tryAcquire("a"));
                assertTrue(limiter.tryAcquire("b"));
        }

        private static MockHttpServletRequest authenticatedRequest() {
                MockHttpServletRequest request = new MockHttpServletRequest();
                request.setAttribute("authUserId", 7L);
                return request;
        }
}