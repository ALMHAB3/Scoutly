package com.scoutly.api;

import com.fasterxml.jackson.databind.JsonNode;
import java.time.Duration;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.stream.Collectors;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.MediaType;
import org.springframework.http.client.SimpleClientHttpRequestFactory;
import org.springframework.stereotype.Service;
import org.springframework.web.client.RestClient;

/**
 * Driving routes that follow the road network, from an OSRM server
 * (the public demo server by default; set OSRM_BASE_URL for your own).
 * When routing is unavailable the straight line between the points is
 * returned so maps still show a route.
 */
@Service
public class RoadRouteService {
    private static final Logger LOG = LoggerFactory.getLogger(RoadRouteService.class);
    static final int MAX_POINTS = 25;
    private static final int CACHE_SIZE = 500;

    private final RestClient client;
    private final Map<String, Map<String, Object>> cache =
            new LinkedHashMap<>(64, 0.75f, true) {
                @Override
                protected boolean removeEldestEntry(
                        Map.Entry<String, Map<String, Object>> eldest) {
                    return size() > CACHE_SIZE;
                }
            };

    private final Map<String, TravelTable> tables =
            new LinkedHashMap<>(64, 0.75f, true) {
                @Override
                protected boolean removeEldestEntry(Map.Entry<String, TravelTable> eldest) {
                    return size() > CACHE_SIZE;
                }
            };

    @Autowired
    public RoadRouteService(
            @Value("${routing.osrm-base-url:https://router.project-osrm.org}") String baseUrl) {
        this(RestClient.builder().baseUrl(baseUrl).requestFactory(requestFactory()).build());
    }

    /** A slow routing server must not hold the request; the straight line is used. */
    private static SimpleClientHttpRequestFactory requestFactory() {
        SimpleClientHttpRequestFactory factory = new SimpleClientHttpRequestFactory();
        factory.setConnectTimeout(Duration.ofSeconds(3));
        factory.setReadTimeout(Duration.ofSeconds(5));
        return factory;
    }

    RoadRouteService(RestClient client) {
        this.client = client;
    }

    /** points are (latitude, longitude) pairs, in travel order. */
    public Map<String, Object> drivingRoute(List<double[]> points) {
        String key = points.stream()
                .map(p -> String.format(java.util.Locale.ROOT, "%.5f,%.5f", p[0], p[1]))
                .collect(Collectors.joining(";"));
        synchronized (cache) {
            Map<String, Object> cached = cache.get(key);
            if (cached != null) return cached;
        }
        Map<String, Object> result;
        try {
            String coordinates = points.stream()
                    .map(p -> String.format(java.util.Locale.ROOT, "%.6f,%.6f", p[1], p[0]))
                    .collect(Collectors.joining(";"));
            JsonNode body = client.get()
                    // Commas and semicolons are OSRM separators and must stay
                    // unencoded, so the validated numbers are concatenated.
                    .uri("/route/v1/driving/" + coordinates
                            + "?overview=full&geometries=geojson")
                    .accept(MediaType.APPLICATION_JSON)
                    .retrieve()
                    .body(JsonNode.class);
            result = parseOsrm(body);
        } catch (RuntimeException exception) {
            LOG.warn("Road routing unavailable ({}); using a straight line",
                    exception.getClass().getSimpleName());
            result = null;
        }
        if (result == null) return straightLine(points);
        synchronized (cache) {
            cache.put(key, result);
        }
        return result;
    }

