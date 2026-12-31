package com.scoutly.api;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.springframework.http.MediaType.APPLICATION_JSON;
import static org.springframework.test.web.client.match.MockRestRequestMatchers.queryParam;
import static org.springframework.test.web.client.match.MockRestRequestMatchers.requestTo;
import static org.springframework.test.web.client.response.MockRestResponseCreators.withSuccess;

import java.util.List;
import java.util.Map;

import org.junit.jupiter.api.Test;
import org.springframework.http.HttpStatus;
import org.springframework.test.web.client.ExpectedCount;
import org.springframework.test.web.client.MockRestServiceServer;
import org.springframework.web.client.RestClient;
import org.springframework.web.server.ResponseStatusException;

class OpenTripMapAttractionServiceTest {

    @Test
    void boundedCacheEvictsLeastRecentlyUsedEntries() {
        Map<String, Integer> cache = OpenTripMapAttractionService.boundedCache(2);
        cache.put("a", 1);
        cache.put("b", 2);
        cache.get("a");
        cache.put("c", 3);

        assertEquals(2, cache.size());
        assertTrue(cache.containsKey("a"));
        assertFalse(cache.containsKey("b"));
        assertTrue(cache.containsKey("c"));
    }

    private static final String BASE_URL = "https://api.opentripmap.org/0.1";
    private static final OpenTripMapAttractionService.GeoPoint ROME =
            new OpenTripMapAttractionService.GeoPoint(
                    41.9, 12.5, "Rome", "Italy", null, null, null, null);

    @Test
    void requestsOpenTripMapAndNormalizesPlaceDetails() {
        RestClient.Builder builder = RestClient.builder().baseUrl(BASE_URL);
        MockRestServiceServer server = MockRestServiceServer.bindTo(builder).build();
        server.expect(requestTo(org.hamcrest.Matchers.containsString(
                        "/en/places/geoname")))
                .andExpect(queryParam("apikey", "test-key"))
                .andExpect(queryParam("name", "Rome"))
                .andRespond(withSuccess(
                        """
                        {"name":"Rome","country":"IT","lat":41.9,"lon":12.5}
                        """, APPLICATION_JSON));
        server.expect(requestTo(org.hamcrest.Matchers.containsString(
                        "/en/places/radius")))
                .andExpect(queryParam("kinds",
                        org.hamcrest.Matchers.containsString("museums")))
                .andRespond(withSuccess(
                        """
                        [{
                          "xid":"N12345",
                          "name":"Colosseum",
                          "kinds":"historic,monuments",
                          "rate":"3",
                          "point":{"lat":41.8902,"lon":12.4922}
                        }]
                        """, APPLICATION_JSON));
        server.expect(requestTo(org.hamcrest.Matchers.containsString(
                        "/en/places/xid/N12345")))
                .andRespond(withSuccess(
                        """
                        {
                          "xid":"N12345",
                          "name":"Colosseum",
                          "kinds":"historic,monuments",
                          "rate":"3",
                          "point":{"lat":41.8902,"lon":12.4922},
                          "image":"https://images.example/colosseum.jpg",
                          "wikipedia":"en:Colosseum",
                          "wikipedia_extracts":{"text":"An ancient amphitheatre."},
                          "address":{"city":"Rome","country":"Italy"},
                          "sources":{"attributes":["osm","wikidata"]}
                        }
                        """, APPLICATION_JSON));

        OpenTripMapAttractionService service = service("test-key", builder);
        OpenTripMapAttractionService.SearchOutcome result =
                service.searchAttractionsWithStatus("Rome", "IT", "en");

        assertTrue(result.cityFound());
        assertEquals(1, result.totalCount());
        Map<String, Object> place = result.places().getFirst();
        assertEquals("N12345", place.get("id"));
        assertEquals("Colosseum", place.get("name"));
        assertEquals("historical", place.get("category"));
        assertEquals("https://images.example/colosseum.jpg", place.get("image_url"));
        assertTrue(String.valueOf(place.get("source_attribution"))
                .contains("OpenStreetMap contributors"));
        assertEquals("opentripmap", place.get("source_provider"));
        server.verify();
    }

