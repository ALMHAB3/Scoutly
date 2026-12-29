package com.scoutly.api;

import java.math.BigDecimal;
import java.time.LocalDate;
import java.time.format.DateTimeParseException;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.UUID;

import jakarta.servlet.http.HttpServletRequest;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;
import org.springframework.web.server.ResponseStatusException;

/**
 * Request-only booking flow for estimate-based tour offers. This does not
 * reserve inventory, create a booking, or collect payment.
 */
@RestController
@RequestMapping("/api")
public class OfferBookingRequestController {
    private final JdbcTemplate jdbc;

    public OfferBookingRequestController(JdbcTemplate jdbc) {
        this.jdbc = jdbc;
    }

    @PostMapping("/offer-booking-requests")
    @Transactional
    public ResponseEntity<?> create(
            @RequestBody Map<String, Object> body,
            HttpServletRequest request) {
        long userId = requireUserId(request);
        String offerId = text(body.get("offer_id")).trim();
        if (offerId.isBlank() || offerId.length() > 64) {
            throw invalid("offer_id is required");
        }

        LocalDate travelDate;
        try {
            travelDate = LocalDate.parse(text(body.get("preferred_travel_date")));
        } catch (DateTimeParseException exception) {
            throw invalid("preferred_travel_date must use YYYY-MM-DD");
        }
        if (travelDate.isBefore(LocalDate.now())) {
            throw invalid("preferred_travel_date cannot be in the past");
        }

        int travelers = integer(body.get("travelers"), 0);
        if (travelers < 1 || travelers > 10) {
            throw invalid("travelers must be between 1 and 10");
        }
        String customerNote = text(body.get("customer_note")).trim();
        if (customerNote.length() > 1000) {
            throw invalid("customer_note must not exceed 1000 characters");
        }

        Map<String, Object> offer;
        try {
            offer = jdbc.queryForMap("""
                    SELECT o.id, o.title, o.title_ar, o.city_ar, o.location,
                           o.image_url, o.price_per_person
                    FROM public.offers o
                    JOIN public.offer_catalog_metadata metadata
                      ON metadata.offer_id = o.id
                    WHERE o.id = ? AND o.is_active = TRUE
                      AND o.flight_listing_id IS NULL
                      AND (LOWER(metadata.badge) LIKE '%estimated%'
                           OR metadata.badge LIKE '%تقديري%')
                    """, offerId);
        } catch (org.springframework.dao.EmptyResultDataAccessException exception) {
            throw new ResponseStatusException(
                    HttpStatus.NOT_FOUND, "Estimated offer is unavailable");
        }

        String title = text(offer.get("title"));
        String titleAr = text(offer.get("title_ar"));
        String location = firstNonBlank(text(offer.get("city_ar")),
                text(offer.get("location")));
        BigDecimal estimatedPrice = decimal(offer.get("price_per_person"));
        String reference = "OR-" + UUID.randomUUID().toString()
                .replace("-", "").substring(0, 8).toUpperCase(Locale.ROOT);

        Map<String, Object> created = jdbc.queryForMap("""
                WITH inserted AS (
                    INSERT INTO public.offer_booking_requests
                        (reference, user_id, offer_id, offer_title, offer_title_ar,
                         offer_location, offer_image_url, estimated_price_usd,
                         preferred_travel_date, travelers, customer_note)
                    VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                    ON CONFLICT (user_id, offer_id, preferred_travel_date)
                        WHERE status = 'pending'
                    DO NOTHING
                    RETURNING id, reference, offer_id, offer_title, offer_title_ar,
                              offer_location, offer_image_url, estimated_price_usd,
                              preferred_travel_date, travelers, customer_note, status,
                              confirmed_price_usd, admin_note, created_at
                )
                SELECT * FROM inserted
                UNION ALL
                SELECT id, reference, offer_id, offer_title, offer_title_ar,
                       offer_location, offer_image_url, estimated_price_usd,
                       preferred_travel_date, travelers, customer_note, status,
                       confirmed_price_usd, admin_note, created_at
                FROM public.offer_booking_requests
                WHERE user_id = ? AND offer_id = ?
                  AND preferred_travel_date = ? AND status = 'pending'
                  AND NOT EXISTS (SELECT 1 FROM inserted)
                LIMIT 1
                """,
                reference, userId, offerId, title, titleAr, location,
                text(offer.get("image_url")), estimatedPrice, travelDate,
                travelers, customerNote, userId, offerId, travelDate);
        return ResponseEntity.status(HttpStatus.CREATED)
                .body(Map.of("request", created));
    }

