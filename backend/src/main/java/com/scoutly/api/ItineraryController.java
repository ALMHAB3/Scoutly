package com.scoutly.api;

import jakarta.servlet.http.HttpServletRequest;
import java.time.Duration;
import java.util.Map;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.http.HttpStatus;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RestController;
import org.springframework.web.server.ResponseStatusException;

/** Day plans for signed-in customers. Works without any AI key. */
@RestController
public class ItineraryController {
    /** Each plan can ask the shared public routing server for a table of travel times. */
    static final int PLANS_PER_HOUR = 30;

    private final ItineraryService itineraries;
    private final ApiController.HourlyLimiter hourly =
            new ApiController.HourlyLimiter(PLANS_PER_HOUR);
    private SharedRateLimiter sharedLimits;

    public ItineraryController(ItineraryService itineraries) {
        this.itineraries = itineraries;
    }

    @Autowired(required = false)
    void setSharedRateLimiter(SharedRateLimiter sharedLimits) {
        this.sharedLimits = sharedLimits;
    }

    @PostMapping("/api/itineraries/plan")
    public Map<String, Object> plan(
            @RequestBody Map<String, Object> body, HttpServletRequest request) {
        if (!(request.getAttribute("authUserId") instanceof Number user)) {
            throw new ResponseStatusException(HttpStatus.UNAUTHORIZED, "Unauthenticated");
        }
        String key = Long.toString(user.longValue());
        if (!hourly.tryAcquire(key) || sharedLimits != null && !sharedLimits.tryAcquire(
                "itinerary-hour", key, Duration.ofHours(1), PLANS_PER_HOUR)) {
            throw new ResponseStatusException(
                    HttpStatus.TOO_MANY_REQUESTS, "ITINERARY_LIMIT_REACHED");
        }
        return itineraries.plan(itineraries.prepare(user.longValue(), body));
    }
}