    @Test
    void suppressesDuplicateAndRecordsItsReason() {
        RestClient.Builder builder = RestClient.builder().baseUrl(BASE_URL);
        MockRestServiceServer server = MockRestServiceServer.bindTo(builder)
                .ignoreExpectOrder(true)
                .build();
        server.expect(requestTo(org.hamcrest.Matchers.containsString("/geoname")))
                .andRespond(withSuccess(
                        """
                        {"name":"Rome","country":"IT","lat":41.9,"lon":12.5}
                        """, APPLICATION_JSON));
        server.expect(requestTo(org.hamcrest.Matchers.containsString("/radius")))
                .andRespond(withSuccess(
                        """
                        [
                          {"xid":"N111","name":"Ichijō Modoribashi",
                           "kinds":"bridges,architecture","rate":"3",
                           "point":{"lat":41.8986,"lon":12.4769}},
                          {"xid":"N222","name":"Ichijo-modoribashi bridge",
                           "kinds":"bridges,architecture","rate":"2",
                           "point":{"lat":41.89865,"lon":12.47695}}
                        ]
                        """, APPLICATION_JSON));
        server.expect(requestTo(org.hamcrest.Matchers.containsString("/xid/N111")))
                .andRespond(withSuccess(
                        """
                        {"xid":"N111","name":"Ichijō Modoribashi",
                         "kinds":"bridges,architecture","rate":"3",
                         "point":{"lat":41.8986,"lon":12.4769}}
                        """, APPLICATION_JSON));
        server.expect(requestTo(org.hamcrest.Matchers.containsString("/xid/N222")))
                .andRespond(withSuccess(
                        """
                        {"xid":"N222","name":"Ichijo-modoribashi bridge",
                         "kinds":"bridges,architecture","rate":"2",
                         "point":{"lat":41.89865,"lon":12.47695}}
                        """, APPLICATION_JSON));

        OpenTripMapAttractionService.SearchOutcome result =
                service("test-key", builder)
                        .searchAttractionsWithStatus("Rome", "IT", "en");

        assertEquals(1, result.places().size());
        assertEquals(1, result.droppedByReason().get("duplicate"));
        assertEquals("duplicate", result.droppedItems().getFirst().reason());
        server.verify();
    }

