package com.scoutly.api;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyInt;
import static org.mockito.ArgumentMatchers.anyLong;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.ArgumentMatchers.isNull;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.when;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import java.math.BigDecimal;
import java.time.LocalDate;
import java.util.List;
import java.util.Map;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.web.server.ResponseStatusException;

class ZenTravelToolsTest {
    private static final ObjectMapper JSON = new ObjectMapper();
    private final PartnerController partners = mock(PartnerController.class);
    private final ApiController bookings = mock(ApiController.class);
    private final String day = LocalDate.now().plusDays(10).toString();
    private final String nextWeek = LocalDate.now().plusDays(13).toString();

    private ZenTravelTools tools(BigDecimal visaFee) {
        return new ZenTravelTools(partners, bookings, mock(JdbcTemplate.class), null, visaFee);
    }

    private static JsonNode args(String json) throws Exception {
        return JSON.readTree(json);
    }

    @BeforeEach
    void inventory() {
        when(partners.searchFlights(eq("MJI"), eq("BEN"), anyString(), isNull(), eq(2),
                eq("economy"))).thenReturn(Map.of("flights", List.of(
                        Map.of("partner_listing_id", 7L, "airline", "Libyan Airlines",
                                "flight_number", "LN-7", "origin_code", "MJI",
                                "destination_code", "BEN",
                                "departure_time", day + "T08:00:00",
                                "arrival_time", day + "T09:05:00"),
                        Map.of("partner_listing_id", 8L, "airline", "Buraq Air",
                                "flight_number", "UZ-8", "origin_code", "MJI",
                                "destination_code", "BEN",
                                "departure_time", day + "T15:00:00",
                                "arrival_time", day + "T16:05:00"))));
        when(bookings.quoteFlight(7L, "economy", 2)).thenReturn(new BigDecimal("321.12"));
        when(bookings.quoteFlight(8L, "economy", 2))
                .thenThrow(new ResponseStatusException(HttpStatus.CONFLICT, "sold out"));
        when(partners.searchHotelsEndpoint(eq("Benghazi"), anyString(), anyString(), eq(1),
                eq(2), eq("USD"), any(), any(), any(), any(), any(), any(), any(), any(), any(),
                any(), any())).thenReturn(Map.of("hotels", List.of(
                        Map.of("partner_listing_id", 11L, "name", "Al-Masa Hotel",
                                "city", "Benghazi", "available_rooms", 3),
                        Map.of("partner_listing_id", 12L, "name", "Full Hotel",
                                "city", "Benghazi", "available_rooms", 0))));
        when(bookings.quotePartnerListing(eq(11L), eq("hotel"), any(), any()))
                .thenReturn(new BigDecimal("268.80"));
        when(partners.publicInventory("car", "Benghazi")).thenReturn(Map.of("items", List.of(
                Map.of("partner_listing_id", 21L, "title", "Toyota Corolla",
                        "city", "Benghazi", "available_vehicles", 2))));
        when(bookings.quotePartnerListing(eq(21L), eq("car"), any(), any()))
                .thenReturn(new BigDecimal("134.00"));
    }

    @Test
    void searchesReturnOnlyBookableOffersWithServerPrices() throws Exception {
        ZenTravelTools.Session session = tools(null).session(42L, "en");
        Map<String, Object> flights = session.call("search_flights", args("""
                {"origin":"mji","destination":"BEN","depart_date":"%s","passengers":2}
                """.formatted(day)));
        List<?> offers = (List<?>) flights.get("flights");
        assertEquals(1, offers.size()); // the sold-out flight is skipped
        Map<?, ?> offer = (Map<?, ?>) offers.getFirst();
        assertEquals("F1", offer.get("ref"));
        assertEquals(new BigDecimal("321.12"), offer.get("total_price"));
        assertNull(offer.get("listing_id")); // internal ids are not shown to the model

        Map<String, Object> hotels = session.call("search_hotels", args("""
                {"destination":"Benghazi","check_in":"%s","check_out":"%s","guests":2}
                """.formatted(day, nextWeek)));
        assertEquals(1, ((List<?>) hotels.get("hotels")).size()); // full hotel skipped
    }

    @Test
    void replyAmountsThatMatchNoToolPriceGetAWarning() throws Exception {
        ZenTravelTools.Session session = tools(null).session(42L, "ar");
        assertNull(session.reviewReply("ميزانية تقديرية 500 دولار")); // no prices fetched yet

        session.call("search_flights", args("""
                {"origin":"MJI","destination":"BEN","depart_date":"%s","passengers":2}
                """.formatted(day)));
        assertNull(session.reviewReply("الرحلة F1 بسعر 321.12 USD للمسافرَين."));
        assertNull(session.reviewReply("السعر $٣٢١٫١٢ إجمالي."));
        String note = session.reviewReply("الرحلة F1 بسعر 300 دولار فقط.");
        assertNotNull(note);
        assertTrue(note.contains("تقديرية"));
    }