    /** Converts an OSRM route response; null when it holds no usable route. */
    static Map<String, Object> parseOsrm(JsonNode body) {
        if (body == null || !"Ok".equals(body.path("code").asText())) return null;
        JsonNode route = body.path("routes").path(0);
        JsonNode coordinates = route.path("geometry").path("coordinates");
        if (!coordinates.isArray() || coordinates.size() < 2) return null;
        List<List<Double>> line = new ArrayList<>(coordinates.size());
        for (JsonNode coordinate : coordinates) {
            if (!coordinate.isArray() || coordinate.size() < 2) return null;
            // GeoJSON order is [longitude, latitude].
            line.add(List.of(coordinate.get(1).asDouble(), coordinate.get(0).asDouble()));
        }
        Map<String, Object> result = new LinkedHashMap<>();
        result.put("points", line);
        result.put("distance_meters", route.path("distance").asDouble());
        result.put("duration_seconds", route.path("duration").asDouble());
        result.put("source", "osrm");
        result.put("attribution", "Routes © OpenStreetMap contributors, OSRM");
        return result;
    }

    /**
     * Driving times and distances between all points: [from][to]. The source is
     * "osrm", or "estimated" when they were calculated from the distance.
     */
    record TravelTable(double[][] seconds, double[][] meters, String source) {
        String attribution() {
            return "osrm".equals(source)
                    ? "Routes © OpenStreetMap contributors, OSRM" : null;
        }
    }

    /** Roads are longer than the straight line. */
    static final double ROAD_FACTOR = 1.35;
    /** An assumed average for city streets and short country roads. */
    static final double ASSUMED_KMH = 40;
    static final int MAX_TABLE_POINTS = 60;

    /** points are (latitude, longitude) pairs. */
    TravelTable travelTable(List<double[]> points) {
        if (points.size() > MAX_TABLE_POINTS) return estimatedTable(points);
        String coordinates = points.stream()
                .map(p -> String.format(java.util.Locale.ROOT, "%.6f,%.6f", p[1], p[0]))
                .collect(Collectors.joining(";"));
        synchronized (tables) {
            TravelTable cached = tables.get(coordinates);
            if (cached != null) return cached;
        }
        TravelTable table = null;
        try {
            table = parseTable(client.get()
                    .uri("/table/v1/driving/" + coordinates + "?annotations=duration,distance")
                    .accept(MediaType.APPLICATION_JSON)
                    .retrieve()
                    .body(JsonNode.class), points.size());
        } catch (RuntimeException exception) {
            LOG.warn("Road travel times unavailable ({}); estimating them",
                    exception.getClass().getSimpleName());
        }
        if (table == null) return estimatedTable(points);
        synchronized (tables) {
            tables.put(coordinates, table);
        }
        return table;
    }

    /** Null unless every pair of points has a time and a distance. */
    static TravelTable parseTable(JsonNode body, int size) {
        if (body == null || !"Ok".equals(body.path("code").asText())) return null;
        double[][] seconds = matrix(body.path("durations"), size);
        double[][] meters = matrix(body.path("distances"), size);
        return seconds == null || meters == null
                ? null : new TravelTable(seconds, meters, "osrm");
    }

    private static double[][] matrix(JsonNode rows, int size) {
        if (rows.size() != size) return null;
        double[][] matrix = new double[size][size];
        for (int from = 0; from < size; from++) {
            if (rows.get(from).size() != size) return null;
            for (int to = 0; to < size; to++) {
                JsonNode value = rows.get(from).get(to);
                if (!value.isNumber()) return null;
                matrix[from][to] = value.asDouble();
            }
        }
        return matrix;
    }

    static TravelTable estimatedTable(List<double[]> points) {
        int size = points.size();
        double[][] seconds = new double[size][size];
        double[][] meters = new double[size][size];
        for (int from = 0; from < size; from++) {
            for (int to = 0; to < size; to++) {
                meters[from][to] = ROAD_FACTOR * LibyanPlaces.meters(
                        points.get(from)[0], points.get(from)[1],
                        points.get(to)[0], points.get(to)[1]);
                seconds[from][to] = meters[from][to] / (ASSUMED_KMH / 3.6);
            }
        }
        return new TravelTable(seconds, meters, "estimated");
    }

    static Map<String, Object> straightLine(List<double[]> points) {
        Map<String, Object> result = new LinkedHashMap<>();
        result.put("points", points.stream().map(p -> List.of(p[0], p[1])).toList());
        result.put("source", "straight_line");
        return result;
    }
}