    @Test
    void deduplicatesRedCastleSiteAliasesButKeepsNearbyLandmarks() {
        RestClient.Builder builder = RestClient.builder().baseUrl(BASE_URL);
        MockRestServiceServer server = MockRestServiceServer.bindTo(builder)
                .ignoreExpectOrder(true)
                .build();
        server.expect(requestTo(org.hamcrest.Matchers.containsString("/geoname")))
                .andRespond(withSuccess(
                        """
                        {"name":"Tripoli","country":"LY","lat":32.89,"lon":13.19}
                        """, APPLICATION_JSON));
        server.expect(requestTo(org.hamcrest.Matchers.containsString("/radius")))
                .andRespond(withSuccess(
                        """
                        [
                          {"xid":"N1108492326","name":"Red Castle Museum",
                           "kinds":"museums,history_museums","rate":"3",
                           "point":{"lat":32.8959236,"lon":13.1811113}},
                          {"xid":"N2302350868","name":"Saray al Hamra",
                           "kinds":"museums,history_museums","rate":"3",
                           "point":{"lat":32.8964005,"lon":13.1805429}},
                          {"xid":"N3300000001","name":"Qasr al Hamra alias",
                           "kinds":"museums,history_museums","rate":"2",
                           "point":{"lat":32.896,"lon":13.181}},
                          {"xid":"W100827834","name":"The Red Castle",
                           "kinds":"historic,fortifications","rate":"3",
                           "point":{"lat":32.8959846,"lon":13.1805553}},
                          {"xid":"N4400000001","name":"Arch of Marcus Aurelius",
                           "kinds":"monuments,architecture","rate":"3",
                           "point":{"lat":32.8962,"lon":13.1812}}
                        ]
                        """, APPLICATION_JSON));
        server.expect(requestTo(org.hamcrest.Matchers.containsString("/xid/N1108492326")))
                .andRespond(withSuccess(
                        """
                        {"xid":"N1108492326","name":"Red Castle Museum",
                         "kinds":"museums,history_museums","rate":"3",
                         "point":{"lat":32.8959236,"lon":13.1811113},
                         "wikidata":"Q2498401","wikipedia":"en:Red_Castle_Museum",
                         "image":"https://images.example/red-castle.jpg"}
                        """, APPLICATION_JSON));
        server.expect(requestTo(org.hamcrest.Matchers.containsString("/xid/N2302350868")))
                .andRespond(withSuccess(
                        """
                        {"xid":"N2302350868","name":"Saray al Hamra",
                         "kinds":"museums,history_museums","rate":"3",
                         "point":{"lat":32.8964005,"lon":13.1805429},
                         "wikidata":"Q2498401","wikipedia":"en:Red_Castle_Museum",
                         "image":"https://images.example/red-castle.jpg"}
                        """, APPLICATION_JSON));
        server.expect(requestTo(org.hamcrest.Matchers.containsString("/xid/N3300000001")))
                .andRespond(withSuccess(
                        """
                        {"xid":"N3300000001","name":"Qasr al Hamra alias",
                         "kinds":"museums,history_museums","rate":"2",
                         "point":{"lat":32.896,"lon":13.181},
                         "wikipedia":"en:Red_Castle_Museum",
                         "image":"https://images.example/red-castle.jpg"}
                        """, APPLICATION_JSON));
        server.expect(requestTo(org.hamcrest.Matchers.containsString("/xid/W100827834")))
                .andRespond(withSuccess(
                        """
                        {"xid":"W100827834","name":"The Red Castle",
                         "kinds":"historic,fortifications","rate":"3",
                         "point":{"lat":32.8959846,"lon":13.1805553},
                         "wikidata":"Q11283904",
                         "wikipedia":"en:Red_Castle_of_Tripoli"}
                        """, APPLICATION_JSON));
        server.expect(requestTo(org.hamcrest.Matchers.containsString("/xid/N4400000001")))
                .andRespond(withSuccess(
                        """
                        {"xid":"N4400000001","name":"Arch of Marcus Aurelius",
                         "kinds":"monuments,architecture","rate":"3",
                         "point":{"lat":32.8962,"lon":13.1812},
                         "wikidata":"Q1228785",
                         "wikipedia":"en:Arch_of_Marcus_Aurelius",
                         "image":"https://images.example/arch.jpg"}
                        """, APPLICATION_JSON));

        OpenTripMapAttractionService.SearchOutcome result =
                service("test-key", builder)
                        .searchAttractionsWithStatus("Tripoli", "LY", "en");

        assertEquals(2, result.places().size());
        assertEquals(3, result.droppedByReason().get("duplicate"));
        assertEquals(1, result.places().stream()
                .filter(place -> "Q2498401".equals(place.get("wikidata_id")))
                .count());
        assertEquals(1, result.places().stream()
                .filter(place -> "Q1228785".equals(place.get("wikidata_id")))
                .count());
        assertFalse(result.places().stream()
                .anyMatch(place -> "Q11283904".equals(place.get("wikidata_id"))));
        server.verify();
    }

    @Test
    void mapsArabicRequestsToTheDocumentedEnglishEndpoint() {
        RestClient.Builder builder = RestClient.builder().baseUrl(BASE_URL);
        MockRestServiceServer server = MockRestServiceServer.bindTo(builder).build();
        server.expect(requestTo(org.hamcrest.Matchers.containsString(
                        "/en/places/geoname")))
                .andRespond(withSuccess(
                        """
                        {"name":"Tripoli","country":"LY","lat":32.89,"lon":13.19}
                        """, APPLICATION_JSON));
        server.expect(requestTo(org.hamcrest.Matchers.containsString(
                        "/en/places/radius")))
                .andRespond(withSuccess("[]", APPLICATION_JSON));

        var result = service("test-key", builder)
                .searchAttractionsWithStatus("Tripoli", "LY", "ar");

        assertTrue(result.cityFound());
        assertTrue(result.places().isEmpty());
        server.verify();
    }

    @Test
    void searchesWorldwideCityWithoutAnOptionalCountry() {
        RestClient.Builder builder = RestClient.builder().baseUrl(BASE_URL);
        MockRestServiceServer server = MockRestServiceServer.bindTo(builder).build();
        server.expect(requestTo(org.hamcrest.Matchers.containsString(
                        "/en/places/geoname")))
                .andExpect(queryParam("name", "Rome"))
                .andRespond(withSuccess(
                        """
                        {"name":"Rome","country":"IT","lat":41.9,"lon":12.5}
                        """, APPLICATION_JSON));
        server.expect(requestTo(org.hamcrest.Matchers.containsString(
                        "/en/places/radius")))
                .andRespond(withSuccess("[]", APPLICATION_JSON));

        var result = service("test-key", builder)
                .searchAttractionsWithStatus("Rome", null, "en");

        assertTrue(result.cityFound());
        assertTrue(result.places().isEmpty());
        server.verify();
    }

