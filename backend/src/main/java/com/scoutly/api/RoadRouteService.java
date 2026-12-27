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

    static Map<String, Object> straightLine(List<double[]> points) {
        Map<String, Object> result = new LinkedHashMap<>();
        result.put("points", points.stream().map(p -> List.of(p[0], p[1])).toList());
        result.put("source", "straight_line");
        return result;
    }
}
