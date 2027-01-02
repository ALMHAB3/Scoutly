package com.scoutly.api;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.condition.EnabledIfEnvironmentVariable;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.test.context.DynamicPropertyRegistry;
import org.springframework.test.context.DynamicPropertySource;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.MvcResult;

import java.math.BigDecimal;
import java.sql.Timestamp;
import java.time.Instant;
import java.util.List;
import java.util.Map;
import java.util.UUID;

import static org.junit.jupiter.api.Assertions.*;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.*;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.*;

/** Real HTTP-controller/JDBC checks against a disposable, loopback-only PostgreSQL database. */
@SpringBootTest(properties = {
        "app.bootstrap.enabled=false", "scoutly.taxi.enabled=true", "spring.sql.init.mode=never",
        "google.places.api-key=", "serpapi.key=", "gemini.api-key=",
        // Nothing listens here, so road times are estimated.
        "routing.osrm-base-url=http://127.0.0.1:1",
        "landmarks.duplicate-verifier.api-key=",
        "spring.datasource.hikari.data-source-properties.prepareThreshold=0",
        // Messages go to a mock, which hands their codes to the tests.
        "app.mail.enabled=true", "spring.mail.host=smtp.example.invalid",
        "app.mail.from=noreply@example.invalid",
        "app.password-reset.hmac-secret=a-test-only-secret-with-at-least-32-characters"
})
@AutoConfigureMockMvc
@EnabledIfEnvironmentVariable(named = "SCOUTLY_POSTGRES_TEST_URL", matches = "jdbc:postgresql://127\\.0\\.0\\.1:.*")
class PostgresMigrationIntegrationTest {
    @Autowired MockMvc http;
    @Autowired JdbcTemplate jdbc;
    @Autowired ObjectMapper json;
    @Autowired LandmarkCatalogService landmarkCatalog;
    @Autowired org.springframework.transaction.PlatformTransactionManager transactions;
    @Autowired ApiController apiController;
    @Autowired AppSettingsService appSettings;
    @Autowired CustomerInbox customerInbox;
    @Autowired PhoneMessages phoneMessages;
    @Autowired PhoneNewsJob phoneNews;
    @org.springframework.boot.test.mock.mockito.MockBean
    org.springframework.mail.javamail.JavaMailSender mailSender;
    @org.springframework.beans.factory.annotation.Value("${app.upload-dir:uploads}")
    String uploadDirectory;
    private static final String REPLACED_KEY = PassportDataEncryptionServiceTest.newKey(3072);
    long userId;
    String token;

    @DynamicPropertySource
    static void localDatabase(DynamicPropertyRegistry properties) {
        String url = System.getenv("SCOUTLY_POSTGRES_TEST_URL");
        if (url == null || !url.startsWith("jdbc:postgresql://127.0.0.1:")) {
            throw new IllegalStateException("These tests may only use a disposable loopback database");
        }
        properties.add("spring.datasource.url", () -> url);
        properties.add("spring.datasource.username", () -> System.getenv("SCOUTLY_POSTGRES_TEST_USER"));
        properties.add("spring.datasource.password", () -> "");
        String passportKey = PassportDataEncryptionServiceTest.newKey(3072);
        properties.add("scoutly.passport.private-key", () -> passportKey);
        properties.add("scoutly.passport.previous-keys", () -> REPLACED_KEY);
        // The tests call the job themselves.
        properties.add("scoutly.phone-news.initial-delay-ms", () -> "86400000");
    }

    @BeforeEach
    void customer() {
        token = UUID.randomUUID().toString();
        userId = jdbc.queryForObject("""
                INSERT INTO users (name, email, password)
                VALUES ('Migration Test', ?, 'unused-test-hash') RETURNING id
                """, Long.class, token + "@example.invalid");
        jdbc.update("INSERT INTO api_tokens (user_id, token_hash, expires_at) VALUES (?, ?, ?)",
                userId, TokenAuthFilter.sha256(token), Timestamp.from(Instant.now().plusSeconds(3600)));
    }

    @Test
    @Transactional
    void hotelDestinationCatalogIsAvailableToTheRuntimeRole() {
        jdbc.execute("SET LOCAL ROLE zentrip_api_runtime");
        String code = "TEST" + UUID.randomUUID().toString().replace("-", "")
                .substring(0, 12);
        jdbc.update("""
                INSERT INTO public.hotel_destinations (
                    destination_type, destination_code, parent_code,
                    name_en, name_ar, country_code, country_name_en,
                    country_name_ar, latitude, longitude, search_text
                ) VALUES ('city', ?, '', 'Paris', 'باريس', 'FR',
                    'France', 'فرنسا', 48.8566, 2.3522, 'paris باريس france فرنسا')
                """, code);

        Map<String, Object> row = jdbc.queryForMap("""
                SELECT name_en, name_ar, destination_code
                FROM public.hotel_destinations
                WHERE destination_code = ?
                """, code);
        assertEquals("Paris", row.get("name_en"));
        assertEquals("باريس", row.get("name_ar"));
        assertEquals(code, row.get("destination_code"));
    }

    /** An offer stored with one price for everything, not split into flight and hotel. */
    private String onePriceOffer() {
        String offerId = "week-" + UUID.randomUUID();
        jdbc.update("""
                INSERT INTO offers
                    (id, title, title_ar, location, city_ar, country, country_ar,
                     destination_code, description, description_ar, image_url,
                     price_per_person, flight_price_per_person, hotel_price_per_night,
                     duration_nights, highlights, category, is_active)
                VALUES (?, 'Tripoli week', 'أسبوع طرابلس', 'Tripoli', 'طرابلس',
                        'Libya', 'ليبيا', 'TIP', 'Week plan', 'برنامج أسبوعي',
                        'https://example.invalid/tripoli.jpg', 1800, 0, 0, 7,
                        '[]'::jsonb, 'city', TRUE)
                """, offerId);
        return offerId;
    }

    @Test
    void anOfferWithOnePriceIsRequestedLikeEveryOther() throws Exception {
        String offer = onePriceOffer();
        for (JsonNode each : call(get("/api/offers"), token, null, 200).path("offers")) {
            if (offer.equals(each.path("id").asText())) {
                assertEquals(1800, each.path("total_price_per_person").asInt());
            }
        }
        long id = call(post("/api/trip-requests"), token, Map.of("offer_id", offer,
                "travelers", 2, "phone", "0911234567",
                "start_date", java.time.LocalDate.now().plusDays(9).toString()), 201)
                .path("id").asLong();
        assertEquals(1800, jdbc.queryForObject(
                "SELECT price_per_person FROM trip_requests WHERE id = ?", Integer.class, id));
        call(post("/api/admin/trip-requests/" + id + "/approve"), tokenFor("admin"), null, 200);
        assertTrue(call(get("/api/notifications"), token, null, 200).toString()
                .contains("أسبوع طرابلس». ادفع الآن من «طلبات رحلاتي»"));
        jdbc.update("UPDATE offers SET is_active = FALSE WHERE id = ?", offer);
    }

    /** A request for two people, 3600 dollars, that the administrator approved. */
    private long approvedRequest(String offer) throws Exception {
        long id = call(post("/api/trip-requests"), token, Map.of("offer_id", offer,
                "travelers", 2, "phone", "0911234567",
                "start_date", java.time.LocalDate.now().plusDays(9).toString()), 201)
                .path("id").asLong();
        call(post("/api/admin/trip-requests/" + id + "/approve"), tokenFor("admin"), null, 200);
        return id;
    }

    private JsonNode myRequest(long id) throws Exception {
        for (JsonNode each : call(get("/api/trip-requests"), token, null, 200).path("requests")) {
            if (each.path("id").asLong() == id) return each;
        }
        throw new AssertionError("Request not listed");
    }

    private long simulatedPayment(int amount, boolean paid) throws Exception {
        return postJson("/api/payments/verify/mock_" + UUID.randomUUID(),
                Map.of("paid", paid, "amount", amount, "currency", "USD"), 201)
                .path("attempt_id").asLong();
    }

    @Test
    void onlyAnApprovedRequestIsPaidOnceAndInFull() throws Exception {
        apiController.setPaymentMode("simulator");
        String offer = onePriceOffer();
        try {
            long waiting = call(post("/api/trip-requests"), token, Map.of("offer_id", offer,
                    "travelers", 2, "phone", "0911234567",
                    "start_date", java.time.LocalDate.now().plusDays(9).toString()), 201)
                    .path("id").asLong();
            String pay = "/api/trip-requests/" + waiting + "/pay";
            assertFalse(myRequest(waiting).path("payable").asBoolean());
            assertEquals("TRIP_REQUEST_NOT_PAYABLE",
                    call(post(pay), token, Map.of(), 409).path("message").asText());
            postJson("/api/payments/checkout",
                    Map.of("amount", 3600, "trip_request_id", waiting), 409);
            call(post("/api/admin/trip-requests/" + waiting + "/approve"),
                    tokenFor("admin"), null, 200);

            assertTrue(myRequest(waiting).path("payable").asBoolean());
            assertFalse(call(post(pay), token, Map.of(), 200).path("paid").asBoolean());
            call(post(pay), tokenFor("customer"), Map.of(), 404);
            postJson("/api/payments/checkout",
                    Map.of("amount", 36, "trip_request_id", waiting), 402);
            postJson("/api/payments/checkout",
                    Map.of("amount", 3600, "trip_request_id", waiting), 200);
            call(post(pay), token,
                    Map.of("payment_attempt_id", simulatedPayment(3600, false)), 402);
            call(post(pay), token,
                    Map.of("payment_attempt_id", simulatedPayment(1800, true)), 402);

            long payment = simulatedPayment(3600, true);
            assertTrue(call(post(pay), token, Map.of("payment_attempt_id", payment), 200)
                    .path("paid").asBoolean());
            JsonNode paid = myRequest(waiting);
            assertFalse(paid.path("payable").asBoolean());
            assertFalse(paid.path("paid_at").asText("").isEmpty());
            assertEquals(3600, paid.path("paid_amount").asInt());
            assertEquals("USD", paid.path("paid_currency").asText());
            JsonNode seen = null;
            for (JsonNode each : call(get("/api/admin/trip-requests"), tokenFor("admin"),
                    null, 200).path("requests")) {
                if (each.path("id").asLong() == waiting) seen = each;
            }
            assertEquals(3600, seen.path("paid_amount").asInt());
            assertTrue(call(get("/api/notifications"), token, null, 200).toString()
                    .contains("تم استلام دفعتك"));

            // Asking again is answered, but nothing more is charged.
            assertTrue(call(post(pay), token, Map.of(), 200).path("paid").asBoolean());
            postJson("/api/payments/checkout",
                    Map.of("amount", 3600, "trip_request_id", waiting), 409);

            // The payment is spent: neither another request nor a booking can use it.
            long other = approvedRequest(offer);
            call(post("/api/trip-requests/" + other + "/pay"), token,
                    Map.of("payment_attempt_id", payment), 409);
            postJson("/api/bookings", Map.of("type", "attraction", "title", "Spent payment",
                    "subtitle", "Tripoli", "date", "2035-11-16T10:00:00Z", "price", 25,
                    "ref_code", "ZT-SPENT", "payment_attempt_id", payment), 409);

            // Too late to start paying for a trip whose day has passed.
            jdbc.update("UPDATE trip_requests SET start_date = CURRENT_DATE - 3 WHERE id = ?", other);
            assertFalse(myRequest(other).path("payable").asBoolean());
            postJson("/api/payments/checkout",
                    Map.of("amount", 3600, "trip_request_id", other), 409);
        } finally {
            apiController.setPaymentMode("auto");
            jdbc.update("UPDATE offers SET is_active = FALSE WHERE id = ?", offer);
        }
    }

    @Test
    void withoutThePaymentMigrationTheAdministratorStillArrangesThePayment() throws Exception {
        String offer = onePriceOffer();
        jdbc.execute("ALTER TABLE trip_requests RENAME COLUMN paid_at TO paid_at_missing");
        try {
            long id = approvedRequest(offer);
            assertFalse(myRequest(id).path("payable").asBoolean());
            assertTrue(call(get("/api/notifications"), token, null, 200).toString()
                    .contains("ستتواصل معك الإدارة لإتمام الدفع"));
            call(post("/api/trip-requests/" + id + "/pay"), token, Map.of(), 409);
        } finally {
            jdbc.execute("ALTER TABLE trip_requests RENAME COLUMN paid_at_missing TO paid_at");
            jdbc.update("UPDATE offers SET is_active = FALSE WHERE id = ?", offer);
        }
    }

    @Test
    void aMyPayPaymentIsFoundAgainWhenTheAppWasClosed() throws Throwable {
        String offer = onePriceOffer();
        try (FakeMyPay fake = new FakeMyPay()) {
            apiController.setPaymentMode("auto");
            apiController.setMyPayClient(fake.client());
            apiController.setPublicApiUrl("https://api.scoutly.test/api");
            long id = approvedRequest(offer);
            String pay = "/api/trip-requests/" + id + "/pay";
            postJson("/api/payments/checkout", Map.of("amount", 3600, "currency", "USD",
                    "payment_method", "sadad", "trip_request_id", id), 200);
            assertFalse(call(post(pay), token, Map.of(), 200).path("paid").asBoolean());

            // Paid on MyPay's page, but the app never came back to say so.
            fake.status = "success";
            assertTrue(call(post(pay), token, Map.of(), 200).path("paid").asBoolean());
            JsonNode paid = myRequest(id);
            assertEquals("LYD", paid.path("paid_currency").asText().trim());
            assertEquals(new java.math.BigDecimal(fake.lastAmount).intValue(),
                    paid.path("paid_amount").asInt());
        } finally {
            apiController.setMyPayClient(new MyPayClient("", "", ""));
            apiController.setPublicApiUrl("");
            jdbc.update("UPDATE offers SET is_active = FALSE WHERE id = ?", offer);
        }
    }

    @Test
    void theAdminChoosesWhetherAnOfferIsOnTheBoard() throws Exception {
        String admin = tokenFor("admin");
        Map<String, Object> trip = readyTrip(null);
        trip.put("announced", true);
        String offer = call(post("/api/admin/offers"), admin, trip, 200)
                .path("offer").path("id").asText();
        JsonNode board = call(get("/api/announcements"), token, null, 200).path("announcements");
        assertEquals(1, board.size());
        assertEquals(offer, board.get(0).path("offer_id").asText());
        assertEquals("offer", board.get(0).path("target").asText());
        assertEquals("عطلة غدامس", board.get(0).path("title_ar").asText());
        long announcement = board.get(0).path("id").asLong();

        // Saving again neither adds a second one nor changes the administrator's words.
        jdbc.update("UPDATE announcements SET title_ar = 'عرض الشتاء' WHERE id = ?", announcement);
        call(put("/api/admin/offers/" + offer), admin, trip, 200);
        assertEquals("عرض الشتاء", call(get("/api/announcements"), token, null, 200)
                .path("announcements").get(0).path("title_ar").asText());
        assertEquals(true, adminOffer(admin, offer).path("announced").asBoolean());

        // An app that does not know the switch leaves the board alone.
        trip.remove("announced");
        call(put("/api/admin/offers/" + offer), admin, trip, 200);
        assertEquals(true, adminOffer(admin, offer).path("announced").asBoolean());

        trip.put("announced", false);
        call(put("/api/admin/offers/" + offer), admin, trip, 200);
        assertEquals(0, call(get("/api/announcements"), token, null, 200)
                .path("announcements").size());
        assertEquals(false, adminOffer(admin, offer).path("announced").asBoolean());

        // Shown again, also when its last day has passed: the same announcement.
        jdbc.update("UPDATE announcements SET ends_on = CURRENT_DATE - 3 WHERE id = ?", announcement);
        trip.put("announced", true);
        call(put("/api/admin/offers/" + offer), admin, trip, 200);
        assertEquals(announcement, call(get("/api/announcements"), token, null, 200)
                .path("announcements").get(0).path("id").asLong());
        call(delete("/api/admin/offers/" + offer), admin, null, 200);
        jdbc.update("DELETE FROM announcements");
    }

    private JsonNode adminOffer(String admin, String id) throws Exception {
        for (JsonNode each : call(get("/api/admin/offers"), admin, null, 200).path("offers")) {
            if (id.equals(each.path("id").asText())) return each;
        }
        throw new AssertionError("Offer not listed");
    }

    @Test
    void requestsOfTheFormerProgramFormMoveToTheTripRequestsOnce() throws Exception {
        String offer = onePriceOffer();
        String insert = """
                INSERT INTO offer_booking_requests (reference, user_id, offer_id, offer_title,
                    estimated_price_usd, preferred_travel_date, travelers, customer_note,
                    status, confirmed_price_usd, admin_note)
                VALUES (?, ?, ?, 'Tripoli week', 1800, ?, 3, 'نافذة', ?, ?, ?)
                """;
        java.time.LocalDate day = java.time.LocalDate.now().plusDays(20);
        jdbc.update(insert, "OR-AAAAAAA1", userId, offer, day, "pending", null, "");
        jdbc.update(insert, "OR-AAAAAAA2", userId, offer, day, "availability_confirmed", 1950, "نعم");
        jdbc.update(insert, "OR-AAAAAAA3", userId, offer, day, "unavailable", null, "ممتلئ");
        jdbc.update("DELETE FROM schema_migrations WHERE version = '20261230_offer_requests_to_admin'");
        String migration = java.nio.file.Files.readString(java.nio.file.Path.of(
                "src/main/resources/migrations/20261230_offer_requests_to_admin.sql"));
        jdbc.execute(migration);
        jdbc.execute(migration);
        assertEquals(java.util.List.of("approved 1950 نعم", "pending 1800 ", "rejected 1800 ممتلئ"),
                jdbc.queryForList("""
                        SELECT status || ' ' || price_per_person::int || ' ' || COALESCE(review_note, '')
                        FROM trip_requests WHERE offer_id = ? AND travelers = 3
                          AND duration_nights = 7 AND note = 'نافذة' ORDER BY status
                        """, String.class, offer));
        jdbc.update("DELETE FROM offer_booking_requests WHERE offer_id = ?", offer);
        jdbc.update("DELETE FROM trip_requests WHERE offer_id = ?", offer);
        jdbc.update("UPDATE offers SET is_active = FALSE WHERE id = ?", offer);
    }

    @Test
    void landmarkCachePersistsTheWholeViewportForThirtyDays() {
        Map<String, Object> request = Map.of(
                "area_kind", "viewport",
                "query", "باريس",
                "lang", "ar",
                "south", 48.7,
                "west", 2.2,
                "north", 48.9,
                "east", 2.5);
        String cacheKey = landmarkCatalog.cacheKey(request);
        Map<String, Object> response = Map.of(
                "attractions", java.util.List.of(Map.of(
                        "id", "P_TEST",
                        "name", "Test landmark",
                        "latitude", 48.85,
                        "longitude", 2.35)),
                "warnings", java.util.List.of());

        landmarkCatalog.cacheArea(cacheKey, request, response);

        Map<String, Object> cached = landmarkCatalog.cachedArea(cacheKey, false);
        assertNotNull(cached);
        assertEquals("Test landmark",
                ((Map<?, ?>) ((java.util.List<?>) cached.get("attractions")).getFirst())
                        .get("name"));
        assertTrue(jdbc.queryForObject("""
                SELECT expires_at > NOW() + INTERVAL '29 days'
                FROM landmark_search_areas WHERE cache_key = ?
                """, Boolean.class, cacheKey));
    }

    @Test
    void aSearchIsSavedInTheBackgroundWithTheRestrictedRole() {
        String xid = "P" + UUID.randomUUID().toString().replace("-", "");
        Map<String, Object> fort = landmark(xid, "", 24.1234, 10.4321, "Background Fort");
        fort.put("tags", java.util.List.of("historic", "fortifications"));
        LandmarkProvider provider = org.mockito.Mockito.mock(LandmarkProvider.class);
        when(provider.searchAttractionsWithStatus(any(), any(), any(), any(), any(), any(),
                any(), any(), any(), any(), any())).thenReturn(
                new OpenTripMapAttractionService.SearchOutcome(
                        java.util.List.of(fort),
                        true, 1, Map.of(), java.util.List.of(), java.util.List.of(), 1));
        java.util.List<Runnable> background = new java.util.ArrayList<>();
        java.util.List<String> roles = new java.util.ArrayList<>();
        FeaturedLandmarkService.DatabaseAccess role =
                FeaturedLandmarkService.runtimeRole(jdbc, transactions);
        LandmarkAreaService areas = new LandmarkAreaService(provider, landmarkCatalog, null,
                new FeaturedLandmarkService.DatabaseAccess() {
                    @Override
                    public <T> T run(java.util.function.Supplier<T> work) {
                        return role.run(() -> {
                            roles.add(jdbc.queryForObject("SELECT current_user", String.class));
                            return work.get();
                        });
                    }
                }, (task, after) -> background.add(task), false);
        LandmarkAreaService.Area area = LandmarkAreaService.Area.around(
                "Nowhere " + xid, "LY", "ar", "", 24.1234 + Math.random() / 1000, 10.4321);

        assertEquals(1, ((java.util.List<?>) areas.find(area).get("attractions")).size());
        assertEquals(0, jdbc.queryForObject(
                "SELECT COUNT(*) FROM landmark_places WHERE provider_place_id = ?",
                Integer.class, xid));

        java.util.List.copyOf(background).forEach(Runnable::run);
        assertEquals(java.util.List.of("zentrip_api_runtime"), roles);
        assertEquals(1, jdbc.queryForObject(
                "SELECT COUNT(*) FROM landmark_places WHERE provider_place_id = ?",
                Integer.class, xid));
        Map<?, ?> saved = (Map<?, ?>) ((java.util.List<?>) areas.find(area).get("attractions")).getFirst();
        assertEquals("Background Fort", saved.get("name"));
        assertNotNull(saved.get("canonical_place_id"));
        // The saved area also answers for its categories.
        Map.of("historical", java.util.List.of(saved), "museum", java.util.List.of())
                .forEach((category, landmarks) -> assertEquals(landmarks,
                        areas.find(LandmarkAreaService.Area.around(area.city(), "LY", "ar",
                                category, area.latitude(), area.longitude()))
                                .get("attractions")));
        org.mockito.Mockito.verify(provider).searchAttractionsWithStatus(any(), any(), any(),
                any(), any(), any(), any(), any(), any(), any(), any());
    }

    @Test
    void anAreaCanBeKeptForLessAndOnlyFreshAreasCountAsStored() {
        String kept = "kept-" + UUID.randomUUID();
        String old = "old-" + UUID.randomUUID();
        Map<String, Object> request = Map.of("area_kind", "destination", "lang", "en");
        Map<String, Object> response = Map.of("attractions", java.util.List.of());
        landmarkCatalog.cacheArea(kept, request, response, java.time.Duration.ofDays(1));
        landmarkCatalog.cacheArea(old, request, response, java.time.Duration.ofDays(1));
        jdbc.update("UPDATE landmark_search_areas SET expires_at = NOW() - INTERVAL '1 minute' "
                + "WHERE cache_key = ?", old);

        assertTrue(jdbc.queryForObject("""
                SELECT expires_at BETWEEN NOW() + INTERVAL '23 hours' AND NOW() + INTERVAL '25 hours'
                FROM landmark_search_areas WHERE cache_key = ?
                """, Boolean.class, kept));
        assertEquals(java.util.Set.of(kept), landmarkCatalog.freshAreas(
                java.util.List.of(kept, old, "unknown-" + UUID.randomUUID())));
        assertEquals(java.util.Set.of(), landmarkCatalog.freshAreas(java.util.List.of()));
    }

    @Test
    @Transactional
    void landmarkCatalogTablesAreAccessibleToTheNoBypassRuntimeRole() {
        jdbc.execute("SET LOCAL ROLE zentrip_api_runtime");
        String cacheKey = landmarkCatalog.cacheKey(Map.of(
                "area_kind", "viewport",
                "query", "runtime-role-" + UUID.randomUUID(),
                "lang", "en"));
        Map<String, Object> request = Map.of(
                "area_kind", "viewport",
                "query", "runtime-role-test",
                "lang", "en");

        landmarkCatalog.cacheArea(cacheKey, request, Map.of("attractions", java.util.List.of()));

        assertNotNull(landmarkCatalog.cachedArea(cacheKey, false));
    }