    @Test
    void countryNameIsConvertedToIsoFilterAndWrongCountryGeonameIsRejected() {
        RestClient.Builder builder = RestClient.builder().baseUrl(BASE_URL);
        MockRestServiceServer server = MockRestServiceServer.bindTo(builder).build();
        server.expect(requestTo(org.hamcrest.Matchers.containsString(
                        "/en/places/geoname")))
                .andExpect(requestTo(org.hamcrest.Matchers.containsString(
                        "name=Leptis%20Magna")))
                .andExpect(queryParam("country", "LY"))
                .andRespond(withSuccess(
                        """
                        {"name":"Leptis Magna","country":"US","lat":40.7,"lon":-111.9}
                        """, APPLICATION_JSON));

        var result = service("test-key", builder)
                .searchAttractionsWithStatus("Leptis Magna", "Libya", "en");

        assertFalse(result.cityFound());
        assertTrue(result.places().isEmpty());
        server.verify();
    }

    @Test
    void usesTheLinkedWikipediaImageOnlyWhenOpenTripMapHasNoImage() {
        RestClient.Builder builder = RestClient.builder().baseUrl(BASE_URL);
        MockRestServiceServer server = MockRestServiceServer.bindTo(builder).build();
        RestClient.Builder wikipediaBuilder = RestClient.builder();
        MockRestServiceServer wikipediaServer =
                MockRestServiceServer.bindTo(wikipediaBuilder).build();
        server.expect(requestTo(org.hamcrest.Matchers.containsString("/geoname")))
                .andRespond(withSuccess(
                        """
                        {"name":"Rome","country":"IT","lat":41.9,"lon":12.5}
                        """, APPLICATION_JSON));
        server.expect(requestTo(org.hamcrest.Matchers.containsString("/radius")))
                .andRespond(withSuccess(
                        """
                        [{"xid":"N333","name":"Test Landmark","kinds":"historic",
                          "rate":"3","point":{"lat":41.9,"lon":12.5}}]
                        """, APPLICATION_JSON));
        server.expect(requestTo(org.hamcrest.Matchers.containsString("/xid/N333")))
                .andRespond(withSuccess(
                        """
                        {"xid":"N333","name":"Test Landmark","kinds":"historic",
                         "rate":"3","wikipedia":"en:Test_Landmark",
                         "point":{"lat":41.9,"lon":12.5}}
                        """, APPLICATION_JSON));
        wikipediaServer.expect(requestTo(org.hamcrest.Matchers.containsString(
                        "https://en.wikipedia.org/api/rest_v1/page/summary/Test_Landmark")))
                .andRespond(withSuccess(
                        """
                        {"thumbnail":{"source":
                          "https://upload.wikimedia.org/test-landmark.jpg"}}
                        """, APPLICATION_JSON));

        OpenTripMapAttractionService service = new OpenTripMapAttractionService(
                "test-key", false, false, builder.build(), wikipediaBuilder.build());
        var result = service.searchAttractionsWithStatus("Rome", "IT", "en");

        assertEquals(
                "https://upload.wikimedia.org/test-landmark.jpg",
                result.places().getFirst().get("image_url"));
        assertEquals(
                "https://en.wikipedia.org/wiki/Test_Landmark",
                result.places().getFirst().get("wikipedia_url"));
        assertTrue(String.valueOf(result.places().getFirst().get("image_attribution"))
                .contains("Wikipedia"));
        server.verify();
        wikipediaServer.verify();
    }

    private static final String ONE_LANDMARK_NEARBY = """
            [{"xid":"N334","name":"Old Mosque","kinds":"historic",
              "rate":"3","point":{"lat":32.9,"lon":13.18}}]
            """;