    @Test
    void unverifiedAmountsReadsBothSidesOfTheCurrency() {
        java.util.Set<BigDecimal> known = java.util.Set.of(new BigDecimal("268.80"));
        assertEquals(List.of(), ZenTravelTools.unverifiedAmounts("Stay: 268.8 USD", known));
        assertEquals(List.of(new BigDecimal("1200.00")),
                ZenTravelTools.unverifiedAmounts("about $1,200 per night, Day 2", known));
    }

    @Test
    void attractionLookupReturnsCatalogFactsAndMarksMissingOnesUnknown() throws Exception {
        JdbcTemplate jdbc = mock(JdbcTemplate.class);
        java.util.Map<String, Object> row = new java.util.HashMap<>();
        row.put("title", "Leptis Magna");
        row.put("name_ar", "لبدة الكبرى");
        row.put("location", "Khoms, Libya");
        row.put("category", "landmark");
        row.put("description", "Roman city.");
        row.put("working_hours", "");
        row.put("best_time_to_visit", "Spring");
        row.put("entry_fee", new BigDecimal("10.00"));
        when(jdbc.queryForList(org.mockito.ArgumentMatchers.contains("FROM tourist_monuments"),
                any(Object[].class))).thenReturn(List.of(row));
        ZenTravelTools.Session session =
                new ZenTravelTools(partners, bookings, jdbc, (org.springframework.transaction.support.TransactionTemplate) null, (BigDecimal) null).session(42L, "en");

        Map<String, Object> result = session.call("lookup_attractions", args("""
                {"query":"leptis"}"""));

        Map<?, ?> attraction = (Map<?, ?>) ((List<?>) result.get("attractions")).getFirst();
        assertEquals("unknown", attraction.get("opening_hours"));
        assertEquals(new BigDecimal("10.00"), attraction.get("entry_fee"));
        assertNull(session.reviewReply("Entry costs 10 LYD."));
        assertNotNull(session.reviewReply("Entry costs 15 LYD."));
    }

    @Test
    void proposalsRejectRefsTheSearchesDidNotReturn() throws Exception {
        ZenTravelTools.Session session = tools(null).session(42L, "en");
        Map<String, Object> result = session.call("propose_package", args("""
                {"items":[{"ref":"F1"}]}"""));
        assertTrue(result.get("error").toString().contains("Unknown ref"));
        assertNull(session.proposedPackage());

        session.call("search_hotels", args("""
                {"destination":"Benghazi","check_in":"%s","check_out":"%s","guests":2}
                """.formatted(day, nextWeek)));
        Map<String, Object> invented = session.call("propose_package", args("""
                {"items":[{"ref":"H1","price":1},{"ref":"H99"}]}"""));
        assertTrue(invented.get("error").toString().contains("H99"));
        assertNull(session.proposedPackage());
    }

    @Test
    void everySubsetBecomesAPackageWithAServerTotal() throws Exception {
        record Case(String items, int count, String total) {}
        for (Case c : List.of(
                new Case("[{\"ref\":\"F1\"}]", 1, "321.12"),
                new Case("[{\"ref\":\"H2\"}]", 1, "268.80"),
                new Case("[{\"ref\":\"C3\"}]", 1, "134.00"),
                new Case("[{\"type\":\"visa\"}]", 1, "0.00"),
                new Case("[{\"ref\":\"F1\"},{\"ref\":\"H2\"}]", 2, "589.92"),
                new Case("[{\"ref\":\"F1\"},{\"ref\":\"H2\"},{\"ref\":\"C3\"},"
                        + "{\"type\":\"visa\"}]", 4, "723.92"))) {
            ZenTravelTools.Session session = searchedSession(tools(null));
            session.call("propose_package", args("{\"items\":" + c.items() + "}"));
            Map<String, Object> pkg = session.proposedPackage();
            assertNotNull(pkg, c.items());
            assertEquals(c.count(), ((List<?>) pkg.get("items")).size(), c.items());
            assertEquals(new BigDecimal(c.total()), pkg.get("total"), c.items());
            assertEquals("USD", pkg.get("currency"));
            assertNotNull(pkg.get("expires_at"));
        }
    }

