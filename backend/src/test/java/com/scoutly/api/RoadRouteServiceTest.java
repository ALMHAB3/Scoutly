package com.scoutly.api;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.springframework.test.web.client.match.MockRestRequestMatchers.requestTo;
import static org.springframework.test.web.client.response.MockRestResponseCreators.withServerError;
import static org.springframework.test.web.client.response.MockRestResponseCreators.withSuccess;

import com.fasterxml.jackson.databind.ObjectMapper;
import java.util.List;
import java.util.Map;
import org.junit.jupiter.api.Test;
import org.springframework.http.MediaType;
import org.springframework.test.web.client.MockRestServiceServer;
import org.springframework.web.client.RestClient;
import org.springframework.web.server.ResponseStatusException;

class RoadRouteServiceTest {
    private static final String OSRM_OK = """
            {"code":"Ok","routes":[{"distance":10450.5,"duration":812.3,
             "geometry":{"type":"LineString","coordinates":
               [[13.1913,32.8872],[13.2201,32.8890],[13.2760,32.8949]]}}]}
            """;

    @Test
    void followsTheRoadGeometryFromOsrm() {
        RestClient.Builder builder = RestClient.builder().baseUrl("https://osrm.test");
        MockRestServiceServer server = MockRestServiceServer.bindTo(builder).build();
        server.expect(requestTo(
                "https://osrm.test/route/v1/driving/13.191300,32.887200;13.276000,32.894900"
                        + "?overview=full&geometries=geojson"))
                .andRespond(withSuccess(OSRM_OK, MediaType.APPLICATION_JSON));
        RoadRouteService service = new RoadRouteService(builder.build());

        Map<String, Object> route = service.drivingRoute(List.of(
                new double[] {32.8872, 13.1913}, new double[] {32.8949, 13.2760}));

        assertEquals("osrm", route.get("source"));
        List<?> points = (List<?>) route.get("points");
        assertEquals(3, points.size());
        assertEquals(List.of(32.8890, 13.2201), points.get(1));
        assertEquals(10450.5, route.get("distance_meters"));
        // A second request for the same points is served from the cache.
        service.drivingRoute(List.of(
                new double[] {32.8872, 13.1913}, new double[] {32.8949, 13.2760}));
        server.verify();
    }

    @Test
    void fallsBackToAStraightLineWhenRoutingFails() {
        RestClient.Builder builder = RestClient.builder().baseUrl("https://osrm.test");
        MockRestServiceServer server = MockRestServiceServer.bindTo(builder).build();
        server.expect(requestTo(org.hamcrest.Matchers.startsWith("https://osrm.test/route")))
                .andRespond(withServerError());
        RoadRouteService service = new RoadRouteService(builder.build());

        Map<String, Object> route = service.drivingRoute(List.of(
                new double[] {32.1, 20.0}, new double[] {32.2, 20.1}));

        assertEquals("straight_line", route.get("source"));
        assertEquals(List.of(List.of(32.1, 20.0), List.of(32.2, 20.1)), route.get("points"));
    }

    @Test
    void rejectsUnusableOsrmResponses() throws Exception {
        ObjectMapper json = new ObjectMapper();
        assertNull(RoadRouteService.parseOsrm(json.readTree("{\"code\":\"NoRoute\"}")));
        assertNull(RoadRouteService.parseOsrm(null));
    }

    @Test
    void validatesThePointsParameter() {
        assertEquals(2, RouteController.parsePoints("32.88,13.19;32.89,13.27").size());
        assertThrows(ResponseStatusException.class,
                () -> RouteController.parsePoints("32.88,13.19"));
        assertThrows(ResponseStatusException.class,
                () -> RouteController.parsePoints("91,13;32,13"));
        assertThrows(ResponseStatusException.class,
                () -> RouteController.parsePoints("a,b;c,d"));
    }

    @Test
    void readsTravelTimesBetweenAllPointsOnce() {
        RestClient.Builder builder = RestClient.builder().baseUrl("https://osrm.test");
        MockRestServiceServer server = MockRestServiceServer.bindTo(builder).build();
        server.expect(requestTo("https://osrm.test/table/v1/driving/15.092500,32.375400;"
                        + "15.096730,32.376670?annotations=duration,distance"))
                .andRespond(withSuccess("""
                        {"code":"Ok","durations":[[0,90.5],[80,0]],
                         "distances":[[0,700],[650.5,0]]}
                        """, MediaType.APPLICATION_JSON));
        RoadRouteService service = new RoadRouteService(builder.build());
        List<double[]> points = List.of(
                new double[] {32.3754, 15.0925}, new double[] {32.37667, 15.09673});

        RoadRouteService.TravelTable table = service.travelTable(points);

        assertEquals("osrm", table.source());
        assertEquals(90.5, table.seconds()[0][1]);
        assertEquals(650.5, table.meters()[1][0]);
        service.travelTable(points);
        server.verify();
    }

    @Test
    void estimatesTravelTimesWhenRoutingFailsOrIsIncomplete() throws Exception {
        RestClient.Builder builder = RestClient.builder().baseUrl("https://osrm.test");
        MockRestServiceServer server = MockRestServiceServer.bindTo(builder).build();
        server.expect(requestTo(org.hamcrest.Matchers.startsWith("https://osrm.test/table")))
                .andRespond(withServerError());
        RoadRouteService.TravelTable table = new RoadRouteService(builder.build())
                .travelTable(List.of(new double[] {32.0, 15.0}, new double[] {32.1, 15.0}));

        assertEquals("estimated", table.source());
        double straight = LibyanPlaces.meters(32.0, 15.0, 32.1, 15.0);
        assertEquals(straight * RoadRouteService.ROAD_FACTOR, table.meters()[0][1], 1e-6);
        assertEquals(table.meters()[0][1] / (RoadRouteService.ASSUMED_KMH / 3.6),
                table.seconds()[0][1], 1e-6);
        // One pair without a road makes the whole table unusable.
        assertNull(RoadRouteService.parseTable(new ObjectMapper().readTree("""
                {"code":"Ok","durations":[[0,null],[80,0]],"distances":[[0,700],[650,0]]}
                """), 2));
    }
}