    @Test
    void landmarkIdentityLinksExactWikidataAliasesAndQueuesNearbyUnverifiedPairs() {
        String firstXid = "P" + UUID.randomUUID().toString().replace("-", "");
        String aliasXid = "P" + UUID.randomUUID().toString().replace("-", "");
        String nearXid = "P" + UUID.randomUUID().toString().replace("-", "");
        Map<String, Object> canonical = landmark(
                firstXid, "Q123456789", 32.64, 14.29, "Ancient Site");
        Map<String, Object> exactAlias = landmark(
                aliasXid, "Q123456789", 32.64, 14.29, "Leptis Magna");
        Map<String, Object> nearbyUncertain = landmark(
                nearXid, "", 32.6408, 14.29, "Nearby Museum");

        Map<String, Object> storedCanonical = landmarkCatalog
                .persistAndCanonicalize(java.util.List.of(canonical)).getFirst();
        Map<String, Object> storedAlias = landmarkCatalog
                .persistAndCanonicalize(java.util.List.of(exactAlias)).getFirst();
        Map<String, Object> storedNearby = landmarkCatalog
                .persistAndCanonicalize(java.util.List.of(nearbyUncertain)).getFirst();

        assertEquals(storedCanonical.get("canonical_place_id"),
                storedAlias.get("canonical_place_id"));
        assertEquals(firstXid, storedAlias.get("id"));
        assertNotEquals(storedCanonical.get("canonical_place_id"),
                storedNearby.get("canonical_place_id"));
        assertEquals(2, jdbc.queryForObject("""
                SELECT COUNT(*) FROM landmark_place_aliases
                WHERE canonical_place_id = ?::uuid
                """, Integer.class, storedCanonical.get("canonical_place_id")));
        assertEquals(1, landmarkCatalog.searchCachedPlaces("Leptis", "en", 5).size());
        assertEquals("Leptis Magna",
                landmarkCatalog.searchAliases("Leptis", "en", 5).getFirst().get("label"));
        // The best name match is kept when the limit cuts the list.
        landmarkCatalog.persistAndCanonicalize(java.util.List.of(
                landmark(aliasXid + "9", "", 32.70, 14.10, "Museum of Leptis"),
                landmark(aliasXid + "8", "", 32.75, 14.00, "Hall of Leptis")));
        assertEquals("Leptis Magna",
                landmarkCatalog.searchAliases("Leptis", "en", 1).getFirst().get("label"));
        assertEquals(firstXid,
                landmarkCatalog.searchCachedPlaces("Leptis", "en", 1).getFirst().get("id"));
        assertEquals(1, jdbc.queryForObject("""
                SELECT COUNT(*) FROM landmark_merge_candidates
                WHERE status = 'pending'
                  AND distance_meters BETWEEN 50 AND 300
                """, Integer.class));
    }

    private static Map<String, Object> landmark(
            String xid, String wikidataId, double latitude, double longitude, String name) {
        Map<String, Object> place = new java.util.LinkedHashMap<>();
        place.put("id", xid);
        place.put("xid", xid);
        place.put("source_provider", "opentripmap");
        place.put("wikidata_id", wikidataId);
        place.put("name", name);
        place.put("name_en", name);
        place.put("response_language", "en");
        place.put("city", "Khoms");
        place.put("country", "Libya");
        place.put("category", "historical");
        place.put("rating", 2);
        place.put("latitude", latitude);
        place.put("longitude", longitude);
        place.put("image_url", "");
        place.put("description", "");
        return place;
    }

    long listing(String type, String attributes) {
        long partnerId = jdbc.queryForObject("""
                INSERT INTO partners (slug, name, service_type)
                VALUES (?, 'Migration partner', ?) RETURNING id
                """, Long.class, UUID.randomUUID().toString(), type);
        return jdbc.queryForObject("""
                INSERT INTO partner_listings
                    (partner_id, type, title, city, country, price, attributes, available_rooms)
                VALUES (?, ?, 'Migration listing', 'Tripoli', 'Libya', 100, ?::jsonb, 10)
                RETURNING id
                """, Long.class, partnerId, type, attributes);
    }

    @Test
    void aHotelIsFoundUnderEverySpellingOfItsCity() throws Exception {
        long hotel = listing("hotel", "{}");
        jdbc.update("UPDATE partner_listings SET city = 'Sabha' WHERE id = ?", hotel);

        for (String city : java.util.List.of("Sabha", "Sebha", "سبها", "sab")) {
            http.perform(get("/api/hotels/search").param("city", city))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.hotels[?(@.id == 'partner-" + hotel + "')]").exists());
        }
        http.perform(get("/api/hotels/search").param("city", "Tripoli"))
                .andExpect(jsonPath("$.hotels[?(@.id == 'partner-" + hotel + "')]")
                        .doesNotExist());
    }

    JsonNode postJson(String path, Map<String, Object> body, int status) throws Exception {
        MvcResult result = http.perform(post(path).header("Authorization", "Bearer " + token)
                        .contentType("application/json").content(json.writeValueAsString(body)))
                .andExpect(status().is(status)).andReturn();
        return json.readTree(result.getResponse().getContentAsString());
    }

    Map<String, Object> booking(String type, long listing) {
        return Map.of("type", type, "title", "Migration booking", "subtitle", "Test",
                "date", "2035-11-10T10:00:00+02:00", "end_date", "2035-11-12T10:00:00+02:00",
                "partner_listing_id", listing, "price", 1, "rooms", 2);
    }

    @Test
    void adminAttractionPopularityAggregatesCountsAndHandlesUnspecifiedCountries()
            throws Exception {
        jdbc.update("UPDATE users SET role = 'admin' WHERE id = ?", userId);
        String suffix = UUID.randomUUID().toString();
        String country = "Popularity-" + suffix;
        String firstId = "popularity-first-" + suffix;
        String secondId = "popularity-second-" + suffix;
        String unspecifiedId = "popularity-unspecified-" + suffix;
        jdbc.update("""
                INSERT INTO tourist_monuments (id, title, location, description, tags)
                VALUES (?, ?, ?, 'Test attraction', '[]'::jsonb)
                """, firstId, "Popularity place one " + suffix, "Tripoli, " + country);
        jdbc.update("""
                INSERT INTO tourist_monuments (id, title, location, description, tags)
                VALUES (?, ?, ?, 'Test attraction', '[]'::jsonb)
                """, secondId, "Popularity place two " + suffix,
                "Benghazi, " + country.toLowerCase());
        jdbc.update("""
                INSERT INTO tourist_monuments (id, title, location, description, tags)
                VALUES (?, ?, 'Ghadames', 'Test attraction', '[]'::jsonb)
                """, unspecifiedId, "Popularity place unspecified " + suffix);
        jdbc.update("""
                INSERT INTO attraction_visit_counts (attraction_id, visit_count)
                VALUES (?, 4), (?, 6)
                """, firstId, secondId);

        MvcResult result = http.perform(get("/api/admin/attractions/popularity")
                        .header("Authorization", "Bearer " + token))
                .andExpect(status().isOk())
                .andReturn();
        JsonNode response = json.readTree(result.getResponse().getContentAsString());

        JsonNode countryTotal = null;
        for (JsonNode row : response.path("countries")) {
            if (row.path("country").asText().equalsIgnoreCase(country)) {
                countryTotal = row;
                break;
            }
        }
        assertNotNull(countryTotal);
        assertEquals(10, countryTotal.path("visit_count").asInt());

        JsonNode unspecifiedPlace = null;
        for (JsonNode row : response.path("places")) {
            if (row.path("title").asText().equals("Popularity place unspecified " + suffix)) {
                unspecifiedPlace = row;
                break;
            }
        }
        assertNotNull(unspecifiedPlace);
        assertEquals("", unspecifiedPlace.path("country").asText());
        assertEquals(0, unspecifiedPlace.path("visit_count").asInt());
        assertFalse(response.toString().contains("visitor_hash"));
        assertFalse(response.toString().contains("visitor_id"));
    }