    @Test
    void visaWithoutAConfiguredFeeHasNoPrice() throws Exception {
        ZenTravelTools.Session session = tools(null).session(42L, "ar");
        session.call("propose_package", args("{\"items\":[{\"type\":\"visa\"}]}"));
        Map<?, ?> visa = (Map<?, ?>) ((List<?>) session.proposedPackage().get("items")).getFirst();
        assertNull(visa.get("price"));
        assertEquals("requested", ((Map<?, ?>) visa.get("details")).get("status"));

        ZenTravelTools.Session paid = tools(new BigDecimal("50.00")).session(42L, "ar");
        paid.call("propose_package", args("{\"items\":[{\"type\":\"visa\"}]}"));
        assertEquals(new BigDecimal("50.00"), paid.proposedPackage().get("total"));
    }

    @Test
    void limitsDuplicatesAndToolCalls() throws Exception {
        ZenTravelTools.Session session = searchedSession(tools(null));
        Map<String, Object> twoHotels = session.call("propose_package", args("""
                {"items":[{"ref":"H2"},{"ref":"H2"}]}"""));
        assertNotNull(twoHotels.get("error"));
        for (int i = 0; i < ZenTravelTools.MAX_TOOL_CALLS; i++) {
            session.call("search_cars", args("""
                    {"pickup_location":"Benghazi","pickup_date":"%s","dropoff_date":"%s"}
                    """.formatted(day, nextWeek)));
        }
        assertTrue(session.call("search_cars", args("{}")).get("error").toString()
                .contains("limit"));
    }

    @Test
    void parsesTheVisaFeeProperty() {
        assertNull(ZenTravelTools.parseFee(""));
        assertNull(ZenTravelTools.parseFee("abc"));
        assertNull(ZenTravelTools.parseFee("-5"));
        assertEquals(new BigDecimal("45.00"), ZenTravelTools.parseFee("45"));
    }

    private ZenTravelTools.Session searchedSession(ZenTravelTools tools) throws Exception {
        ZenTravelTools.Session session = tools.session(42L, "en");
        session.call("search_flights", args("""
                {"origin":"MJI","destination":"BEN","depart_date":"%s","passengers":2}
                """.formatted(day)));
        session.call("search_hotels", args("""
                {"destination":"Benghazi","check_in":"%s","check_out":"%s","guests":2}
                """.formatted(day, nextWeek)));
        session.call("search_cars", args("""
                {"pickup_location":"Benghazi","pickup_date":"%s","dropoff_date":"%s"}
                """.formatted(day, nextWeek)));
        return session;
    }

    private ZenTravelTools withPlanner(JdbcTemplate jdbc) {
        RoadRouteService roads = mock(RoadRouteService.class);
        when(roads.travelTable(org.mockito.ArgumentMatchers.anyList())).thenAnswer(
                call -> RoadRouteService.estimatedTable(call.getArgument(0)));
        return new ZenTravelTools(partners, bookings, jdbc, null, null, new ItineraryService(
                jdbc, new LandmarkDataset(), mock(LandmarkCatalogService.class), roads,
                new ItineraryPlannerService()), new LandmarkDataset());
    }

    @Test
    void planItineraryKeepsTheFullPlanForTheAppAndASmallOneForTheModel() throws Exception {
        JdbcTemplate jdbc = mock(JdbcTemplate.class);
        when(jdbc.queryForList(org.mockito.ArgumentMatchers.contains("tourist_monuments")))
                .thenReturn(List.of(Map.of("id", 1L, "title", "Al-Aali Mosque",
                        "name_ar", "الجامع العالي", "location", "Misrata, Libya",
                        "working_hours", "", "entry_fee", new BigDecimal("3.00"))));
        ZenTravelTools.Session session = withPlanner(jdbc).session(42L, "ar");

        Map<String, Object> result = session.call("plan_itinerary",
                args("{\"city\":\"Misrata\",\"interests\":[\"culture\"],\"days\":1}"));

        Map<?, ?> day = (Map<?, ?>) ((List<?>) result.get("days")).getFirst();
        List<?> stops = (List<?>) day.get("stops");
        assertEquals(4, stops.size());
        assertTrue(((Map<?, ?>) stops.getFirst()).get("reason").toString().contains("الثقافة"));
        assertTrue(!result.containsKey("candidates"));
        assertTrue(session.producedResult());
        assertTrue(session.plannedItinerary().containsKey("candidates"));
        // The plan's fee is known; any other amount is flagged.
        assertNull(session.reviewReply("رسوم الدخول 3 دينار"));
        assertNotNull(session.reviewReply("رسوم الدخول 15 دينار"));
    }

    @Test
    void aPlanWithoutKnownFeesFlagsEveryAmount() throws Exception {
        ZenTravelTools.Session session = withPlanner(mock(JdbcTemplate.class)).session(42L, "en");
        session.call("plan_itinerary", args("{\"city\":\"Misrata\"}"));
        assertNotNull(session.reviewReply("Entry costs $5."));
        assertNull(session.reviewReply("Confirm the entry fee before you go."));
    }

