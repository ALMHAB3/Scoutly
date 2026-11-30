package com.scoutly.api;

import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import org.springframework.http.HttpStatus;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;
import org.springframework.web.server.ResponseStatusException;

@RestController
public class RouteController {
    private final RoadRouteService routes;

    public RouteController(RoadRouteService routes) {
        this.routes = routes;
    }

    /**
     * Road-following driving route through the given points.
     * points: "lat,lon;lat,lon;..." (2 to 25 points, in travel order).
     */
    @GetMapping("/api/routes/driving")
    public Map<String, Object> driving(@RequestParam String points) {
        return routes.drivingRoute(parsePoints(points));
    }

    static List<double[]> parsePoints(String raw) {
        String[] parts = raw == null ? new String[0] : raw.trim().split(";");
        if (parts.length < 2 || parts.length > RoadRouteService.MAX_POINTS) {
            throw invalid();
        }
        List<double[]> points = new ArrayList<>(parts.length);
        for (String part : parts) {
            String[] values = part.split(",");
            if (values.length != 2) throw invalid();
            try {
                double latitude = Double.parseDouble(values[0].trim());
                double longitude = Double.parseDouble(values[1].trim());
                if (!Double.isFinite(latitude) || !Double.isFinite(longitude)
                        || latitude < -90 || latitude > 90
                        || longitude < -180 || longitude > 180) {
                    throw invalid();
                }
                points.add(new double[] {latitude, longitude});
            } catch (NumberFormatException exception) {
                throw invalid();
            }
        }
        return points;
    }

    private static ResponseStatusException invalid() {
        return new ResponseStatusException(HttpStatus.BAD_REQUEST,
                "points must be 2 to " + RoadRouteService.MAX_POINTS
                        + " \"lat,lon\" pairs separated by ';'");
    }
}