    private static OpenTripMapAttractionService serviceWithArticle(
            String article, RestClient.Builder wikipedia) {
        RestClient.Builder builder = RestClient.builder().baseUrl(BASE_URL);
        MockRestServiceServer server =
                MockRestServiceServer.bindTo(builder).ignoreExpectOrder(true).build();
        server.expect(org.springframework.test.web.client.ExpectedCount.manyTimes(),
                        requestTo(org.hamcrest.Matchers.containsString("/radius")))
                .andRespond(withSuccess(ONE_LANDMARK_NEARBY, APPLICATION_JSON));
        server.expect(requestTo(org.hamcrest.Matchers.containsString("/xid/N334")))
                .andRespond(withSuccess("""
                        {"xid":"N334","name":"Old Mosque","kinds":"historic","rate":"3",
                         "wikipedia":"%s","point":{"lat":32.9,"lon":13.18}}
                        """.formatted(article), APPLICATION_JSON));
        return new OpenTripMapAttractionService(
                "test-key", false, false, builder.build(), wikipedia.build());
    }

    @Test
    void readsTheArticleInItsOwnLanguageAndEnlargesItsPhoto() {
        for (String article : List.of("ar:Jami", "https://ar.wikipedia.org/wiki/Jami")) {
            RestClient.Builder wikipedia = RestClient.builder();
            MockRestServiceServer wikipediaServer =
                    MockRestServiceServer.bindTo(wikipedia).build();
            wikipediaServer.expect(requestTo(
                            "https://ar.wikipedia.org/api/rest_v1/page/summary/Jami"))
                    .andRespond(withSuccess("""
                            {"thumbnail":{"source":"https://upload.wikimedia.org/wikipedia/commons/thumb/a/ab/J.jpg/330px-J.jpg"},
                             "originalimage":{"source":"https://upload.wikimedia.org/wikipedia/commons/a/ab/J.jpg","width":4000}}
                            """, APPLICATION_JSON));

            var place = serviceWithArticle(article, wikipedia)
                    .topLandmarksNear(32.9, 13.18).places().getFirst();

            assertEquals("https://upload.wikimedia.org/wikipedia/commons/thumb/a/ab/"
                    + "J.jpg/960px-J.jpg", place.get("image_url"));
            assertEquals("https://ar.wikipedia.org/wiki/Jami", place.get("wikipedia_url"));
            wikipediaServer.verify();
        }
    }

    @Test
    void aFailedPhotoLookupIsReportedButAMissingArticleIsNot() {
        for (int status : new int[] {429, 404}) {
            RestClient.Builder wikipedia = RestClient.builder();
            MockRestServiceServer.bindTo(wikipedia).build()
                    .expect(requestTo(org.hamcrest.Matchers.containsString("/summary/Jami")))
                    .andRespond(org.springframework.test.web.client.response
                            .MockRestResponseCreators.withRawStatus(status));

            var outcome = serviceWithArticle("en:Jami", wikipedia)
                    .topLandmarksNear(32.9, 13.18);

            assertEquals(1, outcome.places().size());
            assertEquals(status == 429,
                    OpenTripMapAttractionService.photosPending(outcome));
            assertEquals(status == 429, outcome.incomplete());
        }
    }

    private static final String TWO_LANDMARKS_NEARBY = """
            [{"xid":"N1","name":"Old Fort","kinds":"historic,castles","rate":"3",
              "point":{"lat":32.9,"lon":13.18}},
             {"xid":"N2","name":"City Museum","kinds":"museums","rate":"3",
              "point":{"lat":32.95,"lon":13.2}}]
            """;

    private static String details(String xid, String name, double latitude) {
        return """
                {"xid":"%s","name":"%s","kinds":"historic","rate":"3","wikidata":"Q%s",
                 "point":{"lat":%s,"lon":13.2}}
                """.formatted(xid, name, xid, latitude);
    }