    @GetMapping("/offer-booking-requests")
    @Transactional(readOnly = true)
    public Map<String, Object> mine(HttpServletRequest request) {
        long userId = requireUserId(request);
        return Map.of("requests", jdbc.queryForList("""
                SELECT id, reference, offer_id, offer_title, offer_title_ar,
                       offer_location, offer_image_url, estimated_price_usd,
                       preferred_travel_date, travelers, customer_note, status,
                       confirmed_price_usd, admin_note, created_at
                FROM public.offer_booking_requests
                WHERE user_id = ?
                ORDER BY created_at DESC, id DESC
                """, userId));
    }

    @GetMapping("/admin/offer-booking-requests")
    @Transactional(readOnly = true)
    public Map<String, Object> all(HttpServletRequest request) {
        requireAdminId(request);
        return Map.of("requests", jdbc.queryForList("""
                SELECT r.id, r.reference, r.offer_id, r.offer_title,
                       r.offer_title_ar, r.offer_location, r.offer_image_url,
                       r.estimated_price_usd, r.preferred_travel_date,
                       r.travelers, r.customer_note, r.status,
                       r.confirmed_price_usd, r.admin_note, r.created_at,
                       r.reviewed_at, u.name AS customer_name,
                       u.email AS customer_email, u.phone AS customer_phone
                FROM public.offer_booking_requests r
                JOIN public.users u ON u.id = r.user_id
                ORDER BY CASE r.status WHEN 'pending' THEN 0 ELSE 1 END,
                         r.created_at DESC, r.id DESC
                """));
    }

    @PutMapping("/admin/offer-booking-requests/{id}")
    @Transactional
    public Map<String, Object> review(
            @PathVariable long id,
            @RequestBody Map<String, Object> body,
            HttpServletRequest request) {
        long adminId = requireAdminId(request);
        String status = text(body.get("status")).trim();
        if (!status.equals("availability_confirmed")
                && !status.equals("unavailable")) {
            throw invalid("status must be availability_confirmed or unavailable");
        }

        BigDecimal confirmedPrice = null;
        if (status.equals("availability_confirmed")) {
            confirmedPrice = decimal(body.get("confirmed_price_usd"));
            if (confirmedPrice == null || confirmedPrice.signum() <= 0) {
                throw invalid("confirmed_price_usd must be greater than zero");
            }
            confirmedPrice = confirmedPrice.setScale(2, java.math.RoundingMode.HALF_UP);
        }
        String adminNote = text(body.get("admin_note")).trim();
        if (adminNote.length() > 1000) {
            throw invalid("admin_note must not exceed 1000 characters");
        }

        List<Map<String, Object>> rows = jdbc.queryForList("""
                UPDATE public.offer_booking_requests
                SET status = ?, confirmed_price_usd = ?, admin_note = ?,
                    reviewed_by = ?, reviewed_at = NOW(), updated_at = NOW()
                WHERE id = ? AND status = 'pending'
                RETURNING id, reference, status, confirmed_price_usd, admin_note
                """, status, confirmedPrice, adminNote, adminId, id);
        if (rows.isEmpty()) {
            throw new ResponseStatusException(
                    HttpStatus.CONFLICT, "Request was not found or was already reviewed");
        }
        Map<String, Object> result = new LinkedHashMap<>();
        result.put("request", rows.getFirst());
        return result;
    }

    private long requireUserId(HttpServletRequest request) {
        Object userId = request.getAttribute("authUserId");
        if (!(userId instanceof Number number)) {
            throw new ResponseStatusException(HttpStatus.UNAUTHORIZED, "Unauthenticated");
        }
        return number.longValue();
    }

    private long requireAdminId(HttpServletRequest request) {
        long userId = requireUserId(request);
        String role = jdbc.queryForObject(
                "SELECT role FROM public.users WHERE id = ?", String.class, userId);
        if (!"admin".equalsIgnoreCase(role)) {
            throw new ResponseStatusException(
                    HttpStatus.FORBIDDEN, "Administrator access required");
        }
        return userId;
    }

    private static ResponseStatusException invalid(String message) {
        return new ResponseStatusException(HttpStatus.BAD_REQUEST, message);
    }

    private static String text(Object value) {
        return value == null ? "" : value.toString();
    }

    private static String firstNonBlank(String first, String second) {
        return first.isBlank() ? second : first;
    }

    private static int integer(Object value, int fallback) {
        try {
            return new BigDecimal(text(value)).intValueExact();
        } catch (ArithmeticException | NumberFormatException exception) {
            return fallback;
        }
    }

    private static BigDecimal decimal(Object value) {
        if (value == null || text(value).isBlank()) return null;
        try {
            return new BigDecimal(text(value));
        } catch (NumberFormatException exception) {
            throw invalid("A valid numeric price is required");
        }
    }
}