    @Test
    void anUnusablePlanIsNotShownAndTheModelIsToldSo() throws Exception {
        ZenTravelTools.Session session = withPlanner(mock(JdbcTemplate.class)).session(42L, "en");
        session.call("plan_itinerary", args("{\"city\":\"Misrata\"}"));
        Map<String, Object> result = session.call("plan_itinerary", args(
                "{\"city\":\"Misrata\",\"day_start\":\"09:00\",\"day_end\":\"09:10\"}"));
        assertEquals("empty", result.get("status"));
        assertTrue(result.get("note").toString().contains("Do not write your own plan"));
        assertNull(session.plannedItinerary());
    }

    @Test
    void thePlanStartsFromTheDeviceNeverFromCoordinatesOfTheModel() throws Exception {
        ZenTravelTools tools = withPlanner(mock(JdbcTemplate.class));
        JsonNode request = args(
                "{\"city\":\"Misrata\",\"start_latitude\":32.5,\"start_longitude\":15.1}");
        ZenTravelTools.Session without = tools.session(42L, "en");
        without.call("plan_itinerary", request);
        assertEquals("city_centre",
                ((Map<?, ?>) without.plannedItinerary().get("start")).get("source"));
        ZenTravelTools.Session with = tools.session(42L, "en", new double[] {32.4, 15.05});
        with.call("plan_itinerary", request);
        assertEquals(32.4, ((Map<?, ?>) with.plannedItinerary().get("start")).get("latitude"));
    }

    @Test
    void lookupAttractionsAlsoSearchesTheBundledLandmarks() throws Exception {
        ZenTravelTools.Session session = tools(null).session(42L, "ar");

        Map<?, ?> mosque = firstAttraction(session, "{\"query\":\"الجامع العالي\"}");
        assertEquals("Al-Aali Mosque", mosque.get("name"));
        assertEquals("unknown", mosque.get("opening_hours"));
        assertEquals("unknown", mosque.get("entry_fee"));

        assertEquals("Friday: until 13:00 (opening time unknown); closed on other days",
                firstAttraction(session, "{\"query\":\"Friday Market\"}").get("opening_hours"));
        assertEquals("Every day: 00:00-24:00",
                firstAttraction(session, "{\"query\":\"flagpole\",\"city\":\"مصراتة\"}")
                        .get("opening_hours"));
        assertEquals(List.of(), session.call("lookup_attractions",
                args("{\"query\":\"Atlantis\"}")).get("attractions"));
    }

    private static Map<?, ?> firstAttraction(ZenTravelTools.Session session, String query)
            throws Exception {
        return (Map<?, ?>) ((List<?>) session.call("lookup_attractions", args(query))
                .get("attractions")).getFirst();
    }

    @Test
    void anAttractionInBothSourcesIsListedOnce() throws Exception {
        JdbcTemplate jdbc = mock(JdbcTemplate.class);
        when(jdbc.queryForList(org.mockito.ArgumentMatchers.contains("FROM tourist_monuments"),
                any(Object[].class))).thenReturn(List.of(Map.of(
                        "title", "Misrata Flagpole", "name_ar", "", "location", "Misrata, Libya",
                        "category", "landmark", "description", "Tall flagpole.",
                        "working_hours", "", "best_time_to_visit", "",
                        "entry_fee", new BigDecimal("2.00"))));
        ZenTravelTools.Session session = withPlanner(jdbc).session(42L, "en");
        List<?> found = (List<?>) session.call("lookup_attractions",
                args("{\"query\":\"Misrata Flagpole\"}")).get("attractions");
        assertEquals(1, found.size());
        // The fee comes from the catalog and the hours from the bundled landmarks.
        assertEquals(new BigDecimal("2.00"), ((Map<?, ?>) found.getFirst()).get("entry_fee"));
        assertEquals("Every day: 00:00-24:00",
                ((Map<?, ?>) found.getFirst()).get("opening_hours"));
    }

    @Test
    void anEmptyListOfInterestsFromTheModelKeepsTheSavedOnes() throws Exception {
        JdbcTemplate jdbc = mock(JdbcTemplate.class);
        when(jdbc.queryForList(org.mockito.ArgumentMatchers.contains("travel_preferences"),
                org.mockito.ArgumentMatchers.eq(42L))).thenReturn(List.of(
                        Map.of("interests", "beaches")));
        ZenTravelTools.Session session = withPlanner(jdbc).session(42L, "en");
        session.call("plan_itinerary", args("{\"city\":\"Misrata\",\"interests\":[]}"));
        Map<?, ?> preferences = (Map<?, ?>) session.plannedItinerary().get("preferences");
        assertEquals("saved", ((Map<?, ?>) preferences.get("sources")).get("interests"));
    }
}