    @Test
    void aLandmarkThatCouldNotBeReadIsMissingAndOnlyItIsAskedForAgain() {
        RestClient.Builder builder = RestClient.builder().baseUrl(BASE_URL);
        MockRestServiceServer server =
                MockRestServiceServer.bindTo(builder).ignoreExpectOrder(true).build();
        server.expect(ExpectedCount.twice(),
                        requestTo(org.hamcrest.Matchers.containsString("/places/radius")))
                .andRespond(withSuccess(TWO_LANDMARKS_NEARBY, APPLICATION_JSON));
        server.expect(ExpectedCount.once(),
                        requestTo(org.hamcrest.Matchers.containsString("/xid/N1")))
                .andRespond(withSuccess(details("N1", "Old Fort", 32.9), APPLICATION_JSON));
        server.expect(ExpectedCount.times(3),
                        requestTo(org.hamcrest.Matchers.containsString("/xid/N2")))
                .andRespond(org.springframework.test.web.client.response
                        .MockRestResponseCreators.withServerError());
        server.expect(ExpectedCount.once(),
                        requestTo(org.hamcrest.Matchers.containsString("/xid/N2")))
                .andRespond(withSuccess(details("N2", "City Museum", 32.95), APPLICATION_JSON));
        OpenTripMapAttractionService service = new OpenTripMapAttractionService(
                "test-key", false, false, builder.build(), RestClient.create());

        var first = service.topLandmarksNear(32.9, 13.18);
        assertEquals(1, first.places().size());
        assertEquals(1, first.missingDetails());
        assertTrue(first.incomplete());

        var second = service.topLandmarksNear(32.9, 13.18);
        assertEquals(2, second.places().size());
        assertFalse(second.incomplete());
        // A complete answer is remembered.
        service.topLandmarksNear(32.9, 13.18);
        server.verify();
    }

    @Test
    void aLandmarkThatTheProviderRemovedIsNotMissing() {
        RestClient.Builder builder = RestClient.builder().baseUrl(BASE_URL);
        MockRestServiceServer server =
                MockRestServiceServer.bindTo(builder).ignoreExpectOrder(true).build();
        server.expect(requestTo(org.hamcrest.Matchers.containsString("/places/radius")))
                .andRespond(withSuccess(TWO_LANDMARKS_NEARBY, APPLICATION_JSON));
        server.expect(requestTo(org.hamcrest.Matchers.containsString("/xid/N1")))
                .andRespond(withSuccess(details("N1", "Old Fort", 32.9), APPLICATION_JSON));
        server.expect(requestTo(org.hamcrest.Matchers.containsString("/xid/N2")))
                .andRespond(org.springframework.test.web.client.response
                        .MockRestResponseCreators.withRawStatus(404));

        var outcome = new OpenTripMapAttractionService(
                "test-key", false, false, builder.build(), RestClient.create())
                .topLandmarksNear(32.9, 13.18);

        assertEquals(1, outcome.places().size());
        assertFalse(outcome.incomplete());
        assertEquals(java.util.List.of(), outcome.warnings());
    }

    @Test
    void aRequestThatCameTooSoonWaitsBeforeItIsRepeated() {
        RestClient.Builder builder = RestClient.builder().baseUrl(BASE_URL);
        MockRestServiceServer server = MockRestServiceServer.bindTo(builder).build();
        server.expect(requestTo(org.hamcrest.Matchers.containsString("/places/radius")))
                .andRespond(org.springframework.test.web.client.response
                        .MockRestResponseCreators.withRawStatus(429));
        server.expect(requestTo(org.hamcrest.Matchers.containsString("/places/radius")))
                .andRespond(withSuccess("[]", APPLICATION_JSON));
        long start = System.nanoTime();

        assertFalse(new OpenTripMapAttractionService(
                "test-key", false, false, builder.build(), RestClient.create())
                .topLandmarksNear(32.9, 13.18).incomplete());

        assertTrue(System.nanoTime() - start >= 1_000_000_000L);
        server.verify();
    }

    @Test
    void neverContactsAHostOutsideWikipediaForPhotos() {
        RestClient.Builder wikipedia = RestClient.builder();
        MockRestServiceServer server = MockRestServiceServer.bindTo(wikipedia).build();

        var outcome = serviceWithArticle("https://evil.example/wiki/Jami", wikipedia)
                .topLandmarksNear(32.9, 13.18);

        assertFalse(OpenTripMapAttractionService.photosPending(outcome));
        server.verify();
    }