    @Test
    void announcementsAreManagedByAdminsAndOnlyCurrentOnesAreShown() throws Exception {
        java.time.LocalDate today = java.time.LocalDate.now(java.time.ZoneId.of("Africa/Tripoli"));
        String content = json.writeValueAsString(Map.of("title_ar", "إعلان"));
        http.perform(post("/api/admin/announcements").header("Authorization", "Bearer " + token)
                .contentType("application/json").content(content)).andExpect(status().isForbidden());

        jdbc.update("UPDATE users SET role = 'admin' WHERE id = ?", userId);
        String offerId = jdbc.queryForObject("""
                SELECT id FROM offers WHERE is_active = TRUE ORDER BY id LIMIT 1
                """, String.class);
        long live = announce(Map.of("title_ar", "ساري", "target", "offer",
                "offer_id", offerId,
                "starts_on", today.toString(), "ends_on", today.toString()));
        announce(Map.of("title", "Ended", "ends_on", today.minusDays(1).toString()));
        announce(Map.of("title", "Later", "starts_on", today.plusDays(1).toString()));
        announce(Map.of("title", "Hidden", "is_active", false));

        http.perform(get("/api/announcements")).andExpect(status().isOk())
                .andExpect(jsonPath("$.announcements.length()").value(1))
                .andExpect(jsonPath("$.announcements[0].title_ar").value("ساري"))
                .andExpect(jsonPath("$.announcements[0].offer_id").value(offerId))
                .andExpect(jsonPath("$.announcements[0].ends_on").value(today.toString()));
        http.perform(get("/api/admin/announcements").header("Authorization", "Bearer " + token))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.announcements[*].status", org.hamcrest.Matchers.contains(
                        "hidden", "scheduled", "ended", "live")));

        http.perform(put("/api/admin/announcements/" + live)
                .header("Authorization", "Bearer " + token).contentType("application/json")
                .content(json.writeValueAsString(Map.of("title", "Site", "target", "url",
                        "link_url", "https://example.com/a"))))
                .andExpect(status().isOk());
        http.perform(get("/api/announcements"))
                .andExpect(jsonPath("$.announcements[0].link_url").value("https://example.com/a"));
        for (int expected : new int[]{204, 404}) {
            http.perform(delete("/api/admin/announcements/" + live)
                    .header("Authorization", "Bearer " + token)).andExpect(status().is(expected));
        }
        http.perform(get("/api/announcements"))
                .andExpect(jsonPath("$.announcements.length()").value(0));
        jdbc.update("DELETE FROM announcements");
    }

    @Test
    void anUploadedAnnouncementPictureIsStoredAndPublic() throws Exception {
        byte[] png = {(byte) 0x89, 'P', 'N', 'G', '\r', '\n', 0x1a, '\n', 1, 2, 3, 4};
        var upload = new org.springframework.mock.web.MockMultipartFile(
                "image", "a.png", "image/png", png);
        http.perform(multipart("/api/admin/announcement-images").file(upload)
                .header("Authorization", "Bearer " + token)).andExpect(status().isForbidden());
        jdbc.update("UPDATE users SET role = 'admin' WHERE id = ?", userId);
        String[] urls = new String[2];
        for (int i = 0; i < 2; i++) {
            urls[i] = json.readTree(http.perform(multipart("/api/admin/announcement-images")
                    .file(upload).header("Authorization", "Bearer " + token))
                    .andExpect(status().isCreated()).andReturn().getResponse()
                    .getContentAsString()).path("image_url").asText();
        }
        http.perform(multipart("/api/admin/announcement-images")
                .file(new org.springframework.mock.web.MockMultipartFile(
                        "image", "a.png", "image/png", "<svg onload=x>".getBytes()))
                .header("Authorization", "Bearer " + token))
                .andExpect(status().isUnprocessableEntity());
        announce(Map.of("title", "With picture", "image_url", urls[0]));
        http.perform(get(urls[0])).andExpect(status().isOk())
                .andExpect(content().contentType("image/png")).andExpect(content().bytes(png))
                .andExpect(header().string("Cache-Control",
                        org.hamcrest.Matchers.containsString("immutable")));

        // The next upload clears old pictures no announcement uses.
        jdbc.update("UPDATE announcement_images SET created_at = NOW() - INTERVAL '2 days'");
        http.perform(multipart("/api/admin/announcement-images").file(upload)
                .header("Authorization", "Bearer " + token)).andExpect(status().isCreated());
        http.perform(get(urls[0])).andExpect(status().isOk());
        http.perform(get(urls[1])).andExpect(status().isNotFound());
        jdbc.update("DELETE FROM announcements");
        jdbc.update("DELETE FROM announcement_images");
    }

    @Test
    void accountAndPartnerPhotosAreKeptInTheDatabase(
            @org.junit.jupiter.api.io.TempDir java.nio.file.Path disk,
            @Autowired org.springframework.beans.factory.ObjectProvider<
                    org.springframework.transaction.PlatformTransactionManager> managers)
            throws Exception {
        byte[] png = {(byte) 0x89, 'P', 'N', 'G', '\r', '\n', 0x1a, '\n', 1, 2, 3, 4};
        var photo = new org.springframework.mock.web.MockMultipartFile(
                "photo", "a.png", "image/png", png);

        // Signing up with a photo, then replacing it.
        String email = "photo-" + UUID.randomUUID() + "@example.invalid";
        String code = signUpCode(email);
        String signUp = http.perform(multipart("/api/auth/register").file(photo)
                .param("code", code)
                .param("name", "Photo Test").param("email", email).param("phone", "0910000000")
                .param("password", "long-enough-1").param("password_confirmation", "long-enough-1"))
                .andExpect(status().isCreated()).andReturn().getResponse().getContentAsString();
        String first = java.net.URI.create(json.readTree(signUp).path("user")
                .path("photo_url").asText()).getPath();
        http.perform(get(first)).andExpect(status().isOk())
                .andExpect(content().contentType("image/png")).andExpect(content().bytes(png));
        String changed = http.perform(multipart("/api/profile").file(photo)
                .param("name", "Photo Test").param("phone", "0910000000")
                .header("Authorization", "Bearer " + json.readTree(signUp).path("token").asText()))
                .andExpect(status().isOk()).andReturn().getResponse().getContentAsString();
        String second = java.net.URI.create(json.readTree(changed).path("user")
                .path("photo_url").asText()).getPath();
        http.perform(get(second)).andExpect(status().isOk());
        http.perform(get(first)).andExpect(status().isNotFound());

        // Someone else's photo cannot be removed under the runtime role.
        var transaction = new org.springframework.transaction.support.TransactionTemplate(
                managers.getObject());
        assertEquals(0, transaction.<Integer>execute(status -> {
            jdbc.execute("SET LOCAL ROLE zentrip_api_runtime");
            jdbc.queryForObject("SELECT set_config('app.user_id', ?, true)",
                    String.class, Long.toString(userId));
            return jdbc.update("DELETE FROM uploaded_images");
        }));

        // A partner's car photo.
        Long partnerId = jdbc.queryForObject("INSERT INTO partners (name, slug, service_type, status)"
                + " VALUES ('Photo cars', ?, 'car', 'active') RETURNING id", Long.class,
                "photo-cars-" + userId);
        jdbc.update("UPDATE users SET role = 'partner', partner_id = ? WHERE id = ?",
                partnerId, userId);
        String car = http.perform(multipart("/api/partner/car-images")
                .file(new org.springframework.mock.web.MockMultipartFile(
                        "image", "car.png", "image/png", png))
                .header("Authorization", "Bearer " + token))
                .andExpect(status().isOk()).andReturn().getResponse().getContentAsString();
        http.perform(get(java.net.URI.create(json.readTree(car).path("image_url").asText())
                .getPath())).andExpect(status().isOk()).andExpect(content().bytes(png));

        // Older files are copied under the same name; other files are left alone.
        String old = UUID.randomUUID() + ".png";
        String broken = UUID.randomUUID() + ".jpg";
        java.nio.file.Files.write(disk.resolve(old), png);
        java.nio.file.Files.write(disk.resolve(broken), new byte[] {1, 2, 3});
        java.nio.file.Files.write(disk.resolve("notes.txt"), new byte[] {1});
        ProfilePhotoStorage storage = new ProfilePhotoStorage(disk.toString(), jdbc, managers);
        storage.copyFilesToDatabase();
        storage.copyFilesToDatabase();
        http.perform(get("/uploads/" + old)).andExpect(status().isOk())
                .andExpect(content().bytes(png));
        http.perform(get("/uploads/" + broken)).andExpect(status().isNotFound());
        assertTrue(java.nio.file.Files.exists(disk.resolve(old)));
        jdbc.update("DELETE FROM uploaded_images");
    }

    private long announce(Map<String, Object> body) throws Exception {
        return json.readTree(http.perform(post("/api/admin/announcements")
                .header("Authorization", "Bearer " + token).contentType("application/json")
                .content(json.writeValueAsString(body))).andExpect(status().isCreated())
                .andReturn().getResponse().getContentAsString()).path("id").asLong();
    }

    @Test
    void adminPartnerChangesCanBeReversedWithoutDeletingTheirHistory() throws Exception {
        jdbc.update("UPDATE users SET role = 'admin' WHERE id = ?", userId);
        String ownerToken = UUID.randomUUID().toString();
        String email = ownerToken + "@example.invalid";
        long ownerId = jdbc.queryForObject("""
                INSERT INTO users (name, email, password)
                VALUES ('Partner Owner', ?, 'unused-test-hash') RETURNING id
                """, Long.class, email);
        jdbc.update("INSERT INTO api_tokens (user_id, token_hash, expires_at) VALUES (?, ?, ?)",
                ownerId, TokenAuthFilter.sha256(ownerToken),
                Timestamp.from(Instant.now().plusSeconds(3600)));

        JsonNode created = postJson("/api/admin/partners", Map.of(
                "name", "Integration Airline",
                "email", email,
                "service_type", "airline"), 201);
        long partnerId = created.path("partner").path("id").asLong();
        assertTrue(partnerId > 0);
        assertEquals("partner", jdbc.queryForObject(
                "SELECT role FROM users WHERE id = ?", String.class, ownerId));
        assertEquals(partnerId, jdbc.queryForObject(
                "SELECT partner_id FROM users WHERE id = ?", Long.class, ownerId));

        long listingId = jdbc.queryForObject("""
                INSERT INTO partner_listings
                    (partner_id, type, title, city, country, price, attributes)
                VALUES (?, 'flight', 'Preserved flight', 'Tripoli', 'Libya', 120, '{}'::jsonb)
                RETURNING id
                """, Long.class, partnerId);
        http.perform(get("/api/partner/dashboard")
                        .header("Authorization", "Bearer " + ownerToken))
                .andExpect(status().isOk());
        http.perform(get("/api/admin/partners")
                        .header("Authorization", "Bearer " + token))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.partners[?(@.id == " + partnerId + ")]").exists());

        http.perform(get("/api/admin/dashboard")
                        .header("Authorization", "Bearer " + token))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.summary.total_user_count").isNumber())
                .andExpect(jsonPath("$.summary.partner_count").isNumber());

        http.perform(delete("/api/admin/partners/" + partnerId)
                        .header("Authorization", "Bearer " + token))
                .andExpect(status().isOk());
        assertEquals("inactive", jdbc.queryForObject(
                "SELECT status FROM partners WHERE id = ?", String.class, partnerId));
        assertEquals("customer", jdbc.queryForObject(
                "SELECT role FROM users WHERE id = ?", String.class, ownerId));
        assertEquals(partnerId, jdbc.queryForObject(
                "SELECT partner_id FROM users WHERE id = ?", Long.class, ownerId));
        assertEquals(1, jdbc.queryForObject(
                "SELECT COUNT(*) FROM partner_listings WHERE id = ?", Integer.class, listingId));
        http.perform(get("/api/partner/dashboard")
                        .header("Authorization", "Bearer " + ownerToken))
                .andExpect(status().isForbidden());

        http.perform(post("/api/admin/partners/" + partnerId + "/activate")
                        .header("Authorization", "Bearer " + token))
                .andExpect(status().isOk());
        assertEquals("active", jdbc.queryForObject(
                "SELECT status FROM partners WHERE id = ?", String.class, partnerId));
        assertEquals("partner", jdbc.queryForObject(
                "SELECT role FROM users WHERE id = ?", String.class, ownerId));
        http.perform(get("/api/partner/dashboard")
                        .header("Authorization", "Bearer " + ownerToken))
                .andExpect(status().isOk());
    }

    @Test
    void legacyAttractionReviewMapsChosenPlacesAndRetiresOnlyAfterAdminApproval()
            throws Exception {
        jdbc.update("UPDATE users SET role = 'admin' WHERE id = ?", userId);
        long partnerId = jdbc.queryForObject("""
                INSERT INTO partners (slug, name, service_type, status)
                VALUES (?, 'Legacy Attractions', 'attraction', 'active')
                RETURNING id
                """, Long.class, UUID.randomUUID().toString());
        String ownerEmail = UUID.randomUUID() + "@example.invalid";
        long ownerId = jdbc.queryForObject("""
                INSERT INTO users (name, email, password, role, partner_id)
                VALUES ('Attraction Owner', ?, 'unused-test-hash', 'partner', ?)
                RETURNING id
                """, Long.class, ownerEmail, partnerId);
        jdbc.update("""
                INSERT INTO tourist_monuments
                    (id, title, location, description, tags)
                VALUES ('integration-existing-place', 'Existing Place', 'Tripoli, Libya',
                        'Already curated', '[]'::jsonb)
                """);
        long createListingId = jdbc.queryForObject("""
                INSERT INTO partner_listings
                    (partner_id, type, title, city, country, description, image_url,
                     price, active, attributes)
                VALUES (?, 'attraction', 'Old City Museum', 'Tripoli', 'Libya',
                        'Historic museum', 'https://example.invalid/museum.jpg',
                        3.50, TRUE,
                        '{"category":"museum","rating":4.8,"review_count":27,
                          "opening_hours":"9:00-17:00","tags":["History","Artifacts"]}'::jsonb)
                RETURNING id
                """, Long.class, partnerId);
        long omitListingId = jdbc.queryForObject("""
                INSERT INTO partner_listings
                    (partner_id, type, title, city, country, description, attributes)
                VALUES (?, 'attraction', 'Unverified site', 'Tripoli', 'Libya',
                        'Details need research', '{}'::jsonb)
                RETURNING id
                """, Long.class, partnerId);
        long existingListingId = jdbc.queryForObject("""
                INSERT INTO partner_listings
                    (partner_id, type, title, city, country, description, attributes)
                VALUES (?, 'attraction', 'Existing Place Duplicate', 'Tripoli', 'Libya',
                        'Same landmark', '{}'::jsonb)
                RETURNING id
                """, Long.class, partnerId);
        long otherTypeListingId = jdbc.queryForObject("""
                INSERT INTO partner_listings
                    (partner_id, type, title, city, country, description, attributes)
                VALUES (?, 'hotel', 'Legacy hotel', 'Tripoli', 'Libya',
                        'Non-place inventory', '{}'::jsonb)
                RETURNING id
                """, Long.class, partnerId);

        http.perform(get("/api/admin/partners/legacy-attractions")
                        .header("Authorization", "Bearer " + token))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.partners[?(@.id == " + partnerId + ")].listings.length()")
                        .value(4))
                .andExpect(jsonPath("$.partners[?(@.id == " + partnerId + ")].accounts[0]")
                        .value(ownerEmail));

        http.perform(delete("/api/admin/partners/" + partnerId)
                        .header("Authorization", "Bearer " + token))
                .andExpect(status().isConflict());
        assertEquals("active", jdbc.queryForObject(
                "SELECT status FROM partners WHERE id = ?", String.class, partnerId));

        JsonNode approved = postJson("/api/admin/partners/" + partnerId + "/attraction-review",
                Map.of(
                        "approved", true,
                        "listings", java.util.List.of(
                                Map.of("listing_id", createListingId, "action", "create"),
                                Map.of("listing_id", omitListingId, "action", "omit"),
                                Map.of("listing_id", existingListingId,
                                        "action", "existing",
                                        "monument_id", "integration-existing-place"))),
                200);
        assertEquals(2, approved.path("mapped_listing_count").asInt());
        assertEquals(1, approved.path("omitted_listing_count").asInt());

        assertEquals("inactive", jdbc.queryForObject(
                "SELECT status FROM partners WHERE id = ?", String.class, partnerId));
        assertEquals("customer", jdbc.queryForObject(
                "SELECT role FROM users WHERE id = ?", String.class, ownerId));
        assertEquals(4, jdbc.queryForObject(
                "SELECT COUNT(*) FROM partner_listings WHERE partner_id = ?",
                Integer.class, partnerId));
        assertEquals(1, jdbc.queryForObject(
                "SELECT COUNT(*) FROM partner_listings WHERE id = ? AND active = TRUE",
                Integer.class, createListingId));
        assertEquals(1, jdbc.queryForObject(
                "SELECT COUNT(*) FROM partner_listings WHERE id = ?",
                Integer.class, otherTypeListingId));
        assertEquals("Old City Museum", jdbc.queryForObject(
                "SELECT title FROM tourist_monuments WHERE id <> 'integration-existing-place' "
                        + "AND title = 'Old City Museum'",
                String.class));
        assertEquals("[\"History\", \"Artifacts\"]", jdbc.queryForObject(
                "SELECT tags::text FROM tourist_monuments WHERE title = 'Old City Museum'",
                String.class));
        assertEquals(userId, jdbc.queryForObject(
                "SELECT reviewed_by FROM legacy_attraction_partner_reviews WHERE partner_id = ?",
                Long.class, partnerId));

        http.perform(get("/api/admin/partners/legacy-attractions")
                        .header("Authorization", "Bearer " + token))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.partners[?(@.id == " + partnerId + ")].reviewed_at")
                        .exists());
    }

    @Test
    void registrationReturnsOneGeneratedIdAndValidSession() throws Exception {
        String email = UUID.randomUUID() + "@example.invalid";
        String code = signUpCode(email);
        MvcResult result = http.perform(multipart("/api/auth/register").param("code", code)
                        .param("name", "New Customer").param("email", email).param("phone", "123456789")
                        .param("password", "test-password-123").param("password_confirmation", "test-password-123"))
                .andExpect(status().isCreated()).andExpect(jsonPath("$.token").isString()).andReturn();
        String session = json.readTree(result.getResponse().getContentAsString()).get("token").asText();
        http.perform(get("/api/auth/me").header("Authorization", "Bearer " + session))
                .andExpect(status().isOk()).andExpect(jsonPath("$.user.email").value(email));
        assertEquals(1, jdbc.queryForObject("SELECT count(*) FROM users WHERE email = ?", Integer.class, email));
    }

    @Test
    void registrationSavesTheUserNameAndATakenOneCreatesNoAccount() throws Exception {
        String name = "r" + UUID.randomUUID().toString().replace("-", "").substring(0, 12);
        String email = UUID.randomUUID() + "@example.invalid";
        http.perform(signUp(email, signUpCode(email))
                        .param("username", name.toUpperCase(java.util.Locale.ROOT)))
                .andExpect(status().isCreated()).andExpect(jsonPath("$.user.username").value(name));

        String second = UUID.randomUUID() + "@example.invalid";
        String code = signUpCode(second);
        http.perform(signUp(second, code).param("username", name)).andExpect(status().isConflict());
        assertEquals(0, accounts(second));
        // Asked for together with the code, the taken name is refused before anything is mailed.
        http.perform(post("/api/auth/register/code").contentType("application/json")
                        .content(json.writeValueAsString(Map.of(
                                "email", UUID.randomUUID() + "@example.invalid", "username", name)))
                        .with(from("192.0.2.77")))
                .andExpect(status().isConflict());
        // The same visitor can sign up again without the taken name, with the same code.
        http.perform(signUp(second, code)).andExpect(status().isCreated())
                .andExpect(jsonPath("$.user.username").isEmpty());
    }

    @Test
    void anAccountIsOpenedOnlyWithTheCodeMailedToItsAddress() throws Exception {
        String email = UUID.randomUUID() + "@example.invalid";
        String other = UUID.randomUUID() + "@example.invalid";
        String code = signUpCode(email);
        String wrong = code.equals("000000") ? "000001" : "000000";

        http.perform(signUp(email, wrong)).andExpect(status().isUnprocessableEntity())
                .andExpect(jsonPath("$.errors.code[0]").value("The code is invalid or expired."));
        http.perform(signUp(other, code)).andExpect(status().isUnprocessableEntity());
        // The refused try is remembered, and a sign-up code does not reset a password.
        assertEquals(1, jdbc.queryForObject(
                "SELECT attempts FROM password_reset_codes WHERE email = ?", Integer.class, email));
        http.perform(post("/api/auth/verify-code").contentType("application/json")
                        .content(json.writeValueAsString(Map.of("email", email, "code", code)))
                        .with(from("192.0.2.77")))
                .andExpect(status().isUnprocessableEntity());
        assertEquals(0, accounts(email) + accounts(other));

        http.perform(signUp(email, code)).andExpect(status().isCreated());
        assertEquals(1, accounts(email));
        assertEquals(0, jdbc.queryForObject(
                "SELECT count(*) FROM password_reset_codes WHERE email = ?", Integer.class, email));
        http.perform(post("/api/auth/register/code").contentType("application/json")
                        .content(json.writeValueAsString(
                                Map.of("email", email.toUpperCase(java.util.Locale.ROOT))))
                        .with(from("192.0.2.77")))
                .andExpect(status().isUnprocessableEntity())
                .andExpect(jsonPath("$.errors.email[0]").value("The email has already been taken."));
    }

    @Test
    void aSignUpCodeStopsWorkingAfterFiveWrongTries() throws Exception {
        String email = UUID.randomUUID() + "@example.invalid";
        String code = signUpCode(email);
        String wrong = code.equals("000000") ? "000001" : "000000";
        for (int i = 0; i < 5; i++) {
            http.perform(signUp(email, wrong).with(from("192.0.2.78")))
                    .andExpect(status().isUnprocessableEntity());
        }
        http.perform(signUp(email, code).with(from("192.0.2.78")))
                .andExpect(status().isUnprocessableEntity());
        assertEquals(0, accounts(email));
    }

    @Test
    void aForgottenPasswordIsReplacedWithTheMailedCode() throws Exception {
        String email = token + "@example.invalid";
        http.perform(post("/api/auth/forgot-password").contentType("application/json")
                        .content(json.writeValueAsString(Map.of("email", email))))
                .andExpect(status().isOk());
        String code = mailedCode(email);
        // It cannot open another account for the address.
        http.perform(signUp(email, code).with(from("192.0.2.79")))
                .andExpect(status().isUnprocessableEntity());
        http.perform(post("/api/auth/reset-password").contentType("application/json")
                        .content(json.writeValueAsString(Map.of("email", email, "code", code,
                                "password", "brand-new-pass", "password_confirmation", "brand-new-pass")))
                        .with(from("192.0.2.79")))
                .andExpect(status().isOk());
        http.perform(post("/api/auth/login").contentType("application/json")
                        .content(json.writeValueAsString(
                                Map.of("email", email, "password", "brand-new-pass"))))
                .andExpect(status().isOk()).andExpect(jsonPath("$.user.email").value(email));
    }

    private int accounts(String email) {
        return jdbc.queryForObject("SELECT count(*) FROM users WHERE email = ?", Integer.class, email);
    }

    /** Asks for the code that confirms a new address and reads it from the message. */
    private String signUpCode(String email) throws Exception {
        http.perform(post("/api/auth/register/code").contentType("application/json")
                        .content(json.writeValueAsString(Map.of("email", email)))
                        .with(from("192.0.2.77")))
                .andExpect(status().isOk());
        return mailedCode(email);
    }

    private String mailedCode(String email) {
        var messages = org.mockito.ArgumentCaptor.forClass(
                org.springframework.mail.SimpleMailMessage.class);
        org.mockito.Mockito.verify(mailSender, org.mockito.Mockito.atLeastOnce())
                .send(messages.capture());
        var message = messages.getAllValues().getLast();
        assertEquals(email, message.getTo()[0]);
        assertEquals("noreply@example.invalid", message.getFrom());
        var code = java.util.regex.Pattern.compile("\\b\\d{6}\\b").matcher(message.getText());
        assertTrue(code.find());
        return code.group();
    }

    private static org.springframework.test.web.servlet.request.MockMultipartHttpServletRequestBuilder
            signUp(String email, String code) {
        var request = multipart("/api/auth/register");
        request.param("name", "New Customer").param("email", email).param("phone", "123456789")
                .param("password", "test-password-123")
                .param("password_confirmation", "test-password-123").param("code", code);
        request.with(from("192.0.2.77"));
        return request;
    }

    /** Its own address, so that other tests do not use up the hourly limits. */
    private static org.springframework.test.web.servlet.request.RequestPostProcessor from(
            String address) {
        return request -> { request.setRemoteAddr(address); return request; };
    }

    @Test
    void userNameIsSavedOnceAndATakenOneChangesNothing() throws Exception {
        String name = "u" + UUID.randomUUID().toString().replace("-", "").substring(0, 12);
        http.perform(multipart("/api/profile").header("Authorization", "Bearer " + token)
                        .param("name", "First").param("phone", "912345678")
                        .param("username", " " + name.toUpperCase(java.util.Locale.ROOT) + " "))
                .andExpect(status().isOk()).andExpect(jsonPath("$.user.username").value(name));
        // An app version without user names keeps the saved one.
        http.perform(multipart("/api/profile").header("Authorization", "Bearer " + token)
                        .param("name", "First").param("phone", "912345678"))
                .andExpect(status().isOk()).andExpect(jsonPath("$.user.username").value(name));

        long first = userId;
        customer();
        http.perform(multipart("/api/profile").header("Authorization", "Bearer " + token)
                        .param("name", "Changed").param("phone", "912345678")
                        .param("username", name))
                .andExpect(status().isConflict());
        assertNotEquals(first, userId);
        assertEquals("Migration Test", jdbc.queryForObject(
                "SELECT name FROM users WHERE id = ?", String.class, userId));
        http.perform(get("/api/auth/me").header("Authorization", "Bearer " + token))
                .andExpect(status().isOk()).andExpect(jsonPath("$.user.username").isEmpty());
    }

    @Test
    void passportDetailsAreEncryptedAndVisibleOnlyToTheirOwner() throws Exception {
        byte[] photo = new byte[] {(byte) 0xff, (byte) 0xd8, (byte) 0xff, 0x12, 0x34};
        byte[] expectedPhoto = photo.clone();
        String passportNumber = "AB1234567";
        String fullName = "Migration Test Person";
        http.perform(multipart("/api/profile/passport")
                        .file(new org.springframework.mock.web.MockMultipartFile(
                                "passport_image", "passport.jpg", "image/jpeg", photo))
                        .param("full_name", fullName)
                        .param("date_of_birth", "1990-04-15")
                        .param("gender", "F")
                        .param("nationality", "Libyan")
                        .param("passport_number", passportNumber.toLowerCase())
                        .param("passport_issuing_country", "LY")
                        .param("passport_expiry", "2030-04-15")
                        .with(request -> {
                            request.setMethod("PUT");
                            return request;
                        })
                        .header("Authorization", "Bearer " + token))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.saved").value(true))
                .andExpect(jsonPath("$.has_image").value(true));

        Map<String, Object> encrypted = jdbc.queryForMap("""
                SELECT profile_key_envelope, profile_ciphertext,
                       image_key_envelope, image_ciphertext
                FROM user_passport_profiles WHERE user_id = ?
                """, userId);
        byte[] encryptedProfile = (byte[]) encrypted.get("profile_ciphertext");
        byte[] encryptedPhoto = (byte[]) encrypted.get("image_ciphertext");
        assertEquals(384, ((byte[]) encrypted.get("profile_key_envelope")).length);
        assertEquals(384, ((byte[]) encrypted.get("image_key_envelope")).length);
        assertFalse(new String(encryptedProfile, java.nio.charset.StandardCharsets.UTF_8)
                .contains(passportNumber));
        assertFalse(new String(encryptedProfile, java.nio.charset.StandardCharsets.UTF_8)
                .contains(fullName));
        assertFalse(java.util.Arrays.equals(photo, encryptedPhoto));

        http.perform(get("/api/profile/passport").header("Authorization", "Bearer " + token))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.full_name").value(fullName))
                .andExpect(jsonPath("$.date_of_birth").value("1990-04-15"))
                .andExpect(jsonPath("$.gender").value("F"))
                .andExpect(jsonPath("$.nationality").value("Libyan"))
                .andExpect(jsonPath("$.passport_number").value(passportNumber))
                .andExpect(jsonPath("$.passport_issuing_country").value("LY"))
                .andExpect(jsonPath("$.passport_expiry").value("2030-04-15"))
                .andExpect(jsonPath("$.has_image").value(true));
        http.perform(get("/api/profile/passport/image")
                        .header("Authorization", "Bearer " + token))
                .andExpect(status().isOk())
                .andExpect(content().contentType("image/jpeg"))
                .andExpect(content().bytes(expectedPhoto));

        String otherToken = tokenFor("customer");
        http.perform(get("/api/profile/passport").header("Authorization", "Bearer " + otherToken))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.passport_number").value(""))
                .andExpect(jsonPath("$.has_image").value(false));
        http.perform(get("/api/profile/passport/image")
                        .header("Authorization", "Bearer " + otherToken))
                .andExpect(status().isNotFound());

        http.perform(delete("/api/profile/passport").header("Authorization", "Bearer " + token))
                .andExpect(status().isNoContent());
        assertEquals(0, jdbc.queryForObject(
                "SELECT COUNT(*) FROM user_passport_profiles WHERE user_id = ?",
                Integer.class, userId));
    }

    @Test
    void passportProfileRejectsInvalidDataAndUnauthenticatedReads() throws Exception {
        http.perform(get("/api/profile/passport")).andExpect(status().isUnauthorized());
        http.perform(multipart("/api/profile/passport")
                        .param("full_name", "Migration Test Person")
                        .param("date_of_birth", "1990-04-15")
                        .param("gender", "F")
                        .param("nationality", "Libyan")
                        .param("passport_number", "not valid")
                        .param("passport_issuing_country", "LY")
                        .param("passport_expiry", "2030-04-15")
                        .with(request -> {
                            request.setMethod("PUT");
                            return request;
                        })
                        .header("Authorization", "Bearer " + token))
                .andExpect(status().isUnprocessableEntity());
        assertEquals(0, jdbc.queryForObject(
                "SELECT COUNT(*) FROM user_passport_profiles WHERE user_id = ?",
                Integer.class, userId));
    }

    @Test
    void loginTrimsAndMatchesEmailWithoutCaseSensitivity() throws Exception {
        String password = UUID.randomUUID().toString();
        String email = jdbc.queryForObject(
                "SELECT email FROM users WHERE id = ?", String.class, userId).toUpperCase(java.util.Locale.ROOT);
        jdbc.update("UPDATE users SET email = ?, password = ? WHERE id = ?", email,
                new org.springframework.security.crypto.bcrypt.BCryptPasswordEncoder().encode(password),
                userId);
        JsonNode response = postJson("/api/auth/login",
                Map.of("email", "  " + email.toLowerCase(java.util.Locale.ROOT) + "  ",
                        "password", password), 200);
        assertFalse(response.path("token").asText().isBlank());
    }

    @Test
    void customerBookingHistoryReturnsAllOwnFlightAndStayRecordsOnly() throws Exception {
        long otherUserId = jdbc.queryForObject("""
                INSERT INTO users (name, email, password)
                VALUES ('Other Customer', ?, 'unused-test-hash') RETURNING id
                """, Long.class, UUID.randomUUID() + "@example.invalid");

        long ownHotelId = jdbc.queryForObject("""
                INSERT INTO bookings (
                    user_id, type, status, total_amount, details, title, subtitle,
                    "date", ref_code
                ) VALUES (
                    ?, 'hotel', 'upcoming', 120.00,
                    '{"end_date":"2035-11-12T11:00:00Z","image_url":"https://example.test/stay.jpg","rooms":2}'::jsonb,
                    'Harbor Hotel', 'Tunis', ?, 'HOTEL-OWN'
                ) RETURNING id
                """, Long.class, userId, Timestamp.from(Instant.parse("2035-11-10T14:00:00Z")));
        long ownAttractionId = jdbc.queryForObject("""
                INSERT INTO bookings (
                    user_id, type, status, total_amount, price, title, subtitle, "date", ref_code
                ) VALUES (?, 'attraction', 'upcoming', 25.00, 25.00,
                    'Museum Visit', 'Tunis', ?, 'TOUR-OWN')
                RETURNING id
                """, Long.class, userId, Timestamp.from(Instant.parse("2035-11-08T10:00:00Z")));
        long otherBookingId = jdbc.queryForObject("""
                INSERT INTO bookings (user_id, type, status, total_amount, title, subtitle, "date")
                VALUES (?, 'hotel', 'upcoming', 90.00, 'Private Stay', 'Tunis', ?)
                RETURNING id
                """, Long.class, otherUserId, Timestamp.from(Instant.parse("2035-11-15T14:00:00Z")));

        long ownFlightId = jdbc.queryForObject("""
                INSERT INTO trips (
                    user_id, title, destination, origin_code, origin_city,
                    destination_code, destination_city, departure_date, flight_number
                ) VALUES (?, 'My flight', 'Tunis', 'MJI', 'Misrata',
                    'TUN', 'Tunis', ?, 'ZT410')
                RETURNING id
                """, Long.class, userId, Timestamp.from(Instant.parse("2035-11-07T08:00:00Z")));
        long otherFlightId = jdbc.queryForObject("""
                INSERT INTO trips (user_id, title, destination, departure_date, flight_number)
                VALUES (?, 'Private flight', 'Cairo', ?, 'ZT900')
                RETURNING id
                """, Long.class, otherUserId, Timestamp.from(Instant.parse("2035-11-20T08:00:00Z")));

        JsonNode bookings = json.readTree(http.perform(get("/api/bookings")
                        .header("Authorization", "Bearer " + token))
                .andExpect(status().isOk())
                .andReturn().getResponse().getContentAsString()).path("bookings");
        assertEquals(2, bookings.size());
        assertTrue(java.util.stream.StreamSupport.stream(bookings.spliterator(), false)
                .anyMatch(booking -> booking.path("id").asLong() == ownHotelId));
        assertTrue(java.util.stream.StreamSupport.stream(bookings.spliterator(), false)
                .anyMatch(booking -> booking.path("id").asLong() == ownAttractionId));
        assertFalse(java.util.stream.StreamSupport.stream(bookings.spliterator(), false)
                .anyMatch(booking -> booking.path("id").asLong() == otherBookingId));
        JsonNode hotel = java.util.stream.StreamSupport.stream(bookings.spliterator(), false)
                .filter(booking -> booking.path("id").asLong() == ownHotelId)
                .findFirst().orElseThrow();
        assertEquals(120.00, hotel.path("price").asDouble());
        assertEquals("2", hotel.path("rooms").asText());

        JsonNode trips = json.readTree(http.perform(get("/api/trips")
                        .header("Authorization", "Bearer " + token))
                .andExpect(status().isOk())
                .andReturn().getResponse().getContentAsString()).path("trips");
        assertEquals(1, trips.size());
        assertEquals(ownFlightId, trips.get(0).path("id").asLong());
        assertFalse(java.util.stream.StreamSupport.stream(trips.spliterator(), false)
                .anyMatch(trip -> trip.path("id").asLong() == otherFlightId));
    }

    @Test
    void carBookingReturnsIdAndCancellationRestoresInventory() throws Exception {
        long listing = listing("car", "{\"available_vehicles\":1}");
        JsonNode response = postJson("/api/bookings", booking("car", listing), 201);
        long id = response.path("booking").path("id").asLong();
        assertTrue(id > 0);
        Map<String, Object> notification = jdbc.queryForMap("""
                SELECT user_id, kind, target_type, target_id, booking_ref
                FROM user_notifications WHERE event_key = ?
                """, "booking:" + id);
        assertEquals(userId, ((Number) notification.get("user_id")).longValue());
        assertEquals("booking", notification.get("kind"));
        assertEquals("booking", notification.get("target_type"));
        assertEquals(id, ((Number) notification.get("target_id")).longValue());
        assertEquals("0", jdbc.queryForObject(
                "SELECT attributes ->> 'available_vehicles' FROM partner_listings WHERE id = ?", String.class, listing));
        assertEquals(Instant.parse("2035-11-10T08:00:00Z"), jdbc.queryForObject(
                "SELECT \"date\" FROM bookings WHERE id = ?", Timestamp.class, id).toInstant());
        http.perform(delete("/api/bookings/" + id).header("Authorization", "Bearer " + token))
                .andExpect(status().isOk());
        assertEquals("1", jdbc.queryForObject(
                "SELECT attributes ->> 'available_vehicles' FROM partner_listings WHERE id = ?", String.class, listing));
        assertEquals(1, jdbc.queryForObject("SELECT count(*) FROM bookings WHERE id = ?", Integer.class, id));
    }

    @Test
    void hotelBookingAndRepeatedCancellationRestoreRoomsOnlyOnce() throws Exception {
        long listing = listing("hotel", "{}");
        long id = postJson("/api/bookings", booking("hotel", listing), 201)
                .path("booking").path("id").asLong();
        assertEquals(8, jdbc.queryForObject(
                "SELECT available_rooms FROM partner_listings WHERE id = ?", Integer.class, listing));
        for (int i = 0; i < 2; i++) {
            http.perform(delete("/api/bookings/" + id).header("Authorization", "Bearer " + token))
                    .andExpect(status().isOk());
        }
        assertEquals(10, jdbc.queryForObject(
                "SELECT available_rooms FROM partner_listings WHERE id = ?", Integer.class, listing));
    }

    @Test
    void taxiBookingCreatesBothTransferAndSchedule() throws Exception {
        JsonNode response = postJson("/api/transfers", Map.of(
                "provider_name", "Migration taxi", "vehicle_type", "sedan",
                "pickup_location", "Tripoli Airport", "dropoff_location", "Tripoli",
                "pickup_time", "2035-11-10T10:00:00+02:00", "duration_minutes", 60, "price", 50), 201);
        long id = response.path("transfer").path("id").asLong();
        assertTrue(id > 0);
        assertEquals(60, jdbc.queryForObject(
                "SELECT duration_minutes FROM transfer_schedules WHERE transfer_id = ?", Integer.class, id));
        assertEquals(Instant.parse("2035-11-10T08:00:00Z"), jdbc.queryForObject(
                "SELECT pickup_time FROM transfers WHERE id = ?", Timestamp.class, id).toInstant());
    }

    @Test
    void failedPaymentAttemptIsSavedButCannotCreateBookingAndSuccessIsOwnerScoped()
            throws Exception {
        JsonNode failedSession = postJson("/api/payments/checkout",
                Map.of("amount", 25, "currency", "USD"), 200);
        String failedSessionId = failedSession.path("session_id").asText();
        JsonNode failedAttempt = postJson(
                "/api/payments/verify/" + failedSessionId,
                Map.of("paid", false, "amount", 25, "currency", "USD"), 201);
        long failedAttemptId = failedAttempt.path("attempt_id").asLong();

        Map<String, Object> failedBooking = new java.util.HashMap<>(Map.of(
                "type", "attraction",
                "title", "Failed payment attraction",
                "subtitle", "Tripoli",
                "date", "2035-11-12T10:00:00Z",
                "price", 25,
                "ref_code", "ZT-FAILED-PAYMENT"));
        failedBooking.put("payment_attempt_id", failedAttemptId);
        postJson("/api/bookings", failedBooking, 402);
        assertEquals(0, jdbc.queryForObject(
                "SELECT COUNT(*) FROM bookings WHERE user_id = ?", Integer.class, userId));
        assertEquals("failed", jdbc.queryForObject(
                "SELECT status FROM payment_attempts WHERE id = ?",
                String.class, failedAttemptId));

        JsonNode successSession = postJson("/api/payments/checkout",
                Map.of("amount", 25, "currency", "USD"), 200);
        String successSessionId = successSession.path("session_id").asText();
        long successfulAttemptId = postJson(
                "/api/payments/verify/" + successSessionId,
                Map.of("paid", true, "amount", 25, "currency", "USD"), 201)
                .path("attempt_id").asLong();
        Map<String, Object> successfulBooking = new java.util.HashMap<>(failedBooking);
        successfulBooking.put("title", "Successful payment attraction");
        successfulBooking.put("payment_attempt_id", successfulAttemptId);
        long bookingId = postJson("/api/bookings", successfulBooking, 201)
                .path("booking").path("id").asLong();
        assertEquals(bookingId, jdbc.queryForObject(
                "SELECT booking_id FROM payment_attempts WHERE id = ?",
                Long.class, successfulAttemptId));

        String otherToken = UUID.randomUUID().toString();
        long otherUserId = jdbc.queryForObject("""
                INSERT INTO users (name, email, password)
                VALUES ('Other payment user', ?, 'unused-test-hash') RETURNING id
                """, Long.class, otherToken + "@example.invalid");
        jdbc.update("""
                INSERT INTO api_tokens (user_id, token_hash, expires_at)
                VALUES (?, ?, ?)
                """, otherUserId, TokenAuthFilter.sha256(otherToken),
                Timestamp.from(Instant.now().plusSeconds(3600)));
        http.perform(get("/api/payments/verify/" + successSessionId)
                        .header("Authorization", "Bearer " + otherToken))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.attempted").value(false))
                .andExpect(jsonPath("$.paid").value(false));
    }

    /** A stand-in for mypay.ly (sandbox) answering like MyPay's Odoo provider expects. */
    static final class FakeMyPay implements AutoCloseable {
        final com.sun.net.httpserver.HttpServer server;
        final java.util.List<String> requests = new java.util.concurrent.CopyOnWriteArrayList<>();
        volatile String status = "pending";
        volatile String paidAmount;
        volatile String lastAmount = "0";
        volatile boolean nativeSessions = true;
        private final java.util.concurrent.atomic.AtomicInteger tokens = new java.util.concurrent.atomic.AtomicInteger();

        FakeMyPay() throws java.io.IOException {
            server = com.sun.net.httpserver.HttpServer.create(
                    new java.net.InetSocketAddress("127.0.0.1", 0), 0);
            server.createContext("/pay/sandbox/api/v1/", exchange -> {
                String path = exchange.getRequestURI().getPath();
                String json = new String(exchange.getRequestBody().readAllBytes(),
                        java.nio.charset.StandardCharsets.UTF_8);
                String auth = String.valueOf(exchange.getRequestHeaders().getFirst("Authorization"));
                requests.add(path + "?" + exchange.getRequestURI().getRawQuery() + " " + json);
                int code = 200;
                String body;
                if (path.endsWith("/authentication/token") && json.contains("\"secret_id\":\"test-secret\"")) {
                    body = "{\"data\":{\"access_token\":\"one-time-" + tokens.incrementAndGet() + "\"}}";
                } else if (path.endsWith("/payment/create") && auth.startsWith("Bearer one-time-")) {
                    lastAmount = json.replaceAll(".*\"amount\":\"([0-9.]+)\".*", "$1");
                    String token = "MP" + tokens.get();
                    body = "{\"data\":{\"token\":\"" + token + "\",\"payment_url\":"
                            + "\"https://mypay.ly/pay/sandbox/v1/user/payment/preview/" + token + "\"}}";
                } else if (nativeSessions && path.endsWith("/checkout/sessions")
                        // MyPay wants the access token that created this payment.
                        && json.contains("\"payment_token\":\""
                                + auth.replace("Bearer one-time-", "MP") + "\"")) {
                    body = "{\"data\":{\"session_id\":\"sess_1\",\"session_token\":\"tok_1\"}}";
                } else if (path.endsWith("/payment/status") && auth.equals("Basic " + java.util.Base64.getEncoder()
                        .encodeToString("test-client:test-secret".getBytes(java.nio.charset.StandardCharsets.UTF_8)))) {
                    body = "{\"data\":{\"status\":\"" + status + "\",\"amount\":\""
                            + (paidAmount == null ? lastAmount : paidAmount)
                            + "\",\"currency\":\"LYD\",\"trx_ref\":\"TRX-" + UUID.randomUUID() + "\"}}";
                } else {
                    code = 401;
                    body = "{\"message\":\"Unauthenticated\"}";
                }
                byte[] bytes = body.getBytes(java.nio.charset.StandardCharsets.UTF_8);
                exchange.sendResponseHeaders(code, bytes.length);
                exchange.getResponseBody().write(bytes);
                exchange.close();
            });
            server.start();
        }

        MyPayClient client() {
            return new MyPayClient("http://127.0.0.1:" + server.getAddress().getPort()
                    + "/pay/sandbox/api/v1", "test-client", "test-secret");
        }

        @Override
        public void close() {
            server.stop(0);
        }
    }

    private JsonNode paymentStatus(String sessionId) throws Exception {
        String body = http.perform(get("/api/payments/verify/" + sessionId)
                        .header("Authorization", "Bearer " + token))
                .andExpect(status().isOk())
                .andReturn().getResponse().getContentAsString();
        return new com.fasterxml.jackson.databind.ObjectMapper().readTree(body);
    }

    @Test
    void myPayHostedPageIsSettledOnlyByMyPaysStatusEnquiry() throws Throwable {
        try (FakeMyPay fake = new FakeMyPay()) {
            // The disposable database test uses only this local fake provider;
            // ignore any simulator/live mode inherited from the workspace.
            apiController.setPaymentMode("auto");
            apiController.setMyPayClient(fake.client());
            apiController.setPublicApiUrl("https://api.scoutly.test/api");
            try {
                http.perform(get("/api/payments/methods").header("Authorization", "Bearer " + token))
                        .andExpect(status().isOk())
                        .andExpect(jsonPath("$.live").value(true))
                        .andExpect(jsonPath("$.methods[?(@.id == 'sadad')].flow").value("redirect"))
                        .andExpect(jsonPath("$.methods[?(@.id == 'masrafi_pay')].available").value(true));

                Map<String, Object> attraction = new java.util.HashMap<>(Map.of(
                        "type", "attraction", "title", "MyPay attraction", "subtitle", "Tripoli",
                        "date", "2035-11-16T10:00:00Z", "price", 25, "ref_code", "ZT-MYPAY"));
                postJson("/api/bookings", attraction, 402);

                JsonNode session = postJson("/api/payments/checkout", Map.of(
                        "amount", 25, "currency", "USD", "payment_method", "yusr_pay"), 200);
                String sessionId = session.path("session_id").asText();
                assertTrue(sessionId.startsWith("mp_"));
                assertEquals("redirect", session.path("flow").asText());
                assertTrue(session.path("checkout_url").asText().startsWith("https://mypay.ly/"));
                String create = fake.requests.get(1);
                assertTrue(create.contains("\"payment_gateway\":\"yasr-pay\""));
                assertTrue(create.contains("\"custom\":\"" + sessionId + "\""));
                assertTrue(create.contains("https://api.scoutly.test/api/payments/mypay/return?session_id=" + sessionId));
                String mypayToken = jdbc.queryForObject(
                        "SELECT process_id FROM payment_attempts WHERE session_id = ?", String.class, sessionId);

                // The browser comes back while MyPay still says pending: nothing is settled.
                http.perform(get("/api/payments/mypay/return?session_id=" + sessionId + "&canceled=1"))
                        .andExpect(status().isFound())
                        .andExpect(header().string("Location",
                                "https://api.scoutly.test/api/payments/cancel?session_id=" + sessionId));
                assertEquals("pending", paymentStatus(sessionId).path("status").asText());
                assertTrue(fake.requests.getLast().contains("token=" + mypayToken + "&custom=" + sessionId));

                // Cancelled, then MyPay reports a late success: the payment counts.
                fake.status = "cancelled";
                assertEquals("failed", paymentStatus(sessionId).path("status").asText());
                fake.status = "success";
                JsonNode paid = paymentStatus(sessionId);
                assertTrue(paid.path("paid").asBoolean());
                long attemptId = paid.path("attempt_id").asLong();
                assertTrue(jdbc.queryForObject("SELECT transaction_id FROM payment_attempts WHERE id = ?",
                        String.class, attemptId).startsWith("TRX-"));

                attraction.put("payment_attempt_id", attemptId);
                postJson("/api/bookings", attraction, 201);

                // A return without the app's token settles through MyPay's answer only.
                fake.status = "success";
                String second = postJson("/api/payments/checkout", Map.of(
                        "amount", 25, "currency", "USD", "payment_method", "sadad"), 200)
                        .path("session_id").asText();
                http.perform(get("/api/payments/mypay/return?session_id=" + second))
                        .andExpect(status().isFound())
                        .andExpect(header().string("Location",
                                "https://api.scoutly.test/api/payments/success?session_id=" + second));
                assertEquals("success", jdbc.queryForObject(
                        "SELECT status FROM payment_attempts WHERE session_id = ?", String.class, second));
                http.perform(get("/api/payments/mypay/return?session_id=mp_" + "0".repeat(32)))
                        .andExpect(status().isNotFound());

                // Paid less than asked: refused.
                String third = postJson("/api/payments/checkout", Map.of(
                        "amount", 25, "currency", "USD", "payment_method", "edfaali"), 200)
                        .path("session_id").asText();
                fake.paidAmount = "1.00";
                assertFalse(paymentStatus(third).path("paid").asBoolean());
                assertEquals("AMOUNT_MISMATCH", jdbc.queryForObject(
                        "SELECT failure_code FROM payment_attempts WHERE session_id = ?", String.class, third));
            } finally {
                apiController.setPaymentMethods("");
                apiController.setPaymentMode("auto");
                apiController.setMyPayClient(new MyPayClient("", "", ""));
                apiController.setPublicApiUrl("");
            }
        }
    }

    @Test
    void nativeCheckoutGivesTheAppASessionAndIsStillSettledByMyPaysStatus() throws Throwable {
        try (FakeMyPay fake = new FakeMyPay()) {
            apiController.setPaymentMode("auto");
            apiController.setMyPayClient(fake.client());
            apiController.setPublicApiUrl("https://api.scoutly.test/api");
            apiController.setPaymentMethods("tadawul,mobicash,sahary_pay");
            try {
                http.perform(get("/api/payments/methods").header("Authorization", "Bearer " + token))
                        .andExpect(jsonPath("$.methods.length()").value(3))
                        .andExpect(jsonPath("$.methods[?(@.available == true)].length()").value(
                                org.hamcrest.Matchers.hasSize(3)));
                Map<String, Object> order = Map.of("amount", 25, "currency", "USD",
                        "payment_method", "tadawul", "native", true);
                JsonNode session = postJson("/api/payments/checkout", order, 200);
                String sessionId = session.path("session_id").asText();
                assertTrue(sessionId.startsWith("mp_"));
                assertEquals("native", session.path("flow").asText());
                assertEquals("sess_1", session.path("native").path("session_id").asText());
                assertEquals("tok_1", session.path("native").path("session_token").asText());
                assertEquals("sandbox", session.path("native").path("environment").asText());
                assertEquals("moamalat", session.path("native").path("gateway").asText());
                assertFalse(session.toString().contains("test-secret")
                        || session.toString().contains("one-time-"));
                assertTrue(fake.requests.getLast().contains("\"payment_token\":\""
                        + jdbc.queryForObject("SELECT process_id FROM payment_attempts"
                                + " WHERE session_id = ?", String.class, sessionId) + "\""));
                // Whatever the app saw, only MyPay's answer to the server counts.
                assertEquals("pending", paymentStatus(sessionId).path("status").asText());
                fake.status = "success";
                assertTrue(paymentStatus(sessionId).path("paid").asBoolean());

                // MyPay does not open a session: the hosted page takes the same payment.
                fake.nativeSessions = false;
                JsonNode hosted = postJson("/api/payments/checkout", order, 200);
                assertEquals("redirect", hosted.path("flow").asText());
                assertFalse(hosted.has("native"));
                assertTrue(hosted.path("checkout_url").asText().startsWith("https://mypay.ly/"));
            } finally {
                apiController.setPaymentMethods("");
                apiController.setPaymentMode("auto");
                apiController.setMyPayClient(new MyPayClient("", "", ""));
                apiController.setPublicApiUrl("");
            }
        }
    }

    @Test
    @Transactional
    void paymentAttemptRowsCanOnlyBeReadAndChangedByTheirOwner() {
        long otherUserId = jdbc.queryForObject("""
                INSERT INTO users (name, email, password)
                VALUES ('Other payment owner', ?, 'unused-test-hash') RETURNING id
                """, Long.class, UUID.randomUUID() + "@example.invalid");
        long ownAttemptId = jdbc.queryForObject("""
                INSERT INTO payment_attempts (session_id, user_id, amount, currency, status)
                VALUES (?, ?, 12.50, 'USD', 'failed') RETURNING id
                """, Long.class, "own-payment-" + UUID.randomUUID(), userId);
        long otherAttemptId = jdbc.queryForObject("""
                INSERT INTO payment_attempts (session_id, user_id, amount, currency, status)
                VALUES (?, ?, 18.00, 'EUR', 'success') RETURNING id
                """, Long.class, "other-payment-" + UUID.randomUUID(), otherUserId);

        assumeRuntime(userId, "customer", null);
        assertEquals(1, visibleCount(
                "SELECT COUNT(*) FROM payment_attempts WHERE id IN (?, ?)",
                ownAttemptId, otherAttemptId));
        assertEquals(0, jdbc.update(
                "UPDATE payment_attempts SET status = 'failed' WHERE id = ?",
                otherAttemptId));
        jdbc.execute("SAVEPOINT reject_foreign_payment_delete");
        assertThrows(org.springframework.dao.DataAccessException.class,
                () -> jdbc.update(
                        "DELETE FROM payment_attempts WHERE id = ?", otherAttemptId));
        jdbc.execute("ROLLBACK TO SAVEPOINT reject_foreign_payment_delete");

        jdbc.execute("SAVEPOINT reject_foreign_payment_insert");
        assertThrows(org.springframework.dao.DataAccessException.class, () -> jdbc.update("""
                INSERT INTO payment_attempts (session_id, user_id, amount, currency, status)
                VALUES (?, ?, 7.00, 'USD', 'failed')
                """, "forged-payment-" + UUID.randomUUID(), otherUserId));
        jdbc.execute("ROLLBACK TO SAVEPOINT reject_foreign_payment_insert");
        assertEquals(1, visibleCount(
                "SELECT COUNT(*) FROM payment_attempts WHERE id = ?", ownAttemptId));
        assertEquals(0, visibleCount(
                "SELECT COUNT(*) FROM payment_attempts WHERE id = ?", otherAttemptId));
    }

    @Test
    void flightCancellationPreservesJsonAndRestoresSeatsOnce() throws Exception {
        long listing = listing("flight", "{\"seats_available\":5}");
        long trip = jdbc.queryForObject("""
                INSERT INTO trips (user_id, partner_listing_id, title, destination, details)
                VALUES (?, ?, 'Test flight', 'Tripoli', '{"passenger_count":2,"other":"preserved"}'::jsonb)
                RETURNING id
                """, Long.class, userId, listing);
        for (int i = 0; i < 2; i++) {
            http.perform(delete("/api/trips/" + trip).header("Authorization", "Bearer " + token))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.refund_status").value("pending_airline_review"));
        }
        Map<String, Object> record = jdbc.queryForMap("""
                SELECT status, details ->> 'other' AS other,
                       details ->> 'refund_status' AS refund_status,
                       details ->> 'refund_method' AS refund_method,
                       details ->> 'refund_requested_at' AS refund_requested_at
                FROM trips WHERE id = ?
                """, trip);
        assertEquals("cancelled", record.get("status"));
        assertEquals("preserved", record.get("other"));
        assertEquals("pending_airline_review", record.get("refund_status"));
        assertEquals("original_payment_method", record.get("refund_method"));
        assertNotNull(record.get("refund_requested_at"));
        assertEquals("7", jdbc.queryForObject(
                "SELECT attributes ->> 'seats_available' FROM partner_listings WHERE id = ?", String.class, listing));
    }

    @Test
    void failedBookingRollsBackInventoryReservation() throws Exception {
        long listing = listing("car", "{\"available_vehicles\":1}");
        Map<String, Object> body = new java.util.HashMap<>(booking("car", listing));
        body.put("title", "x".repeat(256)); // PostgreSQL rejects this after inventory is reserved.
        postJson("/api/bookings", body, 500);
        assertEquals("1", jdbc.queryForObject(
                "SELECT attributes ->> 'available_vehicles' FROM partner_listings WHERE id = ?", String.class, listing));
        assertEquals(0, jdbc.queryForObject(
                "SELECT count(*) FROM bookings WHERE user_id = ?", Integer.class, userId));
    }

    @Test
    void publicSearchAndMetadataQueriesExecuteOnPostgres() throws Exception {
        listing("hotel", "{\"latitude\":32.89,\"longitude\":13.19}");
        http.perform(get("/api/hotels/search").param("city", "triPOL"))
                .andExpect(status().isOk()).andExpect(jsonPath("$.hotels").isNotEmpty());
        http.perform(get("/api/hotels/nearby").param("lat", "32.89").param("lon", "13.19")
                        .param("radius", "5")).andExpect(status().isOk())
                .andExpect(jsonPath("$.hotels").isNotEmpty());
        http.perform(get("/api/offers")).andExpect(status().isOk());
        http.perform(get("/api/attractions/search")).andExpect(status().isOk());
    }

    @Test
    void anonymousPlaceVisitsDeduplicateAndRollUpByCountry() throws Exception {
        String firstPlace = "visit-" + UUID.randomUUID();
        String secondPlace = "visit-" + UUID.randomUUID();
        jdbc.update("""
                INSERT INTO tourist_monuments
                    (id, title, location, category, description, image_url, tags)
                VALUES (?, 'Visit fixture one', 'Tripoli, Libya', 'landmark', 'Fixture',
                        'https://example.invalid/visit-fixture-one.jpg', '[]'::jsonb),
                       (?, 'Visit fixture two', 'Benghazi, Libya', 'landmark', 'Fixture',
                        'https://example.invalid/visit-fixture-two.jpg', '[]'::jsonb)
                """, firstPlace, secondPlace);

        assertVisitCounted(firstPlace, "a".repeat(32), true);
        assertVisitCounted(firstPlace, "a".repeat(32), false);
        assertVisitCounted(secondPlace, "b".repeat(32), true);

        JsonNode response = json.readTree(http.perform(get("/api/attractions/search"))
                .andExpect(status().isOk())
                .andReturn().getResponse().getContentAsString());
        JsonNode first = findAttraction(response.path("attractions"), firstPlace);
        JsonNode second = findAttraction(response.path("attractions"), secondPlace);

        assertTrue(first.path("latitude").isNull());
        assertTrue(first.path("longitude").isNull());
        assertTrue(second.path("latitude").isNull());
        assertTrue(second.path("longitude").isNull());
        assertEquals(1, first.path("visit_count").asInt());
        assertEquals(2, first.path("country_visit_count").asInt());
        assertEquals(1, second.path("visit_count").asInt());
        assertEquals(2, second.path("country_visit_count").asInt());
    }

    private void assertVisitCounted(String placeId, String visitorId, boolean expected)
            throws Exception {
        JsonNode response = json.readTree(http.perform(
                        post("/api/attractions/" + placeId + "/visits")
                                .contentType("application/json")
                                .content(json.writeValueAsString(Map.of("visitor_id", visitorId))))
                .andExpect(status().isOk())
                .andReturn().getResponse().getContentAsString());
        assertEquals(expected, response.path("counted").asBoolean());
    }

    private static JsonNode findAttraction(JsonNode attractions, String id) {
        for (JsonNode attraction : attractions) {
            if (id.equals(attraction.path("id").asText())) return attraction;
        }
        fail("Place not returned from attraction search: " + id);
        return null;
    }

    @Test
    void partnerListingCreationReturnsOnlyItsGeneratedId() throws Exception {
        long existing = listing("car", "{\"available_vehicles\":1}");
        long partnerId = jdbc.queryForObject(
                "SELECT partner_id FROM partner_listings WHERE id = ?", Long.class, existing);
        jdbc.update("UPDATE users SET role = 'partner', partner_id = ? WHERE id = ?", partnerId, userId);
        JsonNode response = postJson("/api/partner/listings", Map.of(
                "type", "car", "title", "New migration car", "city", "Tripoli",
                "image_url", "https://example.invalid/car.png", "price", 80,
                "attributes", Map.of("available_vehicles", 2)), 200);
        long id = response.path("listing").path("id").asLong();
        assertTrue(id > 0);
        assertEquals(partnerId, jdbc.queryForObject(
                "SELECT partner_id FROM partner_listings WHERE id = ?", Long.class, id));
        http.perform(get("/api/partner/dashboard").header("Authorization", "Bearer " + token))
                .andExpect(status().isOk());
    }

    @Test
    void aCarCanWaitInAnyLibyanCity() throws Exception {
        long existing = listing("car", "{\"available_vehicles\":1}");
        long partnerId = jdbc.queryForObject(
                "SELECT partner_id FROM partner_listings WHERE id = ?", Long.class, existing);
        jdbc.update("UPDATE users SET role = 'partner', partner_id = ? WHERE id = ?", partnerId, userId);
        Map<String, String> stored = Map.of(
                "Zawiya", "Zawiya", "الزاوية", "Zawiya", "zliten", "Zliten",
                "Sirte", "Sirte", "tripoli", "Tripoli");
        for (Map.Entry<String, String> city : stored.entrySet()) {
            long id = postJson("/api/partner/listings", carIn(city.getKey()), 200)
                    .path("listing").path("id").asLong();
            assertEquals(city.getValue(), jdbc.queryForObject("""
                    SELECT city FROM partner_listings
                    WHERE id = ? AND country = 'Libya' AND attributes ->> 'pickup_location' = city
                    """, String.class, id), city.getKey());
            http.perform(get("/api/inventory/car").param("city", city.getValue()))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items[?(@.id == 'partner-" + id + "')]").exists());
        }
        for (String elsewhere : java.util.List.of("", "Tunis", "Zaw", "Leptis Magna")) {
            postJson("/api/partner/listings", carIn(elsewhere), 400);
        }

        // Only a city with an airport has its code; a moved car keeps none.
        jdbc.update("UPDATE partner_listings SET attributes = attributes || "
                + "'{\"location_code\":\"MJI\",\"location_region\":\"Western Libya\"}' WHERE id = ?", existing);
        call(put("/api/partner/listings/" + existing), token, carIn("Zawiya"), 200);
        assertEquals("Zawiya|", jdbc.queryForObject("""
                SELECT CONCAT(city, '|', attributes ->> 'location_code', attributes ->> 'location_region')
                FROM partner_listings WHERE id = ?
                """, String.class, existing));
    }

    private static Map<String, Object> carIn(String city) {
        return Map.of("type", "car", "title", "A car", "city", city,
                "image_url", "https://example.invalid/car.png", "price", 80,
                "attributes", Map.of("available_vehicles", 2));
    }

    @Test
    void tripsEndpointRefusesPartnerFlightsAndLeavesTheirSeatsUnsold() throws Exception {
        // It used to charge one economy seat and reserve passenger_count
        // seats in any cabin; partner seats are sold at /bookings/confirm.
        long listing = listing("flight", "{\"seats_available\":5}");
        postJson("/api/trips", Map.of(
                "origin_code", "MRA", "origin_city", "Misrata",
                "destination_code", "MJI", "destination_city", "Tripoli",
                "departure_date", "2035-11-10T10:00:00+02:00",
                "arrival_date", "2035-11-10T11:00:00+02:00",
                "flight_number", "ZT51", "seat_class", "First",
                "partner_listing_id", listing, "passenger_count", 5), 422);
        assertEquals("5", jdbc.queryForObject(
                "SELECT attributes ->> 'seats_available' FROM partner_listings WHERE id = ?", String.class, listing));
        assertEquals(0, jdbc.queryForObject(
                "SELECT COUNT(*) FROM trips WHERE partner_listing_id = ?", Integer.class, listing));
    }

    long paidSimulatedAttempt(int amountUsd) throws Exception {
        String sessionId = postJson("/api/payments/checkout",
                Map.of("amount", amountUsd, "currency", "USD"), 200).path("session_id").asText();
        return postJson("/api/payments/verify/" + sessionId,
                Map.of("paid", true, "amount", amountUsd, "currency", "USD"), 201)
                .path("attempt_id").asLong();
    }

    @Test
    void hotelBookingChargesEveryReservedRoom() throws Exception {
        long listing = listing("hotel", "{}");
        // 100 a night x 2 nights x 2 rooms + 12% = 448.00; one room is 224.00.
        Map<String, Object> underpaid = new java.util.HashMap<>(booking("hotel", listing));
        underpaid.put("payment_attempt_id", paidSimulatedAttempt(224));
        postJson("/api/bookings", underpaid, 402);
        assertEquals(10, jdbc.queryForObject(
                "SELECT available_rooms FROM partner_listings WHERE id = ?", Integer.class, listing));

        Map<String, Object> tooManyRooms = new java.util.HashMap<>(booking("hotel", listing));
        tooManyRooms.put("rooms", 11);
        postJson("/api/bookings", tooManyRooms, 422);
        assertEquals(0, jdbc.queryForObject(
                "SELECT COUNT(*) FROM bookings WHERE partner_listing_id = ?", Integer.class, listing));

        Map<String, Object> paid = new java.util.HashMap<>(booking("hotel", listing));
        paid.put("payment_attempt_id", paidSimulatedAttempt(448));
        long id = postJson("/api/bookings", paid, 201).path("booking").path("id").asLong();
        assertEquals(0, new java.math.BigDecimal("448.00").compareTo(jdbc.queryForObject(
                "SELECT price FROM bookings WHERE id = ?", java.math.BigDecimal.class, id)));
        assertEquals(8, jdbc.queryForObject(
                "SELECT available_rooms FROM partner_listings WHERE id = ?", Integer.class, listing));
    }

    @Test
    void hotelBookingChargesThePartnersOwnTaxAndFeesRate() throws Exception {
        // 100 a night x 2 nights x 2 rooms = 400 before the partner's rate.
        long dearer = listing("hotel", "{}");
        jdbc.update("UPDATE partner_listings SET tax_and_fees_percentage = 20 WHERE id = ?", dearer);
        Map<String, Object> underpaid = new java.util.HashMap<>(booking("hotel", dearer));
        underpaid.put("payment_attempt_id", paidSimulatedAttempt(448)); // 400 + 12%, not + 20%
        postJson("/api/bookings", underpaid, 402);

        long cheaper = listing("hotel", "{}");
        jdbc.update("UPDATE partner_listings SET tax_and_fees_percentage = 5 WHERE id = ?", cheaper);
        Map<String, Object> paid = new java.util.HashMap<>(booking("hotel", cheaper));
        paid.put("payment_attempt_id", paidSimulatedAttempt(420)); // 400 + 5%, as the app shows
        long id = postJson("/api/bookings", paid, 201).path("booking").path("id").asLong();
        assertEquals(0, new java.math.BigDecimal("420.00").compareTo(jdbc.queryForObject(
                "SELECT price FROM bookings WHERE id = ?", java.math.BigDecimal.class, id)));
    }

    @Test
    void soldOutBookingDoesNotCreateReservationOrNegativeInventory() throws Exception {
        long listing = listing("hotel", "{}");
        jdbc.update("UPDATE partner_listings SET available_rooms = 1 WHERE id = ?", listing);
        postJson("/api/bookings", booking("hotel", listing), 409);
        assertEquals(1, jdbc.queryForObject(
                "SELECT available_rooms FROM partner_listings WHERE id = ?", Integer.class, listing));
        assertEquals(0, jdbc.queryForObject(
                "SELECT count(*) FROM bookings WHERE user_id = ?", Integer.class, userId));
    }

    @Test
    void postgresUpsertUpdatesPreferencesInsteadOfDuplicatingThem() throws Exception {
        for (String destination : new String[]{"Tripoli", "Misrata"}) {
            http.perform(put("/api/preferences/travel").header("Authorization", "Bearer " + token)
                            .contentType("application/json").content(json.writeValueAsString(Map.of(
                                    "preferred_destination", destination,
                                    "budget_level", "balanced", "travel_pace", "balanced",
                                    "trip_duration_days", 7, "travelers", 2, "interests", java.util.List.of()))))
                    .andExpect(status().isOk());
        }
        assertEquals(1, jdbc.queryForObject(
                "SELECT count(*) FROM travel_preferences WHERE user_id = ?", Integer.class, userId));
        assertEquals("Misrata", jdbc.queryForObject(
                "SELECT preferred_destination FROM travel_preferences WHERE user_id = ?", String.class, userId));
    }

    @Test
    void staffSummaryAndReservationUnionsWorkWithPostgresTypes() throws Exception {
        jdbc.update("UPDATE users SET role = 'admin' WHERE id = ?", userId);
        for (String path : new String[]{"/api/admin/dashboard", "/api/admin/reservations", "/api/admin/customers"}) {
            http.perform(get(path).header("Authorization", "Bearer " + token)).andExpect(status().isOk());
        }

        // The administrator can call who booked each kind of reservation.
        jdbc.update("UPDATE users SET phone = '+218912345678' WHERE id = ?", userId);
        jdbc.update("INSERT INTO trips (user_id, title, destination) VALUES (?, 'Flight', 'Sebha')",
                userId);
        jdbc.update("""
                INSERT INTO bookings (user_id, type, title, status)
                VALUES (?, 'Hotel', 'Hotel', 'confirmed')
                """, userId);
        jdbc.update("""
                INSERT INTO transfers
                    (user_id, provider_name, vehicle_type, pickup_location, dropoff_location,
                     pickup_time, price, passengers, status)
                VALUES (?, 'Driver', 'Sedan', 'A', 'B', NOW(), 10, 1, 'upcoming')
                """, userId);
        java.util.Set<String> types = new java.util.HashSet<>();
        for (JsonNode row : call(get("/api/admin/reservations"), token, null, 200)
                .path("reservations")) {
            if (!"+218912345678".equals(row.path("customer_phone").asText())) continue;
            types.add(row.path("type").asText());
        }
        assertEquals(java.util.Set.of("Flight", "Hotel", "Transfer"), types);
    }

    @Test
    void seatMapReadsRealFaresCabinsAndLiveHolds() throws Exception {
        long flight = listing("flight", """
                {"seat_layout":"2-2","seat_rows":16,"seats_available":50,
                 "business_price":331,"extra_legroom_rows":[2,9],
                 "cabins":[{"id":"front","name":"Forward cabin","row_start":1,"row_end":8},
                           {"id":"rear","name":"Rear cabin","row_start":9,"row_end":16}]}
                """);
        jdbc.update("""
                INSERT INTO flight_seat_holds
                    (flight_listing_id,user_id,seat_number,status,expires_at)
                VALUES (?,?,'1A','confirmed',NOW()+INTERVAL '15 minutes'),
                       (?,?,'9D','reserved',NOW()+INTERVAL '15 minutes'),
                       (?,?,'9A','reserved',NOW()-INTERVAL '1 minute')
                """, flight, userId, flight, userId, flight, userId);
        http.perform(get("/api/flights/" + flight + "/seats").header("Authorization", "Bearer " + token))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.seat_letters.length()").value(4))
                .andExpect(jsonPath("$.row_count").value(16))
                .andExpect(jsonPath("$.occupied_seats.length()").value(2))
                .andExpect(jsonPath("$.fares[0].price").value(100))
                .andExpect(jsonPath("$.fares[0].available_seats").value(49))
                .andExpect(jsonPath("$.fares[1].price").value(331))
                .andExpect(jsonPath("$.fares[1].shared_inventory").value(true))
                .andExpect(jsonPath("$.cabins[0].name").value("Forward cabin"))
                .andExpect(jsonPath("$.cabins[0].total_seats").value(32))
                .andExpect(jsonPath("$.cabins[0].available_seats").value(31))
                .andExpect(jsonPath("$.cabins[1].rows[0]").value(9))
                .andExpect(jsonPath("$.extra_legroom_rows[0]").value(2))
                .andExpect(jsonPath("$.pricing.extra_legroom_fee").value(15));
    }

    @Test
    void customersSeeAndRespectSeatsHeldByOtherCustomers() throws Exception {
        long flight = listing("flight", """
                {"seat_layout":"2-2","seat_rows":16,"seats_available":50}
                """);
        long other = jdbc.queryForObject("""
                INSERT INTO users (name, email, password)
                VALUES ('Other Customer', ?, 'unused-test-hash') RETURNING id
                """, Long.class, UUID.randomUUID() + "@example.invalid");
        jdbc.update("""
                INSERT INTO flight_seat_holds
                    (flight_listing_id,user_id,seat_number,status,expires_at)
                VALUES (?,?,'1A','confirmed',NOW()+INTERVAL '15 minutes'),
                       (?,?,'9D','reserved',NOW()+INTERVAL '15 minutes'),
                       (?,?,'9A','reserved',NOW()-INTERVAL '1 minute')
                """, flight, other, flight, other, flight, other);

        // Row-level security hides the other customer's rows, but the seat map
        // must still show their confirmed and live seats as taken.
        http.perform(get("/api/flights/" + flight + "/seats").header("Authorization", "Bearer " + token))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.occupied_seats.length()").value(2))
                .andExpect(jsonPath("$.occupied_seats[0]").value("1A"))
                .andExpect(jsonPath("$.occupied_seats[1]").value("9D"));

        // A seat someone else holds is refused cleanly, not with a database error.
        postJson("/api/flights/" + flight + "/seats/reserve", Map.of("seats", java.util.List.of("9D")), 409);

        // An expired hold of another customer is released and the seat can be taken.
        postJson("/api/flights/" + flight + "/seats/reserve", Map.of("seats", java.util.List.of("9A")), 200);
        assertEquals(userId, jdbc.queryForObject("""
                SELECT user_id FROM flight_seat_holds
                WHERE flight_listing_id = ? AND seat_number = '9A'
                """, Long.class, flight));
    }

    @Test
    void seatMapKeepsActualCabinsAndOffersEveryFareClass() throws Exception {
        long flight = listing("flight", """
                {"seat_layout":"3-3","seat_rows":30,"seats_available":10}
                """);
        http.perform(get("/api/flights/" + flight + "/seats").header("Authorization", "Bearer " + token))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.cabins.length()").value(1))
                .andExpect(jsonPath("$.cabins[0].rows.length()").value(30))
                .andExpect(jsonPath("$.cabins[0].total_seats").value(180))
                .andExpect(jsonPath("$.cabins[0].available_seats").value(10))
                // Business and first fall back to the default multipliers.
                .andExpect(jsonPath("$.fares.length()").value(3))
                .andExpect(jsonPath("$.fares[2].id").value("first"));
    }

    @Test
    void invalidCabinRangesReturnAnExplicitConfigurationError() throws Exception {
        long flight = listing("flight", """
                {"seat_layout":"2-2","seat_rows":16,"seats_available":64,
                 "cabins":[{"rows":[1,2]},{"rows":[2,3]}]}
                """);
        http.perform(get("/api/flights/" + flight + "/seats").header("Authorization", "Bearer " + token))
                .andExpect(status().isConflict());
        assertEquals(0, jdbc.queryForObject(
                "SELECT count(*) FROM flight_seat_holds WHERE flight_listing_id = ?", Integer.class, flight));
    }

    @Test
    void selectedFareAndConfiguredLegroomUseTheSamePricingAtConfirmation() throws Exception {
        long flight = listing("flight", """
                {"seat_layout":"2-2","seat_rows":16,"seats_available":64,
                 "business_price":331,"extra_legroom_rows":[2],
                 "origin_code":"MRA","origin_city":"Misrata",
                 "destination_code":"MJI","destination_city":"Tripoli",
                 "departure_time":"2035-11-20T10:00:00+02:00",
                 "arrival_time":"2035-11-20T11:00:00+02:00"}
                """);
        postJson("/api/flights/" + flight + "/seats/reserve", Map.of("seats", java.util.List.of("2A")), 200);
        JsonNode confirmed = postJson("/api/bookings/confirm", Map.of(
                "flight_id", flight, "seats", java.util.List.of("2A"), "seat_class", "business",
                "extras", java.util.List.of("flexible_ticket"),
                "passengers", java.util.List.of(Map.of(
                        "type", "adult",
                        "name", "Samir Test",
                        "date_of_birth", "1990-04-15",
                        "gender", "M",
                        "nationality", "Libyan",
                        "passport_number", "AB1234567",
                        "passport_issuing_country", "LY",
                        "passport_expiry", "2030-04-15",
                        "seat", "2A"))), 201);
        assertEquals(412.96, confirmed.path("booking").path("total_price").asDouble(), .001);
        long tripId = confirmed.path("trip").path("id").asLong();
        assertEquals("Business", jdbc.queryForObject(
                "SELECT seat_class FROM trips WHERE id = ?", String.class, tripId));
        String savedTripDetails = jdbc.queryForObject(
                "SELECT details::text FROM trips WHERE id = ?", String.class, tripId);
        assertFalse(savedTripDetails.contains("AB1234567"));
        assertFalse(savedTripDetails.contains("Samir Test"));
        assertTrue(json.readTree(savedTripDetails)
                .path("passengers_sealed").path("data").isTextual());
        assertFalse(json.readTree(savedTripDetails).has("passengers"));
        assertEquals("confirmed", jdbc.queryForObject(
                "SELECT status FROM flight_seat_holds WHERE flight_listing_id = ?", String.class, flight));
        assertEquals(1, jdbc.queryForObject("""
                SELECT COUNT(*) FROM user_notifications
                WHERE user_id = ? AND event_key = ? AND target_type = 'trip'
                """, Integer.class, userId,
                "flight-booking:" + confirmed.path("trip").path("id").asLong()));
    }

    @Test
    @Transactional
    void dealConfirmationUsesItsLinkedFlightAndPersistsTheStayWithTheTicket() throws Exception {
        long flight = listing("flight", """
                {"seat_layout":"2-2","seat_rows":16,"seats_available":64,
                 "origin_code":"MRA","origin_city":"Misrata",
                 "destination_code":"MJI","destination_city":"Tripoli",
                 "flight_number":"MW123","departure_time":"2035-11-20T10:00:00+02:00",
                 "arrival_time":"2035-11-20T11:00:00+02:00"}
                """);
        String offerId = UUID.randomUUID().toString();
        jdbc.update("""
                INSERT INTO offers (
                    id, title, location, country, destination_code, description,
                    image_url, price_per_person, flight_price_per_person,
                    hotel_price_per_night, duration_nights, rating, review_count,
                    highlights, flight_listing_id, is_featured, category, is_active
                ) VALUES (?, 'Tripoli Escape', 'Tripoli', 'Libya', 'MJI',
                    'A package stay', '', 340, 100, 80, 3, 4.8, 10,
                    '[]'::jsonb, ?, FALSE, 'city', TRUE)
                """, offerId, flight);
        JsonNode visibleOffers = json.readTree(http.perform(get("/api/offers")
                        .header("Authorization", "Bearer " + token))
                .andExpect(status().isOk())
                .andReturn().getResponse().getContentAsString());
        boolean offerIsPublic = false;
        for (JsonNode candidate : visibleOffers.path("offers")) {
            if (offerId.equals(candidate.path("id").asText())) {
                offerIsPublic = true;
                break;
            }
        }
        assertTrue(offerIsPublic);
        postJson("/api/flights/" + flight + "/seats/reserve",
                Map.of("seats", java.util.List.of("2A")), 200);

        JsonNode confirmed = postJson("/api/bookings/confirm", Map.of(
                "flight_id", flight,
                "offer_id", offerId,
                "seats", java.util.List.of("2A"),
                "seat_class", "economy"), 201);
        long tripId = confirmed.path("trip").path("id").asLong();
        long packageBookingId = confirmed.path("booking")
                .path("package_booking_id").asLong();
        String reference = confirmed.path("booking").path("reference").asText();

        assertEquals(240, confirmed.path("booking").path("hotel_total").asDouble(), .001);
        assertEquals("Tripoli Escape", jdbc.queryForObject(
                "SELECT title FROM bookings WHERE id = ? AND type = 'package'",
                String.class, packageBookingId));
        assertEquals(tripId, jdbc.queryForObject(
                "SELECT trip_id FROM bookings WHERE id = ?",
                Long.class, packageBookingId));
        assertEquals(reference, jdbc.queryForObject(
                "SELECT ref_code FROM bookings WHERE id = ?",
                String.class, packageBookingId));
        assertEquals("Tripoli Escape", jdbc.queryForObject(
                "SELECT details ->> 'package_title' FROM trips WHERE id = ?",
                String.class, tripId));
        assertEquals(1, jdbc.queryForObject("""
                SELECT COUNT(*) FROM user_notifications
                WHERE user_id = ? AND event_key = ? AND target_type = 'booking'
                """, Integer.class, userId, "package-booking:" + packageBookingId));

        // The trip and the stay are one purchase: cancelling either cancels both.
        http.perform(delete("/api/trips/" + tripId).header("Authorization", "Bearer " + token))
                .andExpect(status().isOk());
        assertEquals("cancelled", jdbc.queryForObject(
                "SELECT status FROM bookings WHERE id = ?", String.class, packageBookingId));
        jdbc.update("UPDATE bookings SET status = 'upcoming' WHERE id = ?", packageBookingId);
        jdbc.update("UPDATE trips SET status = 'upcoming' WHERE id = ?", tripId);
        http.perform(delete("/api/bookings/" + packageBookingId)
                        .header("Authorization", "Bearer " + token))
                .andExpect(status().isOk());
        assertEquals("cancelled", jdbc.queryForObject(
                "SELECT status FROM trips WHERE id = ?", String.class, tripId));
    }

    @Test
    @Transactional
    void coreRlsIsEnabledAndSeparatesCustomerPartnerAndAdminData() {
        assertFalse(jdbc.queryForObject("""
                SELECT rolsuper OR rolcanlogin OR rolbypassrls
                FROM pg_roles WHERE rolname = 'zentrip_api_runtime'
                """, Boolean.class));
        assertEquals(29, jdbc.queryForObject("""
                SELECT COUNT(*)
                FROM pg_class c
                JOIN pg_namespace n ON n.oid = c.relnamespace
                WHERE n.nspname = 'public'
                  AND c.relkind = 'r'
                  AND c.relrowsecurity
                  AND c.relname IN (
                      'partners', 'users', 'password_reset_codes', 'partner_listings',
                      'airports', 'user_reviews', 'user_profiles', 'ai_chat_messages',
                      'travel_preferences', 'tourist_monuments',
                      'legacy_attraction_partner_reviews', 'attraction_visit_counts',
                      'attraction_visit_dedup', 'offers', 'offer_catalog_metadata',
                      'trips', 'flight_seat_holds', 'bookings', 'transfers',
                      'transfer_schedules', 'api_tokens', 'hotel_destinations',
                      'landmark_places', 'landmark_place_aliases',
                       'landmark_search_areas', 'landmark_merge_candidates',
                       'user_push_tokens', 'payment_attempts',
                       'user_passport_profiles'
                  )
                """, Integer.class));

        long otherUserId = jdbc.queryForObject("""
                INSERT INTO users (name, email, password)
                VALUES ('Other Customer', ?, 'unused-test-hash') RETURNING id
                """, Long.class, UUID.randomUUID() + "@example.invalid");
        long adminId = jdbc.queryForObject("""
                INSERT INTO users (name, email, password, role)
                VALUES ('Admin', ?, 'unused-test-hash', 'admin') RETURNING id
                """, Long.class, UUID.randomUUID() + "@example.invalid");

        long ownListing = listing("hotel", "{}");
        long otherListing = listing("hotel", "{}");
        long ownPartnerId = jdbc.queryForObject(
                "SELECT partner_id FROM partner_listings WHERE id = ?", Long.class, ownListing);
        long otherPartnerId = jdbc.queryForObject(
                "SELECT partner_id FROM partner_listings WHERE id = ?", Long.class, otherListing);
        long partnerUserId = jdbc.queryForObject("""
                INSERT INTO users (name, email, password, role, partner_id)
                VALUES ('Partner User', ?, 'unused-test-hash', 'partner', ?) RETURNING id
                """, Long.class, UUID.randomUUID() + "@example.invalid", ownPartnerId);

        long ownBooking = rlsBooking(userId, ownPartnerId, ownListing);
        long otherBooking = rlsBooking(otherUserId, otherPartnerId, otherListing);
        long ownTrip = rlsTrip(userId, ownPartnerId, ownListing);
        long otherTrip = rlsTrip(otherUserId, otherPartnerId, otherListing);
        jdbc.update("INSERT INTO user_profiles (user_id, photo_url) VALUES (?, ?)",
                userId, "https://example.invalid/a.jpg");
        jdbc.update("INSERT INTO user_profiles (user_id, photo_url) VALUES (?, ?)",
                otherUserId, "https://example.invalid/b.jpg");

        assumeRuntime(userId, "customer", null);
        assertEquals(1, visibleCount("SELECT COUNT(*) FROM bookings WHERE id = ?", ownBooking));
        assertEquals(0, visibleCount("SELECT COUNT(*) FROM bookings WHERE id = ?", otherBooking));
        assertEquals(0, jdbc.update("UPDATE bookings SET status = 'changed' WHERE id = ?", otherBooking));
        assertEquals(0, jdbc.update("DELETE FROM bookings WHERE id = ?", otherBooking));
        assertEquals(1, visibleCount("SELECT COUNT(*) FROM trips WHERE id = ?", ownTrip));
        assertEquals(0, visibleCount("SELECT COUNT(*) FROM trips WHERE id = ?", otherTrip));
        assertEquals(0, jdbc.update("UPDATE trips SET status = 'changed' WHERE id = ?", otherTrip));
        assertEquals(0, jdbc.update("DELETE FROM trips WHERE id = ?", otherTrip));
        assertEquals(1, visibleCount("SELECT COUNT(*) FROM user_profiles WHERE user_id = ?", userId));
        assertEquals(0, visibleCount("SELECT COUNT(*) FROM user_profiles WHERE user_id = ?", otherUserId));
        assertEquals(0, jdbc.update(
                "UPDATE user_profiles SET photo_url = 'https://example.invalid/changed.jpg' WHERE user_id = ?",
                otherUserId));
        assertEquals(0, jdbc.update("DELETE FROM user_profiles WHERE user_id = ?", otherUserId));

        jdbc.execute("RESET ROLE");
        assumeRuntime(partnerUserId, "partner", ownPartnerId);
        assertEquals(1, visibleCount("SELECT COUNT(*) FROM bookings WHERE id = ?", ownBooking));
        assertEquals(0, visibleCount("SELECT COUNT(*) FROM bookings WHERE id = ?", otherBooking));
        assertEquals(0, jdbc.update("UPDATE bookings SET status = 'changed' WHERE id = ?", otherBooking));
        assertEquals(1, visibleCount("SELECT COUNT(*) FROM trips WHERE id = ?", ownTrip));
        assertEquals(0, visibleCount("SELECT COUNT(*) FROM trips WHERE id = ?", otherTrip));
        assertEquals(1, visibleCount("SELECT COUNT(*) FROM partner_listings WHERE id = ?", ownListing));
        assertEquals(0, visibleCount("SELECT COUNT(*) FROM partner_listings WHERE id = ?", otherListing));
        assertEquals(0, jdbc.update(
                "UPDATE partner_listings SET title = 'Not owned' WHERE id = ?", otherListing));
        assertEquals(0, jdbc.update("DELETE FROM partner_listings WHERE id = ?", otherListing));

        jdbc.execute("RESET ROLE");
        assumeRuntime(adminId, "admin", null);
        assertEquals(2, visibleCount(
                "SELECT COUNT(*) FROM bookings WHERE id IN (?, ?)", ownBooking, otherBooking));
        assertEquals(2, visibleCount(
                "SELECT COUNT(*) FROM trips WHERE id IN (?, ?)", ownTrip, otherTrip));
        assertEquals(2, visibleCount(
                "SELECT COUNT(*) FROM user_profiles WHERE user_id IN (?, ?)", userId, otherUserId));
        assertEquals(2, visibleCount(
                "SELECT COUNT(*) FROM partner_listings WHERE id IN (?, ?)", ownListing, otherListing));
    }

    @Test
    void publicRolesHaveNoDirectAccessToVisitCountersOrNewPrivateTables() {
        String[] protectedTables = {
                "attraction_visit_counts", "attraction_visit_dedup",
                "hotel_destinations", "landmark_places", "landmark_place_aliases",
                "landmark_search_areas", "landmark_merge_candidates",
                "legacy_attraction_partner_reviews", "user_push_tokens",
                "payment_attempts"
        };
        for (String table : protectedTables) {
            assertTrue(jdbc.queryForObject("""
                    SELECT relrowsecurity FROM pg_class
                    WHERE oid = to_regclass(?)
                    """, Boolean.class, "public." + table), table);
            for (String role : new String[]{"anon", "authenticated"}) {
                for (String privilege : new String[]{"SELECT", "INSERT", "UPDATE"}) {
                    assertFalse(jdbc.queryForObject(
                            "SELECT has_table_privilege(?, ?, ?)",
                            Boolean.class, role, "public." + table, privilege),
                            role + " must not have direct " + privilege + " on " + table);
                }
            }
        }

        for (String role : new String[]{"anon", "authenticated"}) {
            for (String privilege : new String[]{"SELECT", "INSERT", "UPDATE"}) {
                assertFalse(jdbc.queryForObject(
                        "SELECT has_table_privilege(?, 'public.schema_migrations', ?)",
                        Boolean.class, role, privilege),
                        role + " must not have direct " + privilege + " on schema_migrations");
            }
        }
    }

    @Test
    @Transactional
    void legacyAttractionReviewRowsAreVisibleOnlyToAdminRuntimeContext() {
        long partnerId = jdbc.queryForObject("""
                INSERT INTO partners (slug, name, service_type)
                VALUES (?, 'Review isolation partner', 'attraction') RETURNING id
                """, Long.class, UUID.randomUUID().toString());
        long reviewId = jdbc.queryForObject("""
                INSERT INTO legacy_attraction_partner_reviews
                    (partner_id, reviewed_by, decisions)
                VALUES (?, ?, '{}'::jsonb) RETURNING id
                """, Long.class, partnerId, userId);

        jdbc.execute("SET LOCAL ROLE zentrip_api_runtime");
        jdbc.queryForObject(
                "SELECT set_config('app.user_id', ?, true)",
                String.class, Long.toString(userId));
        jdbc.queryForObject(
                "SELECT set_config('app.auth_role', 'customer', true)", String.class);
        assertEquals(0, jdbc.queryForObject(
                "SELECT COUNT(*) FROM legacy_attraction_partner_reviews WHERE id = ?",
                Integer.class, reviewId));
        jdbc.queryForObject(
                "SELECT set_config('app.auth_role', 'admin', true)", String.class);
        assertEquals(1, jdbc.queryForObject(
                "SELECT COUNT(*) FROM legacy_attraction_partner_reviews WHERE id = ?",
                Integer.class, reviewId));
    }

    @Test
    @Transactional
    void pushTokenApiStoresAndRemovesAUsersOwnDeviceToken() throws Exception {
        String deviceToken = "fcm-" + UUID.randomUUID();
        http.perform(post("/api/users/fcm-token")
                        .header("Authorization", "Bearer " + token)
                        .contentType("application/json")
                        .content(json.writeValueAsString(Map.of(
                                "token", deviceToken, "platform", "android"))))
                .andExpect(status().isOk());

        Map<String, Object> stored = jdbc.queryForMap("""
                SELECT user_id, platform FROM user_push_tokens WHERE token = ?
                """, deviceToken);
        assertEquals(userId, ((Number) stored.get("user_id")).longValue());
        assertEquals("android", stored.get("platform"));

        http.perform(delete("/api/users/fcm-token")
                        .header("Authorization", "Bearer " + token)
                        .contentType("application/json")
                        .content(json.writeValueAsString(Map.of("token", deviceToken))))
                .andExpect(status().isNoContent());
        assertEquals(0, jdbc.queryForObject(
                "SELECT COUNT(*) FROM user_push_tokens WHERE token = ?",
                Integer.class, deviceToken));
    }

    @Test
    @Transactional
    void notificationInboxIsOwnerScopedAndSupportsReadState() throws Exception {
        long otherUserId = jdbc.queryForObject("""
                INSERT INTO users (name, email, password)
                VALUES ('Other Notification Owner', ?, 'unused-test-hash')
                RETURNING id
                """, Long.class, UUID.randomUUID() + "@example.invalid");
        long ownNotificationId = jdbc.queryForObject("""
                INSERT INTO user_notifications
                    (user_id, event_key, kind, title_en, title_ar,
                     body_en, body_ar, target_type, target_id, booking_ref)
                VALUES (?, ?, 'booking', 'Booking confirmed', 'تم تأكيد الحجز',
                        'Your booking is confirmed.', 'تم تأكيد حجزك.',
                        'booking', 501, 'ZT-OWN')
                RETURNING id
                """, Long.class, userId, "test-own-" + UUID.randomUUID());
        long otherNotificationId = jdbc.queryForObject("""
                INSERT INTO user_notifications
                    (user_id, event_key, kind, title_en, title_ar,
                     body_en, body_ar, target_type, target_id, booking_ref)
                VALUES (?, ?, 'booking', 'Other booking', 'حجز آخر',
                        'Private notification.', 'إشعار خاص.',
                        'booking', 502, 'ZT-OTHER')
                RETURNING id
                """, Long.class, otherUserId, "test-other-" + UUID.randomUUID());

        JsonNode listed = json.readTree(http.perform(get("/api/notifications")
                        .param("limit", "10")
                        .header("Authorization", "Bearer " + token))
                .andExpect(status().isOk())
                .andReturn().getResponse().getContentAsString()).path("notifications");
        assertEquals(1, listed.size());
        assertEquals(ownNotificationId, listed.get(0).path("id").asLong());

        http.perform(put("/api/notifications/" + ownNotificationId + "/read")
                        .header("Authorization", "Bearer " + token))
                .andExpect(status().isNoContent());
        assertNotNull(jdbc.queryForObject(
                "SELECT read_at FROM user_notifications WHERE id = ?",
                Timestamp.class, ownNotificationId));

        http.perform(put("/api/notifications/" + otherNotificationId + "/read")
                        .header("Authorization", "Bearer " + token))
                .andExpect(status().isNotFound());
        assertEquals(0, jdbc.queryForObject("""
                SELECT COUNT(*) FROM user_notifications
                WHERE id = ? AND read_at IS NOT NULL
                """, Integer.class, otherNotificationId));

        http.perform(put("/api/notifications/read-all")
                        .header("Authorization", "Bearer " + token))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.updated").value(0));
    }

    @Test
    @Transactional
    void runtimeRoleCannotReadOrDeleteAnotherUsersPushToken() {
        long otherUserId = jdbc.queryForObject("""
                INSERT INTO users (name, email, password)
                VALUES ('Push Token Owner', ?, 'unused-test-hash') RETURNING id
                """, Long.class, UUID.randomUUID() + "@example.invalid");
        String ownToken = "own-" + UUID.randomUUID();
        String otherToken = "other-" + UUID.randomUUID();
        jdbc.update("""
                INSERT INTO user_push_tokens (token, user_id, platform)
                VALUES (?, ?, 'web'), (?, ?, 'ios')
                """, ownToken, userId, otherToken, otherUserId);

        jdbc.execute("SET LOCAL ROLE zentrip_api_runtime");
        jdbc.queryForObject(
                "SELECT set_config('app.user_id', ?, true)",
                String.class, Long.toString(userId));
        jdbc.queryForObject(
                "SELECT set_config('app.auth_role', 'customer', true)", String.class);

        assertEquals(1, jdbc.queryForObject(
                "SELECT COUNT(*) FROM user_push_tokens", Integer.class));
        assertEquals(0, jdbc.update(
                "DELETE FROM user_push_tokens WHERE user_id = ? AND token = ?",
                otherUserId, otherToken));
    }

    private long rlsBooking(long ownerId, long partnerId, long listingId) {
        return jdbc.queryForObject("""
                INSERT INTO bookings (
                    user_id, partner_id, partner_listing_id, type, status,
                    total_amount, title, subtitle, "date"
                ) VALUES (?, ?, ?, 'hotel', 'upcoming', 100, 'RLS stay', 'Test', NOW())
                RETURNING id
                """, Long.class, ownerId, partnerId, listingId);
    }

    private long rlsTrip(long ownerId, long partnerId, long listingId) {
        return jdbc.queryForObject("""
                INSERT INTO trips (user_id, partner_id, partner_listing_id, title, destination)
                VALUES (?, ?, ?, 'RLS trip', 'Tripoli') RETURNING id
                """, Long.class, ownerId, partnerId, listingId);
    }

    private void assumeRuntime(long authenticatedUserId, String role, Long partnerId) {
        jdbc.execute("SET LOCAL ROLE zentrip_api_runtime");
        jdbc.queryForObject("SELECT set_config('app.user_id', ?, TRUE)", String.class,
                Long.toString(authenticatedUserId));
        jdbc.queryForObject("SELECT set_config('app.auth_role', ?, TRUE)", String.class, role);
        jdbc.queryForObject("SELECT set_config('app.partner_id', ?, TRUE)", String.class,
                partnerId == null ? "" : Long.toString(partnerId));
    }

    private int visibleCount(String query, Object... args) {
        return jdbc.queryForObject(query, Integer.class, args);
    }

    private String tokenFor(String role) {
        String other = UUID.randomUUID().toString();
        long id = jdbc.queryForObject("""
                INSERT INTO users (name, email, password, role)
                VALUES ('Visa Test', ?, 'unused-test-hash', ?) RETURNING id
                """, Long.class, other + "@example.invalid", role);
        jdbc.update("INSERT INTO api_tokens (user_id, token_hash, expires_at) VALUES (?, ?, ?)",
                id, TokenAuthFilter.sha256(other), Timestamp.from(Instant.now().plusSeconds(3600)));
        return other;
    }

    @Test
    void aiTravelPackageIsPricedLiveBookedOnceAndConfirmedIdempotently() throws Exception {
        long hotel = listing("hotel", "{}");
        long car = listing("car", "{\"available_vehicles\":2}");
        String checkIn = java.time.LocalDate.now().plusDays(20).toString();
        String checkOut = java.time.LocalDate.now().plusDays(22).toString();
        String packageId = UUID.randomUUID().toString();
        java.util.function.Function<Map<String, Object>, Map<String, Object>> request = prices -> {
            Map<String, Object> visa = new java.util.HashMap<>();
            visa.put("type", "visa");
            visa.put("price", null);
            visa.put("details", Map.of("country", "LY"));
            Map<String, Object> body = new java.util.HashMap<>();
            body.put("package", Map.of("package_id", packageId, "travelers", 1, "items", java.util.List.of(
                    Map.of("type", "hotel", "ref", "H1", "summary", "Migration hotel",
                            "price", prices.get("hotel"), "details", Map.of(
                                    "listing_id", hotel, "name", "Migration hotel",
                                    "city", "Tripoli", "check_in", checkIn, "check_out", checkOut)),
                    Map.of("type", "car", "ref", "C2", "summary", "Migration car",
                            "price", prices.get("car"), "details", Map.of(
                                    "listing_id", car, "name", "Migration car", "city", "Tripoli",
                                    "pickup_date", checkIn, "dropoff_date", checkOut)),
                    visa)));
            body.put("visa", Map.of("applicant_name", "Maria Rossi", "nationality", "Italy"));
            return body;
        };

        // A stale price is reported with the live total; nothing is booked.
        JsonNode changed = postJson("/api/packages/confirm",
                request.apply(Map.of("hotel", 1, "car", 1)), 409);
        assertEquals("PACKAGE_PRICE_CHANGED", changed.path("message").asText());
        java.math.BigDecimal hotelPrice = changed.path("items").get(0).path("price").decimalValue();
        java.math.BigDecimal carPrice = changed.path("items").get(1).path("price").decimalValue();
        java.math.BigDecimal total = changed.path("total").decimalValue();
        assertEquals(0, new java.math.BigDecimal("224.00").compareTo(hotelPrice)); // 100 × 2 × 1.12
        assertEquals(0, hotelPrice.add(carPrice).compareTo(total));

        String sessionId = postJson("/api/payments/checkout",
                Map.of("amount", total, "currency", "USD"), 200).path("session_id").asText();
        long attemptId = postJson("/api/payments/verify/" + sessionId,
                Map.of("paid", true, "amount", total, "currency", "USD"), 201)
                .path("attempt_id").asLong();
        Map<String, Object> confirm = request.apply(Map.of("hotel", hotelPrice, "car", carPrice));
        confirm.put("payment_attempt_id", attemptId);

        JsonNode created = postJson("/api/packages/confirm", confirm, 201);
        assertEquals(0, total.compareTo(created.path("total").decimalValue()));
        assertEquals(3, created.path("bookings").size());
        assertEquals("requested", created.path("bookings").get(2).path("status").asText());
        long packageBooking = created.path("package_booking_id").asLong();
        assertEquals(Long.valueOf(packageBooking), jdbc.queryForObject(
                "SELECT booking_id FROM payment_attempts WHERE id = ?", Long.class, attemptId));
        assertEquals(Integer.valueOf(9), jdbc.queryForObject(
                "SELECT available_rooms FROM partner_listings WHERE id = ?", Integer.class, hotel));

        // Confirming again returns the same package without booking twice.
        JsonNode again = postJson("/api/packages/confirm", confirm, 200);
        assertTrue(again.path("already_confirmed").asBoolean());
        assertEquals(packageBooking, again.path("package_booking_id").asLong());
        assertEquals(Integer.valueOf(4), jdbc.queryForObject(
                "SELECT COUNT(*) FROM bookings WHERE user_id = ?", Integer.class, userId));
        assertEquals(Integer.valueOf(1), jdbc.queryForObject(
                "SELECT COUNT(*) FROM bookings WHERE user_id = ? AND type = 'visa' "
                        + "AND status = 'requested'", Integer.class, userId));

        // Cancelling the package cancels everything booked with it, once.
        for (int i = 0; i < 2; i++) {
            http.perform(delete("/api/bookings/" + packageBooking)
                            .header("Authorization", "Bearer " + token))
                    .andExpect(status().isOk());
        }
        assertEquals(Integer.valueOf(4), jdbc.queryForObject(
                "SELECT COUNT(*) FROM bookings WHERE user_id = ? AND status = 'cancelled'",
                Integer.class, userId));
        assertEquals(Integer.valueOf(10), jdbc.queryForObject(
                "SELECT available_rooms FROM partner_listings WHERE id = ?", Integer.class, hotel));
        assertEquals("2", jdbc.queryForObject(
                "SELECT attributes ->> 'available_vehicles' FROM partner_listings WHERE id = ?",
                String.class, car));
    }

    @Test
    void reviewsAreReadableByGuestsAndRateCars() throws Exception {
        long car = listing("car", "{\"available_vehicles\":2}");
        String item = "partner-" + car;
        long id = jdbc.queryForObject("""
                INSERT INTO user_reviews (user_id, item_id, item_type, rating, comment)
                VALUES (?, ?, 'car', 4, 'Clean car') RETURNING id
                """, Long.class, userId, item);
        JsonNode reviews = json.readTree(http.perform(get("/api/reviews").param("item_id", item))
                .andExpect(status().isOk()).andReturn().getResponse().getContentAsString())
                .path("reviews");
        assertEquals(1, reviews.size());
        assertEquals(Long.toString(id), reviews.get(0).path("id").asText());
        JsonNode cars = json.readTree(http.perform(get("/api/inventory/car"))
                .andExpect(status().isOk()).andReturn().getResponse().getContentAsString())
                .path("items");
        for (JsonNode found : cars) {
            if (found.path("id").asText().contains(Long.toString(car))) {
                assertEquals(4.0, found.path("rating").asDouble());
                return;
            }
        }
        org.junit.jupiter.api.Assertions.fail("The reviewed car is not listed");
    }

    @Test
    void anInvalidPickupTimeIsRefusedInsteadOfFailing() throws Exception {
        postJson("/api/transfers", Map.of(
                "provider_name", "Migration taxi", "vehicle_type", "sedan",
                "pickup_location", "Tripoli Airport", "dropoff_location", "Tripoli",
                "pickup_time", "tomorrow", "duration_minutes", 60, "price", 50), 422);
    }

    @Test
    void visaApplicationIsReviewedByAnAdminAndIssuesASimCode() throws Exception {
        java.time.LocalDate arrival = java.time.LocalDate.now().plusDays(15);
        Map<String, Object> body = new java.util.HashMap<>(Map.of(
                "full_name", "Maria Rossi", "nationality", "Italy",
                "date_of_birth", "1990-04-12", "passport_number", "YA1234567",
                "passport_expiry", arrival.plusYears(2).toString(),
                "email", "maria@example.com", "phone", "+39 333 123 4567",
                "arrival_date", arrival.toString(), "stay_days", 10));
        body.put("purpose", "tourism");
        JsonNode created = postJson("/api/visa/applications", body, 201).path("application");
        assertEquals("pending", created.path("status").asText());
        assertTrue(created.path("esim_activation_code").isNull());
        long id = created.path("id").asLong();
        assertEquals("YA1234567", created.path("passport_number").asText());
        assertEquals("1990-04-12", created.path("date_of_birth").asText());
        assertFalse(created.has("sealed_details"));
        String stored = jdbc.queryForObject(
                "SELECT v::text FROM visa_applications v WHERE id = ?", String.class,
                created.path("id").asLong());
        assertFalse(stored.contains("YA1234567") || stored.contains("1990-04-12")
                || stored.contains(created.path("full_name").asText()), stored);
        postJson("/api/visa/applications", body, 409);

        String stranger = tokenFor("customer");
        JsonNode strangerList = json.readTree(http.perform(get("/api/visa/applications")
                        .header("Authorization", "Bearer " + stranger))
                .andExpect(status().isOk()).andReturn().getResponse().getContentAsString());
        assertEquals(0, strangerList.path("applications").size());
        http.perform(post("/api/admin/visa-applications/" + id + "/approve")
                        .header("Authorization", "Bearer " + stranger))
                .andExpect(status().isForbidden());

        String admin = tokenFor("admin");
        JsonNode sent = call(post("/api/admin/visa-applications/" + id + "/submit-ministry"),
                admin, Map.of("ministry_reference", "MOI-901"), 200).path("application");
        assertEquals("submitted_to_ministry", sent.path("status").asText());
        assertEquals("MOI-901", sent.path("ministry_reference").asText());
        assertEquals("submitted_to_ministry", ownVisa().path("status").asText());
        postJson("/api/visa/applications", body, 409);
        JsonNode approved = json.readTree(http.perform(
                        post("/api/admin/visa-applications/" + id + "/approve")
                                .header("Authorization", "Bearer " + admin))
                .andExpect(status().isOk()).andReturn().getResponse().getContentAsString())
                .path("application");
        assertEquals("approved", approved.path("status").asText());
        assertTrue(approved.path("visa_number").asText().startsWith("LY-EV-"));
        assertTrue(approved.path("esim_activation_code").asText().startsWith("SIM-"));
        assertEquals(arrival.plusDays(10).toString(), approved.path("valid_until").asText());

        JsonNode mine = json.readTree(http.perform(get("/api/visa/applications")
                        .header("Authorization", "Bearer " + token))
                .andExpect(status().isOk()).andReturn().getResponse().getContentAsString());
        assertEquals(approved.path("esim_activation_code").asText(),
                mine.path("applications").get(0).path("esim_activation_code").asText());
        http.perform(post("/api/admin/visa-applications/" + id + "/reject")
                        .header("Authorization", "Bearer " + admin)
                        .contentType("application/json").content("{}"))
                .andExpect(status().isConflict());
    }

    @Test
    @Transactional
    void customersCannotIssueTheirOwnVisaThroughTheDatabase() {
        assumeRuntime(userId, "customer", null);
        org.springframework.dao.DataAccessException denied = org.junit.jupiter.api.Assertions
                .assertThrows(org.springframework.dao.DataAccessException.class, () ->
                        jdbc.update("""
                                INSERT INTO public.visa_applications
                                    (user_id, reference, full_name, nationality, date_of_birth,
                                     passport_number, passport_expiry, email, phone,
                                     arrival_date, stay_days, purpose, status, visa_number,
                                     valid_from, valid_until, esim_activation_code)
                                VALUES (?, 'LYV-SELF0001', 'Self Approved', 'Italy',
                                        '1990-01-01', 'AB12345', '2040-01-01', 'a@b.co',
                                        '+391234567', CURRENT_DATE + 5, 5, 'tourism',
                                        'approved', 'LY-EV-FAKE', CURRENT_DATE + 5,
                                        CURRENT_DATE + 10, 'SIM-FAKE')
                                """, userId));
        assertNotNull(denied);
    }

    private String partnerToken(long partnerId) {
        String partner = tokenFor("partner");
        jdbc.update("""
                UPDATE users SET partner_id = ? WHERE id =
                    (SELECT user_id FROM api_tokens WHERE token_hash = ?)
                """, partnerId, TokenAuthFilter.sha256(partner));
        return partner;
    }

    /** Calls the API as the owner of the token and returns the answer's JSON. */
    private JsonNode call(org.springframework.test.web.servlet.request.MockHttpServletRequestBuilder call,
                          String as, Object body, int expected) throws Exception {
        if (body != null) {
            call.contentType("application/json").content(json.writeValueAsString(body));
        }
        var response = http.perform(call.header("Authorization", "Bearer " + as))
                .andExpect(status().is(expected)).andReturn().getResponse();
        if (response.getErrorMessage() != null) {
            return json.createObjectNode().put("message", response.getErrorMessage());
        }
        return json.readTree(response.getContentAsString(java.nio.charset.StandardCharsets.UTF_8));
    }

    private Map<String, Object> readyTrip(Object originalPrice) {
        Map<String, Object> offer = new java.util.HashMap<>(Map.of(
                "title", "Ghadames weekend", "title_ar", "عطلة غدامس", "location", "Ghadames",
                "country", "Libya", "description", "Old town", "hotel_price_per_night", 100,
                "duration_nights", 2, "rating", 0, "review_count", 0,
                "price_per_person", 0));
        offer.put("flight_price_per_person", 0);
        offer.put("original_price_per_person", originalPrice);
        return offer;
    }

    @Test
    void aDiscountedTripIsAnnouncedAndRequestedWithoutAPassport() throws Exception {
        String admin = tokenFor("admin");
        assertEquals("OFFER_DISCOUNT_INVALID", call(post("/api/admin/offers"), admin,
                readyTrip(200), 422).path("message").asText());
        String offer = call(post("/api/admin/offers"), admin, readyTrip(250), 200)
                .path("offer").path("id").asText();
        JsonNode shown = null;
        for (JsonNode each : call(get("/api/offers"), token, null, 200).path("offers")) {
            if (offer.equals(each.path("id").asText())) shown = each;
        }
        assertNotNull(shown);
        assertEquals(200, shown.path("total_price_per_person").asInt());
        assertEquals(250, shown.path("original_price_per_person").asInt());

        call(post("/api/admin/announcements"), admin,
                Map.of("title", "x", "target", "offer", "offer_id", "missing"), 422);
        call(post("/api/admin/announcements"), admin,
                Map.of("title_ar", "خصم", "target", "offer", "offer_id", offer), 201);
        JsonNode board = call(get("/api/announcements"), token, null, 200).path("announcements");
        assertEquals(offer, board.get(0).path("offer_id").asText());

        Map<String, Object> wanted = Map.of("offer_id", offer, "travelers", 2,
                "phone", "+218 91 1234567", "note", "نافذة",
                "start_date", java.time.LocalDate.now().plusDays(9).toString());
        long id = call(post("/api/trip-requests"), token, wanted, 201).path("id").asLong();
        assertEquals("TRIP_REQUEST_PENDING", call(post("/api/trip-requests"), token, wanted, 409)
                .path("message").asText());
        call(get("/api/admin/trip-requests"), token, null, 403);
        call(post("/api/admin/trip-requests/" + id + "/approve"), token, null, 403);
        assertEquals(0, call(get("/api/trip-requests"), tokenFor("customer"), null, 200)
                .path("requests").size());

        assertEquals(1, call(get("/api/admin/requests/pending"), admin, null, 200)
                .path("trips").asInt());
        JsonNode seen = call(get("/api/admin/trip-requests"), admin, null, 200)
                .path("requests").get(0);
        assertEquals("none", seen.path("passport_status").asText());
        assertEquals(200, seen.path("price_per_person").asInt());
        call(post("/api/admin/trip-requests/" + id + "/approve"), admin, null, 200);
        assertEquals("REQUEST_ALREADY_REVIEWED",
                call(post("/api/admin/trip-requests/" + id + "/reject"), admin, Map.of(), 409)
                        .path("message").asText());
        assertEquals("approved", call(get("/api/trip-requests"), token, null, 200)
                .path("requests").get(0).path("status").asText());
        assertTrue(call(get("/api/notifications"), token, null, 200).toString()
                .contains("عطلة غدامس"));

        long second = call(post("/api/trip-requests"), token, wanted, 201).path("id").asLong();
        call(post("/api/admin/trip-requests/" + second + "/reject"), admin,
                Map.of("note", "لا مقاعد"), 200);
        assertEquals("لا مقاعد", call(get("/api/trip-requests"), token, null, 200)
                .path("requests").get(0).path("review_note").asText());

        // A deleted offer takes its announcement off the board.
        call(delete("/api/admin/offers/" + offer), admin, null, 200);
        assertEquals(0, call(get("/api/announcements"), token, null, 200)
                .path("announcements").size());
        call(post("/api/trip-requests"), token, wanted, 404);
        jdbc.update("DELETE FROM announcements");
    }

    @Test
    void anAddedPassportIsRejectedWithAReasonAndSentAgain() throws Exception {
        byte[] png = {(byte) 0x89, 'P', 'N', 'G', '\r', '\n', 0x1a, '\n', 1, 2, 3, 4};
        java.util.function.Function<byte[], org.springframework.test.web.servlet.request
                .MockHttpServletRequestBuilder> form = photo -> {
            var request = multipart("/api/passport-requests");
            if (photo != null) {
                request.file(new org.springframework.mock.web.MockMultipartFile(
                        "photo", "p.png", "image/png", photo));
            }
            // Already expired: that is for the administrator to notice.
            return request.param("full_name", "سالم").param("nationality", "Libya")
                    .param("passport_number", "AB12").param("date_of_birth", "1990-04-12")
                    .param("passport_expiry", "2020-01-01");
        };
        call(form.apply("<svg/>".getBytes()), token, null, 422);
        long id = call(form.apply(png), token, null, 201).path("id").asLong();
        assertEquals("PASSPORT_REQUEST_PENDING", call(form.apply(null), token, null, 409)
                .path("message").asText());
        // The database never holds the passport in readable form.
        Map<String, Object> stored = jdbc.queryForMap(
                "SELECT * FROM passport_requests WHERE id = ?", id);
        for (String column : java.util.List.of("full_name", "nationality", "passport_number",
                "date_of_birth", "passport_expiry", "photo")) {
            assertNull(stored.get(column), column);
        }
        assertNotNull(stored.get("sealed_details"));
        assertNotNull(stored.get("sealed_photo"));
        String path = "/api/admin/passport-requests/" + id;
        call(get(path + "/photo"), token, null, 403);

        String admin = tokenFor("admin");
        http.perform(get(path + "/photo").header("Authorization", "Bearer " + admin))
                .andExpect(status().isOk()).andExpect(content().bytes(png))
                .andExpect(header().string("Cache-Control", "no-store"));
        jdbc.update("UPDATE users SET phone = '+218912345678' WHERE id = ?", userId);
        JsonNode listed = passportRequest(admin, id);
        assertEquals("+218912345678", listed.path("customer_phone").asText());
        assertEquals("سالم", listed.path("full_name").asText());
        assertEquals("AB12", listed.path("passport_number").asText());
        assertEquals("2020-01-01", listed.path("passport_expiry").asText());
        assertTrue(listed.path("has_photo").asBoolean());
        assertFalse(listed.has("sealed_details"));
        assertEquals("REVIEW_REASON_REQUIRED",
                call(post(path + "/reject"), admin, Map.of("note", " "), 422)
                        .path("message").asText());
        call(post(path + "/reject"), admin, Map.of("note", "الجواز منتهي"), 200);
        call(get(path + "/photo"), admin, null, 404);
        assertNull(jdbc.queryForMap("SELECT sealed_photo FROM passport_requests WHERE id = ?", id)
                .get("sealed_photo"));
        JsonNode mine = call(get("/api/passport-requests"), token, null, 200)
                .path("requests").get(0);
        assertEquals("rejected", mine.path("status").asText());
        assertEquals("الجواز منتهي", mine.path("review_note").asText());
        assertTrue(call(get("/api/notifications"), token, null, 200).toString()
                .contains("الجواز منتهي"));

        long again = call(form.apply(null), token, null, 201).path("id").asLong();
        call(post("/api/admin/passport-requests/" + again + "/approve"), admin, null, 200);
        assertEquals("approved", call(get("/api/passport-requests"), token, null, 200)
                .path("requests").get(0).path("status").asText());
    }

    /** Travelers and profiles written before the seal named its key. */
    @Test
    void passportsSealedWithoutAKeyNameAreReadAndMovedToTheCurrentKey() throws Exception {
        var replaced = new PassportDataEncryptionService(REPLACED_KEY, "");
        var travelers = PassportDataEncryptionService.parts(replaced.seal(userId,
                "booking-passengers", "[{\"passport_number\":\"EARLY1234\"}]".getBytes()));
        var base64 = java.util.Base64.getEncoder();
        long trip = jdbc.queryForObject("""
                INSERT INTO trips (user_id, title, destination, details)
                VALUES (?, 'Early flight', 'Tripoli', ?::jsonb) RETURNING id
                """, Long.class, userId, json.writeValueAsString(Map.of(
                "other", "preserved", "passengers_encrypted", Map.of(
                        "algorithm", "RSA-OAEP-SHA256+A256GCM",
                        "wrapped_key", base64.encodeToString(travelers.wrappedKey()),
                        "nonce", base64.encodeToString(travelers.nonce()),
                        "ciphertext", base64.encodeToString(travelers.ciphertext())))));
        var profile = PassportDataEncryptionService.parts(replaced.seal(userId, "profile",
                "{\"passport_number\":\"EARLY1234\"}".getBytes()));
        var image = PassportDataEncryptionService.parts(
                replaced.seal(userId, "profile-image", new byte[] {1, 2, 3}));
        jdbc.update("""
                INSERT INTO user_passport_profiles (user_id, profile_key_envelope, profile_nonce,
                    profile_ciphertext, image_key_envelope, image_nonce, image_ciphertext,
                    passport_image_content_type)
                VALUES (?, ?, ?, ?, ?, ?, ?, 'image/png')
                """, userId, profile.wrappedKey(), profile.nonce(), profile.ciphertext(),
                image.wrappedKey(), image.nonce(), image.ciphertext());

        String admin = tokenFor("admin");
        for (int round = 0; round < 2; round++) {
            assertEquals("EARLY1234", call(get("/api/admin/trips/" + trip + "/passengers"),
                    admin, null, 200).path("passengers").get(0).path("passport_number").asText());
            JsonNode own = call(get("/api/profile/passport"), token, null, 200);
            assertEquals("EARLY1234", own.path("passport_number").asText());
            assertTrue(own.path("has_image").asBoolean());
            http.perform(get("/api/profile/passport/image")
                            .header("Authorization", "Bearer " + token))
                    .andExpect(status().isOk()).andExpect(content().bytes(new byte[] {1, 2, 3}));
            if (round == 0) {
                assertEquals(0, call(post("/api/admin/passport-data/reseal"), admin, null, 200)
                        .path("remaining").asInt());
            }
        }
        // The replaced key opens nothing any more, so it can be removed.
        JsonNode details = json.readTree(jdbc.queryForObject(
                "SELECT details::text FROM trips WHERE id = ?", String.class, trip));
        assertFalse(details.has("passengers_encrypted"));
        assertEquals("preserved", details.path("other").asText());
        Map<String, Object> moved = jdbc.queryForMap(
                "SELECT * FROM user_passport_profiles WHERE user_id = ?", userId);
        assertEquals(details.path("passengers_sealed").path("key_id").asText(),
                moved.get("key_id"));
        for (String part : java.util.List.of("profile", "image")) {
            org.junit.jupiter.api.Assertions.assertThrows(
                    org.springframework.web.server.ResponseStatusException.class,
                    () -> replaced.fromParts((byte[]) moved.get(part + "_key_envelope"),
                            (byte[]) moved.get(part + "_nonce"),
                            (byte[]) moved.get(part + "_ciphertext")));
        }
    }

    /** Saving new details keeps the earlier photo, which may still need the replaced key. */
    @Test
    void aPassportPhotoKeptFromAReplacedKeyIsStillMovedLater() throws Exception {
        var replaced = new PassportDataEncryptionService(REPLACED_KEY, "");
        var old = PassportDataEncryptionService.parts(
                replaced.seal(userId, "profile", "{}".getBytes()));
        var image = PassportDataEncryptionService.parts(
                replaced.seal(userId, "profile-image", new byte[] {1, 2, 3}));
        jdbc.update("""
                INSERT INTO user_passport_profiles (user_id, key_id, profile_key_envelope,
                    profile_nonce, profile_ciphertext, image_key_envelope, image_nonce,
                    image_ciphertext, passport_image_content_type)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?, 'image/png')
                """, userId, replaced.currentKeyId(), old.wrappedKey(), old.nonce(),
                old.ciphertext(), image.wrappedKey(), image.nonce(), image.ciphertext());
        http.perform(multipart("/api/profile/passport")
                        .param("full_name", "New Name").param("date_of_birth", "1990-04-15")
                        .param("gender", "F").param("nationality", "Libyan")
                        .param("passport_number", "NEW12345")
                        .param("passport_issuing_country", "LY")
                        .param("passport_expiry", "2040-04-15")
                        .with(request -> {
                            request.setMethod("PUT");
                            return request;
                        })
                        .header("Authorization", "Bearer " + token))
                .andExpect(status().isOk()).andExpect(jsonPath("$.has_image").value(true));
        call(post("/api/admin/passport-data/reseal"), tokenFor("admin"), null, 200);
        Map<String, Object> moved = jdbc.queryForMap(
                "SELECT * FROM user_passport_profiles WHERE user_id = ?", userId);
        org.junit.jupiter.api.Assertions.assertThrows(
                org.springframework.web.server.ResponseStatusException.class,
                () -> replaced.fromParts((byte[]) moved.get("image_key_envelope"),
                        (byte[]) moved.get("image_nonce"), (byte[]) moved.get("image_ciphertext")));
    }

    private JsonNode inbox() throws Exception {
        return call(get("/api/notifications"), token, null, 200).path("notifications");
    }

    @Test
    void theCustomerIsToldWhatWasDecidedAboutTheVisa() throws Exception {
        String admin = tokenFor("admin");
        long refused = visaApplication("YA7654321");
        assertEquals(0, inbox().size());
        call(post("/api/admin/visa-applications/" + refused + "/reject"), admin,
                Map.of("note", "صورة الجواز غير واضحة"), 200);
        JsonNode told = inbox().get(0);
        assertEquals("cancel", told.path("kind").asText());
        assertEquals("لم تُقبل تأشيرتك", told.path("title_ar").asText());
        assertTrue(told.path("body_ar").asText().endsWith("السبب: صورة الجواز غير واضحة"));
        assertTrue(told.path("body_en").asText().endsWith("Reason: صورة الجواز غير واضحة"));

        long accepted = visaApplication("YA7654321");
        call(post("/api/admin/visa-applications/" + accepted + "/submit-ministry"),
                admin, Map.of(), 200);
        assertEquals(1, inbox().size());
        call(post("/api/admin/visa-applications/" + accepted + "/approve"), admin, null, 200);
        assertEquals(2, inbox().size());
        told = inbox().get(0);
        assertEquals("booking", told.path("kind").asText());
        assertEquals("تمت الموافقة على تأشيرتك", told.path("title_ar").asText());
        assertEquals("Visa approved", told.path("title_en").asText());
        assertEquals("visa", told.path("target_type").asText());

        // Without a reason nothing is left open at the end.
        long again = visaApplication("YA7654321");
        call(post("/api/admin/visa-applications/" + again + "/reject"), admin, Map.of(), 200);
        assertEquals("لم يُقبل طلب تأشيرتك.", inbox().get(0).path("body_ar").asText());
    }

    private long flight(long owner, String status, int hours) {
        return jdbc.queryForObject("""
                INSERT INTO trips (user_id, title, destination, origin_city, destination_city,
                    departure_date, status)
                VALUES (?, 'Flight', 'Sebha', 'Tripoli', 'Sebha',
                    NOW() + make_interval(hours => ?), ?) RETURNING id
                """, Long.class, owner, hours, status);
    }

    @Test
    void aFlightWithinThreeDaysIsRemindedOfOnce() throws Exception {
        long stranger = jdbc.queryForObject("""
                INSERT INTO users (name, email, password)
                VALUES ('Another traveler', ?, 'unused-test-hash') RETURNING id
                """, Long.class, UUID.randomUUID() + "@example.invalid");
        flight(stranger, "upcoming", 24);
        flight(userId, "upcoming", 24 * 4);
        flight(userId, "upcoming", -2);
        flight(userId, "cancelled", 24);
        assertEquals(0, inbox().size());

        long soon = flight(userId, "upcoming", 24 * 2);
        JsonNode reminder = inbox().get(0);
        assertEquals("reminder", reminder.path("kind").asText());
        assertEquals("trip", reminder.path("target_type").asText());
        assertEquals(soon, reminder.path("target_id").asLong());
        // The day as the app shows it.
        String day = java.time.format.DateTimeFormatter.ofPattern("d/M/uuuu")
                .withZone(java.time.ZoneOffset.UTC).format(jdbc.queryForObject(
                        "SELECT departure_date FROM trips WHERE id = ?", Timestamp.class, soon)
                        .toInstant());
        assertEquals("رحلتك من Tripoli إلى Sebha يوم " + day + ".",
                reminder.path("body_ar").asText());
        assertTrue(reminder.path("body_en").asText().startsWith("Your flight from Tripoli to Sebha"));

        http.perform(put("/api/notifications/read-all").header("Authorization", "Bearer " + token))
                .andExpect(status().isOk());
        assertEquals(1, inbox().size());
        assertTrue(inbox().get(0).path("is_read").asBoolean());
    }

    @Test
    void tripRemindersCanBeTurnedOff() throws Exception {
        call(put("/api/settings"), token, Map.of("notif_trip", false), 200);
        flight(userId, "upcoming", 24);
        assertEquals(0, inbox().size());
        call(put("/api/settings"), token, Map.of("notif_trip", true), 200);
        assertEquals(1, inbox().size());
    }

    private void toldBefore(String event) {
        jdbc.update("""
                INSERT INTO user_notifications
                    (user_id, event_key, kind, title_en, title_ar, body_en, body_ar)
                VALUES (?, ?, 'booking', 'Title', 'عنوان', 'Body', 'نص')
                """, userId, event);
    }

    @Test
    void aNotificationSaysWhichPageItIsAbout() throws Exception {
        for (var page : Map.of("visa-3", "visa", "passport-4", "passport",
                "trip-request-5", "trip_request", "trip-request-paid-5", "trip_request").entrySet()) {
            toldBefore(page.getKey());
            assertEquals(page.getValue(), inbox().get(0).path("target_type").asText());
        }
        toldBefore("something-else");
        assertTrue(inbox().get(0).path("target_type").isNull());
        assertTrue(inbox().get(0).path("offer_id").isNull());
    }

    private long stay(String type, String title, String details) {
        return jdbc.queryForObject("""
                INSERT INTO bookings (user_id, type, status, title, details)
                VALUES (?, ?, 'confirmed', ?, CAST(? AS jsonb)) RETURNING id
                """, Long.class, userId, type, title, details);
    }

    @Test
    void whatTheCustomerCancelsIsKeptInTheInboxOnce() throws Exception {
        long flight = flight(userId, "upcoming", 24 * 9);
        for (int time = 0; time < 2; time++) {
            call(delete("/api/trips/" + flight), token, null, 200);
            assertEquals(1, inbox().size());
        }
        JsonNode told = inbox().get(0);
        assertEquals("cancel", told.path("kind").asText());
        assertEquals("أُلغيت رحلتك", told.path("title_ar").asText());
        assertEquals("أُلغيت رحلتك من Tripoli إلى Sebha. يُراجَع الآن أي مبلغ مسترد مستحق.",
                told.path("body_ar").asText());
        assertEquals("Your flight from Tripoli to Sebha was cancelled."
                + " Any refund due is being reviewed.", told.path("body_en").asText());
        assertEquals("trip", told.path("target_type").asText());
        assertEquals(flight, told.path("target_id").asLong());

        long hotel = stay("hotel", "فندق الواحة", "{}");
        for (int time = 0; time < 2; time++) {
            call(delete("/api/bookings/" + hotel), token, null, 200);
            assertEquals(2, inbox().size());
        }
        told = inbox().get(0);
        assertEquals("cancel", told.path("kind").asText());
        assertEquals("أُلغي حجزك", told.path("title_ar").asText());
        assertEquals("أُلغي حجز «فندق الواحة».", told.path("body_ar").asText());
        assertEquals("Your booking \"فندق الواحة\" was cancelled.", told.path("body_en").asText());
        assertEquals("booking", told.path("target_type").asText());
        assertEquals(hotel, told.path("target_id").asLong());

        // A flight without an origin, and a booking without a name.
        long unnamed = flight(userId, "upcoming", 24 * 9);
        jdbc.update("UPDATE trips SET origin_city = NULL, origin_code = NULL WHERE id = ?", unnamed);
        call(delete("/api/trips/" + unnamed), token, null, 200);
        assertEquals("أُلغيت رحلتك إلى Sebha. يُراجَع الآن أي مبلغ مسترد مستحق.",
                inbox().get(0).path("body_ar").asText());
        call(delete("/api/bookings/" + stay("car", null, null)), token, null, 200);
        assertEquals("أُلغي حجزك.", inbox().get(0).path("body_ar").asText());
        assertEquals("Your booking was cancelled.", inbox().get(0).path("body_en").asText());
    }

    @Test
    void aCancelledPackageIsToldAsOne() throws Exception {
        long flight = flight(userId, "upcoming", 24 * 9);
        long hotel = stay("hotel", "فندق الواحة", "{}");
        long trip = stay("package", "عطلة غدامس", "{\"items\": [{\"trip_id\": " + flight
                + "}, {\"booking_id\": " + hotel + "}]}");
        call(delete("/api/bookings/" + trip), token, null, 200);
        assertEquals("cancelled", jdbc.queryForObject(
                "SELECT status FROM trips WHERE id = ?", String.class, flight));
        assertEquals("cancelled", jdbc.queryForObject(
                "SELECT status FROM bookings WHERE id = ?", String.class, hotel));
        assertEquals(1, inbox().size());
        assertEquals("أُلغي حجز «عطلة غدامس».", inbox().get(0).path("body_ar").asText());
    }

    /** A phone of {@code owner}, as the app registers it. */
    private String phone(String owner) throws Exception {
        String phone = "phone-" + UUID.randomUUID();
        call(post("/api/users/fcm-token"), owner,
                Map.of("token", phone, "platform", "android"), 200);
        return phone;
    }

    private static List<JsonNode> shownOn(String phone, FakeFirebase firebase) {
        return firebase.messages.stream()
                .filter(message -> phone.equals(message.path("token").asText())).toList();
    }

    @Test
    void aDecisionIsShownOnThePhonesOfTheCustomer() throws Exception {
        String admin = tokenFor("admin");
        String phone = phone(token);
        String tablet = phone(token);
        String stranger = phone(tokenFor("customer"));
        try (FakeFirebase firebase = new FakeFirebase()) {
            phoneMessages.setFirebase(firebase.client());
            long refused = visaApplication("YA7654321");
            call(post("/api/admin/visa-applications/" + refused + "/reject"), admin, Map.of(), 200);
            for (String each : List.of(phone, tablet)) {
                JsonNode shown = shownOn(each, firebase).getFirst();
                assertEquals("لم تُقبل تأشيرتك", shown.at("/notification/title").asText());
                assertEquals("لم يُقبل طلب تأشيرتك.", shown.at("/notification/body").asText());
                assertEquals("visa", shown.at("/data/target_type").asText());
                assertEquals(inbox().get(0).path("id").asText(), shown.at("/data/id").asText());
                assertTrue(shown.at("/data/offer_id").isMissingNode());
            }
            assertEquals(List.of(), shownOn(stranger, firebase));

            call(put("/api/settings"), token, Map.of("locale", "en"), 200);
            long accepted = visaApplication("YA7654321");
            call(post("/api/admin/visa-applications/" + accepted + "/approve"), admin, null, 200);
            assertEquals("Visa approved",
                    shownOn(phone, firebase).get(1).at("/notification/title").asText());

            // What the customer does on one phone is shown on it and on the others.
            long hotel = stay("hotel", "فندق الواحة", "{}");
            for (int time = 0; time < 2; time++) {
                call(delete("/api/bookings/" + hotel), token, null, 200);
            }
            assertEquals(3, shownOn(tablet, firebase).size());
            assertEquals("booking",
                    shownOn(tablet, firebase).get(2).at("/data/target_type").asText());

            // A phone that signed out gets nothing.
            call(delete("/api/users/fcm-token"), token, Map.of("token", tablet), 204);
            call(delete("/api/trips/" + flight(userId, "upcoming", 24 * 9)), token, null, 200);
            assertEquals(4, shownOn(phone, firebase).size());
            assertEquals(3, shownOn(tablet, firebase).size());
        } finally {
            phoneMessages.setFirebase(new FirebaseClient("", ""));
        }
    }

    @Test
    void aPhoneThatRemovedTheAppIsForgotten() throws Exception {
        String admin = tokenFor("admin");
        String old = phone(token);
        String phone = phone(token);
        try (FakeFirebase firebase = new FakeFirebase()) {
            phoneMessages.setFirebase(firebase.client());
            firebase.gone.add(old);
            call(post("/api/admin/visa-applications/" + visaApplication("YA7654321") + "/reject"),
                    admin, Map.of(), 200);
            assertEquals(1, shownOn(phone, firebase).size());
            assertEquals(List.of(phone), jdbc.queryForList(
                    "SELECT token FROM user_push_tokens WHERE user_id = ?", String.class, userId));

            // Firebase being out of reach costs neither the decision nor the phone.
            firebase.close();
            call(post("/api/admin/visa-applications/" + visaApplication("YA7654321") + "/approve"),
                    admin, null, 200);
            assertEquals(2, inbox().size());
            assertEquals(1, jdbc.queryForObject("SELECT COUNT(*) FROM user_push_tokens"
                    + " WHERE user_id = ?", Integer.class, userId));
        } finally {
            phoneMessages.setFirebase(new FirebaseClient("", ""));
        }
    }

    /** An account cannot make the server send without an end. */
    @Test
    void onlyThePhonesSeenLastAreAsked() throws Exception {
        for (int phone = 0; phone < 12; phone++) {
            jdbc.update("""
                    INSERT INTO user_push_tokens (token, user_id, platform, last_seen_at)
                    VALUES (?, ?, 'android', NOW() - make_interval(hours => ?))
                    """, userId + "-phone-" + phone, userId, phone);
        }
        try (FakeFirebase firebase = new FakeFirebase()) {
            phoneMessages.setFirebase(firebase.client());
            customerInbox.tell(userId, "passport-1", "booking", "Title", "عنوان", "Body", "نص");
            assertEquals(java.util.stream.IntStream.range(0, 10)
                    .mapToObj(phone -> userId + "-phone-" + phone).toList(),
                    firebase.messages.stream().map(each -> each.path("token").asText()).toList());
        } finally {
            phoneMessages.setFirebase(new FirebaseClient("", ""));
        }
    }

    @Test
    void onlyWhatIsSavedIsShownOnPhones() throws Exception {
        String phone = phone(token);
        var inOne = new org.springframework.transaction.support.TransactionTemplate(transactions);
        try (FakeFirebase firebase = new FakeFirebase()) {
            phoneMessages.setFirebase(firebase.client());
            for (boolean undone : List.of(true, false)) {
                inOne.executeWithoutResult(work -> {
                    customerInbox.tell(userId, "passport-1", "booking", "Title", "عنوان", "Body", "نص");
                    assertEquals(List.of(), shownOn(phone, firebase));
                    if (undone) work.setRollbackOnly();
                });
            }
            assertEquals(1, shownOn(phone, firebase).size());
        } finally {
            phoneMessages.setFirebase(new FirebaseClient("", ""));
        }
    }

    @Test
    void aNewRequestIsShownOnThePhonesOfTheAdministrators() throws Exception {
        String admin = phone(tokenFor("admin"));
        String partner = phone(tokenFor("partner"));
        String phone = phone(token);
        String offer = onePriceOffer();
        try (FakeFirebase firebase = new FakeFirebase()) {
            phoneMessages.setFirebase(firebase.client());
            Map<String, Object> trip = Map.of("offer_id", offer, "travelers", 2,
                    "phone", "0911234567",
                    "start_date", java.time.LocalDate.now().plusDays(9).toString());
            call(post("/api/trip-requests"), token, trip, 201);
            // Refused: the first one still waits.
            call(post("/api/trip-requests"), token, trip, 409);
            visaApplication("YA7654321");
            http.perform(multipart("/api/passport-requests")
                            .param("full_name", "Salma Ali").param("nationality", "Libyan")
                            .param("passport_number", "AB123456")
                            .param("date_of_birth", "1990-04-15")
                            .param("passport_expiry", "2040-04-15")
                            .header("Authorization", "Bearer " + token))
                    .andExpect(status().isCreated());
            List<JsonNode> shown = shownOn(admin, firebase);
            assertEquals(List.of("وصل طلب رحلة ينتظر قرارك.", "وصل طلب تأشيرة ينتظر قرارك.",
                    "وصل جواز سفر ينتظر قرارك."), shown.stream()
                    .map(message -> message.at("/notification/body").asText()).toList());
            for (JsonNode each : shown) {
                assertEquals("طلب جديد", each.at("/notification/title").asText());
                // The lock screen must not name the customer.
                assertFalse(each.toString().contains("Salma"));
            }
            assertEquals(List.of(), shownOn(partner, firebase));
            assertEquals(List.of(), shownOn(phone, firebase));
        } finally {
            phoneMessages.setFirebase(new FirebaseClient("", ""));
            jdbc.update("UPDATE offers SET is_active = FALSE WHERE id = ?", offer);
            // Other tests count what waits.
            for (String table : List.of(
                    "trip_requests", "passport_requests", "visa_applications")) {
                jdbc.update("DELETE FROM " + table + " WHERE user_id = ?", userId);
            }
        }
    }

    @Test
    void newsReachesPhonesWhileTheAppIsClosed() throws Exception {
        java.time.LocalTime noon = java.time.LocalTime.NOON;
        String phone = phone(token);
        try (FakeFirebase firebase = new FakeFirebase()) {
            phoneMessages.setFirebase(firebase.client());
            long soon = flight(userId, "upcoming", 24 * 2);
            // Nobody is woken up at night.
            phoneNews.tellWhatIsNew(java.time.LocalTime.of(8, 59));
            phoneNews.tellWhatIsNew(java.time.LocalTime.of(21, 0));
            assertEquals(List.of(), shownOn(phone, firebase));
            for (int time = 0; time < 2; time++) phoneNews.tellWhatIsNew(noon);
            assertEquals(1, shownOn(phone, firebase).size());
            assertEquals("رحلة قريبة",
                    shownOn(phone, firebase).getFirst().at("/notification/title").asText());
            assertEquals(soon, inbox().get(0).path("target_id").asLong());

            // What was read in the app first is not repeated by the phone.
            flight(userId, "upcoming", 24);
            assertEquals(2, inbox().size());
            phoneNews.tellWhatIsNew(noon);
            assertEquals(1, shownOn(phone, firebase).size());

            call(put("/api/settings"), token, Map.of("notif_trip", false), 200);
            flight(userId, "upcoming", 24);
            phoneNews.tellWhatIsNew(noon);
            assertEquals(1, shownOn(phone, firebase).size());
        } finally {
            phoneMessages.setFirebase(new FirebaseClient("", ""));
        }
    }

    @Test
    void aNewOfferIsShownOnPhonesAtOnce() throws Exception {
        String admin = tokenFor("admin");
        String phone = phone(token);
        String quietToken = tokenFor("customer");
        String quiet = phone(quietToken);
        call(put("/api/settings"), quietToken, Map.of("notif_promo", false), 200);
        String offer = null;
        try (FakeFirebase firebase = new FakeFirebase()) {
            phoneMessages.setFirebase(firebase.client());
            offer = call(post("/api/admin/offers"), admin, readyTrip(null), 200)
                    .path("offer").path("id").asText();
            String added = offer;
            JsonNode shown = shownOn(phone, firebase).stream()
                    .filter(message -> added.equals(message.at("/data/offer_id").asText()))
                    .findFirst().orElseThrow();
            assertEquals("أُضيف عرض «عطلة غدامس».", shown.at("/notification/body").asText());
            assertEquals("offer", shown.at("/data/target_type").asText());
            assertEquals(List.of(), shownOn(quiet, firebase));
        } finally {
            phoneMessages.setFirebase(new FirebaseClient("", ""));
            jdbc.update("UPDATE offers SET is_active = FALSE WHERE id = ?", offer);
        }
    }

    @Test
    void aNewOfferIsToldToTheCustomersWhoWantToKnow() throws Exception {
        String admin = tokenFor("admin");
        // Came with the server, not from the administrator.
        String stored = onePriceOffer();
        assertEquals(0, inbox().size());
        String offer = call(post("/api/admin/offers"), admin, readyTrip(null), 200)
                .path("offer").path("id").asText();
        String older = call(post("/api/admin/offers"), admin, readyTrip(null), 200)
                .path("offer").path("id").asText();
        jdbc.update("UPDATE offers SET created_at = NOW() - INTERVAL '8 days' WHERE id = ?", older);
        jdbc.update("UPDATE users SET created_at = NOW() - INTERVAL '1 year' WHERE id = ?", userId);
        try {
            call(put("/api/settings"), token, Map.of("notif_promo", false), 200);
            assertEquals(0, inbox().size());
            call(put("/api/settings"), token, Map.of("notif_promo", true), 200);
            JsonNode told = ownOffer(offer);
            assertEquals("promo", told.path("kind").asText());
            assertEquals("عرض جديد", told.path("title_ar").asText());
            assertEquals("New offer", told.path("title_en").asText());
            assertEquals("أُضيف عرض «عطلة غدامس».", told.path("body_ar").asText());
            assertEquals("offer", told.path("target_type").asText());
            assertFalse(told.path("is_read").asBoolean());

            http.perform(put("/api/notifications/read-all").header("Authorization", "Bearer " + token))
                    .andExpect(status().isOk());
            call(put("/api/admin/offers/" + offer), admin, readyTrip(null), 200);
            assertTrue(ownOffer(offer).path("is_read").asBoolean());
            for (JsonNode each : inbox()) {
                assertFalse(List.of(stored, older).contains(each.path("offer_id").asText()));
            }

            // Who joins later finds it among the offers.
            jdbc.update("DELETE FROM user_notifications WHERE user_id = ?", userId);
            jdbc.update("UPDATE users SET created_at = NOW() + INTERVAL '1 minute' WHERE id = ?", userId);
            assertEquals(0, inbox().size());
            // An offer that is gone is not told.
            jdbc.update("UPDATE users SET created_at = NOW() - INTERVAL '1 year' WHERE id = ?", userId);
            call(delete("/api/admin/offers/" + offer), admin, null, 200);
            for (JsonNode each : inbox()) assertFalse(offer.equals(each.path("offer_id").asText()));
        } finally {
            jdbc.update("UPDATE offers SET is_active = FALSE WHERE id IN (?, ?, ?)",
                    stored, offer, older);
        }
    }

    private JsonNode ownOffer(String id) throws Exception {
        List<JsonNode> found = new java.util.ArrayList<>();
        for (JsonNode each : inbox()) if (id.equals(each.path("offer_id").asText())) found.add(each);
        assertEquals(1, found.size());
        return found.getFirst();
    }

    private long visaApplication(String passport) throws Exception {
        java.time.LocalDate arrival = java.time.LocalDate.now().plusDays(15);
        return postJson("/api/visa/applications", Map.of(
                "full_name", "Maria Rossi", "nationality", "Italy",
                "date_of_birth", "1990-04-12", "passport_number", passport,
                "passport_expiry", arrival.plusYears(2).toString(),
                "email", "maria@example.com", "phone", "+39 333 123 4567",
                "arrival_date", arrival.toString(), "stay_days", 10), 201)
                .path("application").path("id").asLong();
    }

    private org.springframework.test.web.servlet.ResultActions approve(
            String admin, long id, String name, String type, byte[] content) throws Exception {
        return http.perform(multipart("/api/admin/visa-applications/" + id + "/approve")
                .file(new org.springframework.mock.web.MockMultipartFile(
                        "document", name, type, content))
                .header("Authorization", "Bearer " + admin));
    }

    private org.springframework.test.web.servlet.ResultActions document(
            String bearer, String url) throws Exception {
        return http.perform(get("/api" + url).header("Authorization", "Bearer " + bearer));
    }

    @Test
    void theVisaApprovalDocumentIsSealedAndOnlyItsOwnerAndAdministratorsOpenIt() throws Exception {
        byte[] pdf = "%PDF-1.7 approval of YA1234567".getBytes();
        long id = visaApplication("YA1234567");
        String admin = tokenFor("admin");
        String ownUrl = "/visa/applications/" + id + "/document";
        document(token, ownUrl).andExpect(status().isNotFound());
        // The content decides, not the name or the type the browser claims.
        approve(admin, id, "visa.pdf", "application/pdf", "<html>".getBytes())
                .andExpect(status().isUnprocessableEntity());

        JsonNode approved = json.readTree(approve(admin, id, "C:\\visas\\موافقة.pdf",
                "application/pdf", pdf).andExpect(status().isOk())
                .andReturn().getResponse().getContentAsString()).path("application");
        assertEquals("موافقة.pdf", approved.path("approval_document_name").asText());
        String adminUrl = approved.path("approval_document_url").asText();
        assertEquals("/admin/visa-applications/" + id + "/document", adminUrl);
        assertEquals(ownUrl, ownVisa().path("approval_document_url").asText());

        Map<String, Object> stored = jdbc.queryForMap(
                "SELECT * FROM visa_applications WHERE id = ?", id);
        assertNull(stored.get("approval_document_url"));
        assertFalse(new String((byte[]) stored.get("sealed_document"),
                java.nio.charset.StandardCharsets.ISO_8859_1).contains("YA1234567"));

        for (var reader : Map.of(token, ownUrl, admin, adminUrl).entrySet()) {
            document(reader.getKey(), reader.getValue()).andExpect(status().isOk())
                    .andExpect(content().contentType("application/pdf"))
                    .andExpect(header().string("Cache-Control", "no-store"))
                    .andExpect(content().bytes(pdf));
        }
        String stranger = tokenFor("customer");
        document(stranger, ownUrl).andExpect(status().isNotFound());
        document(stranger, adminUrl).andExpect(status().isForbidden());
        http.perform(get("/api" + ownUrl)).andExpect(status().isUnauthorized());
    }

    @Test
    void aVisaDocumentIsMovedToTheCurrentKey() throws Exception {
        byte[] pdf = "%PDF-1.7 x".getBytes();
        long id = visaApplication("YA1234567");
        String admin = tokenFor("admin");
        approve(admin, id, "visa.pdf", "application/pdf", pdf).andExpect(status().isOk());
        var replaced = new PassportDataEncryptionService(REPLACED_KEY, "")
                .seal(userId, VisaController.DOCUMENT, pdf);
        jdbc.update("UPDATE visa_applications SET sealed_document = ?, document_key_id = ?"
                + " WHERE id = ?", replaced.data(), replaced.keyId(), id);
        document(token, "/visa/applications/" + id + "/document")
                .andExpect(status().isOk()).andExpect(content().bytes(pdf));
        assertEquals(0, call(post("/api/admin/passport-data/reseal"), admin, null, 200)
                .path("remaining").asInt());
        assertEquals(jdbc.queryForObject("SELECT key_id FROM visa_applications WHERE id = ?",
                        String.class, id),
                jdbc.queryForObject("SELECT document_key_id FROM visa_applications WHERE id = ?",
                        String.class, id));
        document(token, "/visa/applications/" + id + "/document")
                .andExpect(status().isOk()).andExpect(content().bytes(pdf));
    }

    /** Documents used to be files anyone with the address could open. */
    @Test
    void anEarlierVisaDocumentFileIsNoLongerPublic() throws Exception {
        String name = UUID.randomUUID() + ".pdf";
        java.nio.file.Path file = java.nio.file.Path.of(uploadDirectory, "visa-approvals", name);
        java.nio.file.Files.createDirectories(file.getParent());
        java.nio.file.Files.write(file, "%PDF-1.4 old".getBytes());
        try {
            long id = visaApplication("YA1234567");
            jdbc.update("UPDATE visa_applications SET approval_document_url = ? WHERE id = ?",
                    "/uploads/visa-approvals/" + name, id);
            http.perform(get("/uploads/visa-approvals/" + name))
                    .andExpect(status().isUnauthorized());
            http.perform(get("/uploads/visa-approvals/" + name)
                    .header("Authorization", "Bearer " + token)).andExpect(status().isForbidden());
            document(token, ownVisa().path("approval_document_url").asText())
                    .andExpect(status().isOk())
                    .andExpect(content().bytes("%PDF-1.4 old".getBytes()));
            jdbc.update("UPDATE visa_applications SET approval_document_url = ? WHERE id = ?",
                    "/uploads/visa-approvals/../../secret", id);
            document(token, "/visa/applications/" + id + "/document")
                    .andExpect(status().isNotFound());
        } finally {
            java.nio.file.Files.deleteIfExists(file);
        }
    }

    private JsonNode ownVisa() throws Exception {
        return call(get("/api/visa/applications"), token, null, 200).path("applications").get(0);
    }

    private JsonNode passportRequest(String admin, long id) throws Exception {
        for (JsonNode row : call(get("/api/admin/passport-requests"), admin, null, 200)
                .path("requests")) {
            if (row.path("id").asLong() == id) return row;
        }
        throw new AssertionError("Passport request " + id + " is not listed");
    }

    @Test
    void passengerPassportsAreSealedAndReadableByTheAdminAndTheAirlineOnly() throws Exception {
        long flight = listing("flight", """
                {"seat_layout":"2-2","seat_rows":16,"seats_available":64,
                 "origin_code":"MRA","origin_city":"Misrata",
                 "destination_code":"MJI","destination_city":"Tripoli",
                 "departure_time":"2035-11-21T10:00:00+02:00",
                 "arrival_time":"2035-11-21T11:00:00+02:00"}
                """);
        call(post("/api/flights/" + flight + "/seats/reserve"), token,
                Map.of("seats", java.util.List.of("5A")), 200);
        JsonNode booked = call(post("/api/bookings/confirm"), token, Map.of(
                "flight_id", flight, "seats", java.util.List.of("5A"), "seat_class", "economy",
                "passengers", java.util.List.of(Map.of(
                        "type", "adult", "name", "Salem Ali", "nationality", "Libya",
                        "passport_number", "YA7654321", "date_of_birth", "1990-04-12",
                        "passport_expiry", "2040-01-01", "seat", "5A"))), 201);
        long trip = booked.path("trip").path("id").asLong();
        String stored = jdbc.queryForObject(
                "SELECT details::text FROM trips WHERE id = ?", String.class, trip);
        assertFalse(stored.contains("YA7654321") || stored.contains("Salem Ali"), stored);
        assertTrue(stored.contains("passengers_sealed"));

        String admin = tokenFor("admin");
        JsonNode read = call(get("/api/admin/trips/" + trip + "/passengers"), admin, null, 200);
        assertEquals("YA7654321",
                read.path("passengers").get(0).path("passport_number").asText());
        assertEquals("5A", read.path("passengers").get(0).path("seat").asText());

        Long airline = jdbc.queryForObject(
                "SELECT partner_id FROM partner_listings WHERE id = ?", Long.class, flight);
        String partner = partnerToken(airline);
        assertEquals("YA7654321",
                call(get("/api/partner/trips/" + trip + "/passengers"), partner, null, 200)
                        .path("passengers").get(0).path("passport_number").asText());
        long otherFlight = listing("flight", "{\"seats_available\":5}");
        String otherPartner = partnerToken(jdbc.queryForObject(
                "SELECT partner_id FROM partner_listings WHERE id = ?", Long.class, otherFlight));
        call(get("/api/partner/trips/" + trip + "/passengers"), otherPartner, null, 404);
        call(get("/api/admin/trips/" + trip + "/passengers"), token, null, 403);
        call(get("/api/admin/trips/" + trip + "/passengers"), partner, null, 403);
    }

    @Test
    void readablePassportsStoredEarlierAreSealedOnRequest() throws Exception {
        long request = jdbc.queryForObject("""
                INSERT INTO passport_requests (user_id, full_name, nationality,
                    passport_number, date_of_birth, passport_expiry, photo_type, photo)
                VALUES (?, 'Old Name', 'Libya', 'OLD12345', '1990-01-01', '2040-01-01',
                    'image/png', ?) RETURNING id
                """, Long.class, userId, new byte[] {1, 2, 3});
        long trip = jdbc.queryForObject("""
                INSERT INTO trips (user_id, title, destination, details)
                VALUES (?, 'Old flight', 'Tripoli', '{"other":"preserved","passengers":[
                    {"name":"Old Name","passport_number":"OLD12345"}]}'::jsonb) RETURNING id
                """, Long.class, userId);
        long visa = jdbc.queryForObject("""
                INSERT INTO visa_applications (user_id, reference, full_name, nationality,
                    date_of_birth, passport_number, passport_expiry, email, phone,
                    arrival_date, stay_days, purpose)
                VALUES (?, ?, 'Old Name', 'Italy', '1990-01-01', 'OLD12345', '2040-01-01',
                    'old@example.invalid', '+390000000', '2035-01-01', 7, 'tourism') RETURNING id
                """, Long.class, userId, "LYV-" + token.substring(0, 8));
        String admin = tokenFor("admin");
        assertEquals("OLD12345", ownVisa().path("passport_number").asText());
        assertEquals("OLD12345", passportRequest(admin, request).path("passport_number").asText());
        assertEquals("OLD12345", call(get("/api/admin/trips/" + trip + "/passengers"), admin,
                null, 200).path("passengers").get(0).path("passport_number").asText());

        call(post("/api/admin/passport-data/reseal"), token, null, 403);
        JsonNode done = call(post("/api/admin/passport-data/reseal"), admin, null, 200);
        assertTrue(done.path("resealed").asInt() >= 3, done.toString());
        assertEquals(0, done.path("remaining").asInt());
        assertEquals(0, call(post("/api/admin/passport-data/reseal"), admin, null, 200)
                .path("resealed").asInt());

        assertFalse(jdbc.queryForObject("SELECT r::text FROM passport_requests r WHERE id = ?",
                String.class, request).contains("OLD12345"));
        String details = jdbc.queryForObject(
                "SELECT details::text FROM trips WHERE id = ?", String.class, trip);
        assertFalse(details.contains("OLD12345"));
        assertTrue(details.contains("preserved"));
        assertFalse(jdbc.queryForObject("SELECT v::text FROM visa_applications v WHERE id = ?",
                String.class, visa).contains("OLD12345"));
        assertEquals("OLD12345", ownVisa().path("passport_number").asText());
        assertEquals("2040-01-01", ownVisa().path("passport_expiry").asText());
        assertEquals("Old Name", passportRequest(admin, request).path("full_name").asText());
        http.perform(get("/api/admin/passport-requests/" + request + "/photo")
                        .header("Authorization", "Bearer " + admin))
                .andExpect(status().isOk()).andExpect(content().bytes(new byte[] {1, 2, 3}));
        assertEquals("OLD12345", call(get("/api/admin/trips/" + trip + "/passengers"), admin,
                null, 200).path("passengers").get(0).path("passport_number").asText());
    }

    @Test
    void aPassportWhoseKeyWasLostDoesNotHideTheOthers() throws Exception {
        long lost = jdbc.queryForObject("""
                INSERT INTO passport_requests (user_id, key_id, sealed_details)
                VALUES (?, 'lost-key', '\\x0102'::bytea) RETURNING id
                """, Long.class, userId);
        JsonNode row = passportRequest(tokenFor("admin"), lost);
        assertTrue(row.path("unreadable").asBoolean());
        assertEquals("", row.path("passport_number").asText());
        jdbc.update("DELETE FROM passport_requests WHERE id = ?", lost);
    }

    @Test
    @Transactional
    void customersCannotApproveTheirOwnPassportThroughTheDatabase() {
        assumeRuntime(userId, "customer", null);
        assertNotNull(org.junit.jupiter.api.Assertions.assertThrows(
                org.springframework.dao.DataAccessException.class, () -> jdbc.update("""
                        INSERT INTO passport_requests (user_id, full_name, nationality,
                            passport_number, date_of_birth, passport_expiry, status)
                        VALUES (?, 'A', 'B', 'C1234', '1990-01-01', '2040-01-01', 'approved')
                        """, userId)));
    }

    @Test
    void favoritesPriceAlertsAndSettingsArePersistedPerUser() throws Exception {
        String auth = "Bearer " + token;
        // Favorites: save twice (upsert), read back, delete.
        Map<String, Object> favorite = new java.util.HashMap<>(Map.of(
                "id", "attraction:red castle:tripoli", "type", "attraction",
                "title", "Red Castle", "subtitle", "Tripoli, Libya",
                "latitude", 32.8955, "longitude", 13.1806));
        postJson("/api/favorites", favorite, 200);
        favorite.put("title", "Red Castle Museum");
        postJson("/api/favorites", favorite, 200);
        http.perform(get("/api/favorites").header("Authorization", auth))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.favorites.length()").value(1))
                .andExpect(jsonPath("$.favorites[0].id").value("attraction:red castle:tripoli"))
                .andExpect(jsonPath("$.favorites[0].title").value("Red Castle Museum"))
                .andExpect(jsonPath("$.favorites[0].latitude").value(32.8955));

        // Price alerts: create (idempotent per route/date), lower the price, delete.
        JsonNode alert = postJson("/api/price-alerts", Map.of(
                "origin_code", "tip", "destination_code", "IST",
                "departure_date", "2035-12-01T00:00:00.000",
                "reference_price_usd", 250.5), 200).path("price_alert");
        long alertId = alert.path("id").asLong();
        assertEquals("TIP", alert.path("origin_code").asText());
        assertEquals("2035-12-01", alert.path("departure_date").asText());
        assertEquals(alertId, postJson("/api/price-alerts", Map.of(
                "origin_code", "TIP", "destination_code", "IST",
                "departure_date", "2035-12-01", "reference_price_usd", 999), 200)
                .path("price_alert").path("id").asLong());
        http.perform(patch("/api/price-alerts/" + alertId).header("Authorization", auth)
                        .contentType("application/json")
                        .content("{\"reference_price_usd\": 199.99}"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.price_alert.reference_price_usd").value(199.99));

        // Settings: partial updates are merged.
        http.perform(put("/api/settings").header("Authorization", auth)
                        .contentType("application/json")
                        .content("{\"notif_promo\": false, \"locale\": \"ar\"}"))
                .andExpect(status().isOk());
        http.perform(put("/api/settings").header("Authorization", auth)
                        .contentType("application/json").content("{\"currency\": \"lyd\"}"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.settings.notif_promo").value(false))
                .andExpect(jsonPath("$.settings.locale").value("ar"))
                .andExpect(jsonPath("$.settings.currency").value("LYD"));
        http.perform(put("/api/settings").header("Authorization", auth)
                        .contentType("application/json").content("{\"is_admin\": true}"))
                .andExpect(status().isUnprocessableEntity());

        // Another customer sees none of it and cannot change it.
        String otherToken = UUID.randomUUID().toString();
        long otherUserId = jdbc.queryForObject("""
                INSERT INTO users (name, email, password)
                VALUES ('Other saved-data user', ?, 'unused-test-hash') RETURNING id
                """, Long.class, otherToken + "@example.invalid");
        jdbc.update("INSERT INTO api_tokens (user_id, token_hash, expires_at) VALUES (?, ?, ?)",
                otherUserId, TokenAuthFilter.sha256(otherToken),
                Timestamp.from(Instant.now().plusSeconds(3600)));
        String otherAuth = "Bearer " + otherToken;
        http.perform(get("/api/favorites").header("Authorization", otherAuth))
                .andExpect(jsonPath("$.favorites.length()").value(0));
        http.perform(get("/api/price-alerts").header("Authorization", otherAuth))
                .andExpect(jsonPath("$.price_alerts.length()").value(0));
        http.perform(get("/api/settings").header("Authorization", otherAuth))
                .andExpect(jsonPath("$.settings.locale").doesNotExist());
        http.perform(patch("/api/price-alerts/" + alertId).header("Authorization", otherAuth)
                        .contentType("application/json")
                        .content("{\"reference_price_usd\": 1}"))
                .andExpect(status().isNotFound());
        http.perform(delete("/api/price-alerts/" + alertId).header("Authorization", otherAuth))
                .andExpect(status().isNoContent());
        assertEquals(1, jdbc.queryForObject(
                "SELECT COUNT(*) FROM user_price_alerts WHERE id = ?", Integer.class, alertId));

        // Guests are rejected.
        http.perform(get("/api/favorites")).andExpect(status().isUnauthorized());

        // Owner removes data.
        http.perform(delete("/api/favorites").param("id", "attraction:red castle:tripoli")
                        .header("Authorization", auth))
                .andExpect(status().isNoContent());
        http.perform(delete("/api/price-alerts/" + alertId).header("Authorization", auth))
                .andExpect(status().isNoContent());
        assertEquals(0, jdbc.queryForObject(
                "SELECT COUNT(*) FROM user_favorites WHERE user_id = ?", Integer.class, userId));
        assertEquals(0, jdbc.queryForObject(
                "SELECT COUNT(*) FROM user_price_alerts WHERE user_id = ?", Integer.class, userId));
    }

    @Test
    void plansAnItineraryFromSavedPreferencesWithoutAnyAiKey() throws Exception {
        jdbc.update("""
                INSERT INTO travel_preferences
                    (user_id, budget_level, travel_pace, trip_duration_days, travelers,
                     interests, preferred_destination)
                VALUES (?, 'budget', 'relaxed', 1, 1, 'history,culture', 'Misrata')
                """, userId);

        JsonNode saved = postJson("/api/itineraries/plan", Map.of(), 200);
        assertEquals("Misrata", saved.path("city").asText());
        assertEquals("estimated", saved.path("travel_source").asText());
        assertEquals(3, saved.path("days").path(0).path("stops").size());
        assertEquals("saved",
                saved.path("preferences").path("sources").path("pace").asText());

        JsonNode asked = postJson("/api/itineraries/plan", Map.of(
                "city", "مصراتة", "pace", "packed", "interests", java.util.List.of("beaches")), 200);
        assertTrue(asked.path("days").path(0).path("stops").size() > 3);
        assertEquals("request",
                asked.path("preferences").path("sources").path("pace").asText());

        postJson("/api/itineraries/plan", Map.of("city", "Misrata", "pace", "fast"), 422);
    }
}