    @Test
    void prefersDirectPreviewImagesAndNormalizesCommonsFilePages() {
        assertEquals(
                "https://upload.wikimedia.org/preview.jpg",
                OpenTripMapAttractionService.displayImageUrl(
                        "https://upload.wikimedia.org/preview.jpg",
                        null,
                        "https://commons.wikimedia.org/wiki/File:original.jpg"));
        assertEquals(
                "https://commons.wikimedia.org/wiki/Special:FilePath/Example%20Image.jpg?width=960",
                OpenTripMapAttractionService.displayImageUrl(
                        null,
                        null,
                        "https://commons.wikimedia.org/wiki/File:Example%20Image.jpg"));
        String blocked400pxThumbnail =
                "https://upload.wikimedia.org/wikipedia/commons/thumb/7/7a/"
                        + "Palazzo_Reale_di_Tripoli.jpg/400px-Palazzo_Reale_di_Tripoli.jpg";
        assertEquals(
                blocked400pxThumbnail.replace("/400px-", "/500px-"),
                OpenTripMapAttractionService.displayImageUrl(
                        blocked400pxThumbnail, null, null));
        assertEquals(
                "https://upload.wikimedia.org/fallback.jpg",
                OpenTripMapAttractionService.displayImageUrl(
                        null,
                        "https://upload.wikimedia.org/fallback.jpg",
                        null));
    }

    @Test
    void refusesToReturnMockLandmarksWhenTheServerKeyIsMissing() {
        OpenTripMapAttractionService service = new OpenTripMapAttractionService(
                "", false, true, RestClient.builder().baseUrl(BASE_URL).build());

        ResponseStatusException exception = assertThrows(
                ResponseStatusException.class,
                () -> service.searchAttractionsWithStatus("Rome", "IT", "en"));

        assertEquals(HttpStatus.SERVICE_UNAVAILABLE, exception.getStatusCode());
    }

    @Test
    void strictlyFiltersBusinessesTypesCodesAndOutOfAreaPlaces() {
        assertRejected("Museum Store", "museums", "business");
        assertRejected("City Restaurant", "restaurants", "business");
        assertRejected("Hotel Roma", "hotels", "business");
        assertRejected("Office", "offices", "business");
        assertRejected("DAS18", "museums", "no_identity");
        assertRejected("Ordinary building", "buildings", "type");
        assertRejected("Battle of Tripoli", "battlefields,historic", "event");
        assertRejected("First Battle of Tripoli Harbor",
                "battlefields,historic,historical_places", "event");
        assertRejected("Second Battle of Tripoli Harbor",
                "battlefields,historic,historical_places", "event");
        assertRejected("1st Battle of Tripoli Harbor",
                "battlefields,historic,historical_places", "event");
        assertRejected("Action of 1 August 1801",
                "battlefields,historic,historical_places", "event");
        var farAway = candidate("Far Museum", "museums", 42.3, 12.5, "3");
        assertEquals("location", OpenTripMapAttractionService.isRealLandmark(
                farAway, ROME, null, null, null, null).reason());
    }

    @Test
    void keepsRealMuseumsBeachesAndArchaeologicalPlaces() {
        assertAccepted("Capitoline Museums", "museums", "museum");
        assertAccepted("Ostia Beach", "beaches", "beach");
        assertAccepted("Ostia Antica", "archaeology,historic", "historical");
    }

    private static void assertRejected(String name, String kinds, String reason) {
        var result = OpenTripMapAttractionService.isRealLandmark(
                candidate(name, kinds, 41.9, 12.5, "3"),
                ROME, null, null, null, null);
        assertFalse(result.accepted(), name);
        assertEquals(reason, result.reason(), name);
    }

    private static void assertAccepted(String name, String kinds, String category) {
        var result = OpenTripMapAttractionService.isRealLandmark(
                candidate(name, kinds, 41.9, 12.5, "3"),
                ROME, null, null, null, null);
        assertTrue(result.accepted(), name);
        assertEquals(category, result.category(), name);
    }

    private static OpenTripMapAttractionService.Candidate candidate(
            String name, String kinds, double latitude, double longitude, String rate) {
        return new OpenTripMapAttractionService.Candidate(
                "N12345", name, kinds, latitude, longitude, rate,
                null, null, "https://images.example/place.jpg", null,
                null, null, Map.of());
    }

    private static String pantheonDetails() {
        return """
                {
                  "xid":"N111",
                  "name":"Pantheon",
                  "kinds":"historic",
                  "rate":"3",
                  "point":{"lat":41.8986,"lon":12.4769},
                  "image":"https://images.example/pantheon.jpg"
                }
                """;
    }

    private static OpenTripMapAttractionService service(
            String key, RestClient.Builder builder) {
        return new OpenTripMapAttractionService(
                key, false, false, builder.build());
    }
}
