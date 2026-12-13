package com.scoutly.api;

import java.math.BigDecimal;
import java.math.RoundingMode;
import java.time.LocalDate;
import java.time.OffsetDateTime;
import java.time.format.DateTimeParseException;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Set;
import java.util.UUID;

import com.fasterxml.jackson.databind.ObjectMapper;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;
import org.springframework.web.server.ResponseStatusException;

import jakarta.servlet.http.HttpServletRequest;

/**
 * Confirms a Scoutly AI travel package in one go: re-prices every item from
 * live inventory, takes one (simulated) payment for the whole package, books
 * each service with the existing booking logic and records a parent package
 * booking. All or nothing, and idempotent per package_id.
 */
@RestController
@RequestMapping("/api")
public class PackageController {
    private static final Logger LOG = LoggerFactory.getLogger(PackageController.class);
    private static final ObjectMapper JSON = new ObjectMapper();
    private static final Set<String> ITEM_TYPES = Set.of("flight", "hotel", "car", "visa");
    private static final BigDecimal PRICE_TOLERANCE = new BigDecimal("0.01");
    /** Converted payments may differ slightly from the USD total through rounding. */
    private static final BigDecimal PAYMENT_TOLERANCE = new BigDecimal("0.01");

    private final JdbcTemplate jdbc;
    private final ApiController bookings;
    private final ZenTravelTools travelTools;
    private final AppSettingsService appSettings;
    private final ExchangeRateService exchangeRates;

    public PackageController(
            JdbcTemplate jdbc,
            ApiController bookings,
            ZenTravelTools travelTools,
            AppSettingsService appSettings,
            ExchangeRateService exchangeRates) {
        this.jdbc = jdbc;
        this.bookings = bookings;
        this.travelTools = travelTools;
        this.appSettings = appSettings;
        this.exchangeRates = exchangeRates;
    }

    record Item(String type, String ref, String summary, BigDecimal quoted,
                Map<String, Object> details) {}

    @PostMapping("/packages/confirm")
    @Transactional(rollbackFor = Exception.class)
    public ResponseEntity<?> confirm(
            @RequestBody Map<String, Object> body,
            HttpServletRequest request) {
        long userId = requireUserId(request);
        Map<String, Object> pkg = map(body.get("package"));
        String packageId = text(pkg.get("package_id")).trim();
        try {
            UUID.fromString(packageId);
        } catch (IllegalArgumentException exception) {
            throw invalid("package.package_id must be the id of a proposed package");
        }
        List<Item> items = items(pkg.get("items"));

        // Serialize confirmations of the same account, then answer repeats
        // of an already confirmed package with the original result.
        jdbc.queryForList("SELECT id FROM users WHERE id = ? FOR UPDATE", userId);
        ResponseEntity<?> existing = existingConfirmation(userId, packageId);
        if (existing != null) return existing;

        // 1. Live prices. Never charge a price the user did not see.
        Pricing pricing = price(items);
        if (pricing.problem() != null) return pricing.problem();
        BigDecimal liveTotal = pricing.total();
        List<BigDecimal> livePrices = pricing.prices();

        // 2. One payment for the whole package (simulator). A package with
        //    nothing to pay (a visa request without a configured fee) needs none.
        Map<String, Object> payment = bookings.lockPackagePayment(body, userId);
        if (payment == null && liveTotal.signum() > 0 && bookings.paymentLedgerAvailable()) {
            throw new ResponseStatusException(HttpStatus.PAYMENT_REQUIRED, "PAYMENT_REQUIRED");
        }

        // 3. Book every service with the existing booking rules.
        String reference = "PK-" + UUID.randomUUID().toString()
                .substring(0, 8).toUpperCase(Locale.ROOT);
        List<Map<String, Object>> created = new ArrayList<>();
        BigDecimal total = BigDecimal.ZERO;
        OffsetDateTime startsAt = null;
        OffsetDateTime endsAt = null;
        List<Map<String, Object>> flightRequests = list(body.get("flights"));
        int flightIndex = 0;
        Map<String, Object> visaRequest = null;
        for (int index = 0; index < items.size(); index++) {
            Item item = items.get(index);
            Map<String, Object> booked = switch (item.type()) {
                case "flight" -> bookFlight(userId, item,
                        flightIndex < flightRequests.size()
                                ? flightRequests.get(flightIndex++) : Map.of());
                case "hotel", "car" -> bookStayOrCar(userId, item, reference, index);
                default -> bookVisaRequest(userId, item, livePrices.get(index),
                        map(body.get("visa")), reference, packageId);
            };
            created.add(booked);
            if ("visa".equals(item.type())) visaRequest = booked;
            BigDecimal price = (BigDecimal) booked.get("price");
            if (price != null) total = total.add(price);
            OffsetDateTime from = (OffsetDateTime) booked.remove("starts_at");
            OffsetDateTime to = (OffsetDateTime) booked.remove("ends_at");
            if (from != null && (startsAt == null || from.isBefore(startsAt))) startsAt = from;
            if (to != null && (endsAt == null || to.isAfter(endsAt))) endsAt = to;
        }
        total = total.setScale(2, RoundingMode.HALF_UP);

        // 4. The payment must cover the final total (it can include seat fees).
        if (payment != null && !covers(payment, total)) {
            throw new ResponseStatusException(HttpStatus.CONFLICT, "PAYMENT_AMOUNT_MISMATCH");
        }

        // 5. Parent package booking, linked once to the payment.
        if (startsAt == null) startsAt = OffsetDateTime.now();
        if (endsAt == null || !endsAt.isAfter(startsAt)) endsAt = startsAt.plusDays(1);
        Map<String, Object> details = new LinkedHashMap<>();
        details.put("package_id", packageId);
        details.put("source", "scoutly_ai");
        details.put("items", created);
        details.put("travelers", pkg.get("travelers"));
        details.put("end_date", endsAt.toString());
        if (visaRequest != null) details.put("visa", visaRequest);
        ApiController.PaidDisplay paid = ApiController.paidDisplay(body);
        if (paid != null) {
            details.put("booking_currency", paid.currency());
            details.put("booking_display_amount", paid.amount());
        }
        boolean arabic = "ar".equalsIgnoreCase(text(body.get("language")));
        String title = arabic ? "باقة Scoutly AI" : "Scoutly AI travel package";
        String subtitle = String.join(" · ", created.stream()
                .map(entry -> text(entry.get("summary"))).limit(3).toList());
        if (subtitle.length() > 250) subtitle = subtitle.substring(0, 250);
        Long packageBookingId = jdbc.queryForObject("""
                INSERT INTO bookings
                    (user_id, type, status, total_amount, title, subtitle, "date", price,
                     ref_code, details, created_at, updated_at)
                VALUES (?, 'package', 'upcoming', ?, ?, ?, ?, ?, ?, CAST(? AS JSONB), NOW(), NOW())
                RETURNING id
                """, Long.class,
                userId, total, title, subtitle, startsAt, total, reference, json(details));
        if (payment != null) {
            bookings.linkPackagePayment(((Number) payment.get("id")).longValue(), userId,
                    packageBookingId);
        }

        // 6. One notification for the package.
        bookings.notifyPackageBooking(userId, packageBookingId, reference,
                "Your travel package (" + created.size() + " services) is confirmed. Reference: "
                        + reference + ".",
                "تم تأكيد باقتك السياحية (" + created.size() + " خدمات). رقم الحجز: "
                        + reference + ".");

        return ResponseEntity.status(HttpStatus.CREATED)
                .body(confirmation(packageBookingId, reference, total, created));
    }

    /**
     * Re-prices a proposed package without booking or charging anything, so
     * the app can show changed prices before the user pays.
     */
    @PostMapping("/packages/quote")
    @Transactional(readOnly = true)
    public ResponseEntity<?> quote(
            @RequestBody Map<String, Object> body,
            HttpServletRequest request) {
        requireUserId(request);
        List<Item> items = items(map(body.get("package")).get("items"));
        Pricing pricing = price(items);
        if (pricing.problem() != null) return pricing.problem();
        Map<String, Object> result = new LinkedHashMap<>();
        result.put("currency", ZenTravelTools.CURRENCY);
        result.put("total", pricing.total());
        result.put("unchanged", true);
        return ResponseEntity.ok(result);
    }

    record Pricing(BigDecimal total, List<BigDecimal> prices, ResponseEntity<?> problem) {}

    private Pricing price(List<Item> items) {
        List<Map<String, Object>> changes = new ArrayList<>();
        BigDecimal liveTotal = BigDecimal.ZERO;
        List<BigDecimal> livePrices = new ArrayList<>();
        for (Item item : items) {
            BigDecimal live;
            try {
                live = livePrice(item);
            } catch (ResponseStatusException exception) {
                return new Pricing(null, null, ResponseEntity.status(HttpStatus.CONFLICT).body(Map.of(
                        "message", "PACKAGE_ITEM_UNAVAILABLE",
                        "type", item.type(),
                        "detail", exception.getReason() == null ? "" : exception.getReason())));
            }
            // A flight, stay or car is always sold at a price. A zero or
            // negative live price means bad listing data, and booking it
            // would let the package skip payment.
            if (!"visa".equals(item.type()) && (live == null || live.signum() <= 0)) {
                return new Pricing(null, null, ResponseEntity.status(HttpStatus.CONFLICT).body(Map.of(
                        "message", "PACKAGE_ITEM_UNAVAILABLE",
                        "type", item.type(),
                        "detail", "The listing has no valid price")));
            }
            livePrices.add(live);
            if (live != null) liveTotal = liveTotal.add(live);
            if (!samePrice(item.quoted(), live)) {
                Map<String, Object> change = new LinkedHashMap<>();
                change.put("type", item.type());
                change.put("ref", item.ref());
                change.put("price_before", item.quoted());
                change.put("price", live);
                changes.add(change);
            }
        }
        liveTotal = liveTotal.setScale(2, RoundingMode.HALF_UP);
        if (!changes.isEmpty()) {
            Map<String, Object> conflict = new LinkedHashMap<>();
            conflict.put("message", "PACKAGE_PRICE_CHANGED");
            conflict.put("currency", ZenTravelTools.CURRENCY);
            conflict.put("total", liveTotal);
            conflict.put("items", changes);
            return new Pricing(liveTotal, livePrices,
                    ResponseEntity.status(HttpStatus.CONFLICT).body(conflict));
        }
        return new Pricing(liveTotal, livePrices, null);
    }

    // ── Items and live prices ────────────────────────────────────────────

    private List<Item> items(Object raw) {
        List<Map<String, Object>> entries = list(raw);
        if (entries.isEmpty() || entries.size() > 5) {
            throw invalid("A package needs 1 to 5 items");
        }
        Map<String, Integer> counts = new LinkedHashMap<>();
        List<Item> items = new ArrayList<>();
        for (Map<String, Object> entry : entries) {
            String type = text(entry.get("type")).trim().toLowerCase(Locale.ROOT);
            if (!ITEM_TYPES.contains(type)) throw invalid("Unsupported package item: " + type);
            int count = counts.merge(type, 1, Integer::sum);
            if (count > ("flight".equals(type) ? 2 : 1)) {
                throw invalid("A package holds at most two flights and one hotel, car and visa");
            }
            Object price = entry.get("price");
            items.add(new Item(type, text(entry.get("ref")), text(entry.get("summary")),
                    price == null ? null : decimal(price, "price"), map(entry.get("details"))));
        }
        return items;
    }

    private BigDecimal livePrice(Item item) {
        Map<String, Object> d = item.details();
        return switch (item.type()) {
            case "flight" -> bookings.quoteFlight(
                    listingId(d), text(d.get("seat_class")).isBlank()
                            ? "economy" : text(d.get("seat_class")),
                    integer(d.get("passengers"), "passengers"));
            case "hotel" -> bookings.quotePartnerListing(listingId(d), "hotel",
                    ZenTravelTools.at(date(d.get("check_in"), "check_in"), 14),
                    ZenTravelTools.at(date(d.get("check_out"), "check_out"), 12));
            case "car" -> bookings.quotePartnerListing(listingId(d), "car",
                    ZenTravelTools.at(date(d.get("pickup_date"), "pickup_date"), 10),
                    ZenTravelTools.at(date(d.get("dropoff_date"), "dropoff_date"), 10));
            default -> travelTools.visaFee();
        };
    }

    static boolean samePrice(BigDecimal quoted, BigDecimal live) {
        if (quoted == null || live == null) return quoted == null && live == null;
        return quoted.subtract(live).abs().compareTo(PRICE_TOLERANCE) < 0;
    }

    // ── Booking each service ─────────────────────────────────────────────

    private Map<String, Object> bookFlight(
            long userId, Item item, Map<String, Object> request) {
        Map<String, Object> d = item.details();
        long listingId = listingId(d);
        Map<String, Object> body = new LinkedHashMap<>();
        body.put("flight_id", Long.toString(listingId));
        body.put("seats", request.get("seats"));
        body.put("seat_class", text(d.get("seat_class")).isBlank() ? "economy" : d.get("seat_class"));
        // Passenger details are passed through exactly as in the flight flow.
        if (request.get("passengers") != null) body.put("passengers", request.get("passengers"));
        List<?> seats = request.get("seats") instanceof List<?> list ? list : List.of();
        if (seats.size() != integer(d.get("passengers"), "passengers")) {
            throw invalid("Choose one seat for each flight traveler");
        }
        Map<String, Object> response = created(bookings.flightBookingForPackage(userId, body));
        Map<?, ?> booking = (Map<?, ?>) response.get("booking");
        Map<String, Object> entry = entry(item);
        entry.put("trip_id", response.get("trip_id"));
        entry.put("reference", booking.get("reference"));
        entry.put("seats", booking.get("seats"));
        entry.put("price", new BigDecimal(text(booking.get("total_price"))));
        entry.put("starts_at", parseDateTime(d.get("departure_time")));
        entry.put("ends_at", parseDateTime(d.get("arrival_time")));
        return entry;
    }

    private Map<String, Object> bookStayOrCar(
            long userId, Item item, String reference, int index) {
        Map<String, Object> d = item.details();
        boolean hotel = "hotel".equals(item.type());
        OffsetDateTime start = hotel
                ? ZenTravelTools.at(date(d.get("check_in"), "check_in"), 14)
                : ZenTravelTools.at(date(d.get("pickup_date"), "pickup_date"), 10);
        OffsetDateTime end = hotel
                ? ZenTravelTools.at(date(d.get("check_out"), "check_out"), 12)
                : ZenTravelTools.at(date(d.get("dropoff_date"), "dropoff_date"), 10);
        Map<String, Object> body = new LinkedHashMap<>();
        body.put("type", item.type());
        body.put("title", text(d.get("name")).isBlank() ? item.summary() : d.get("name"));
        body.put("subtitle", text(d.get("city")));
        body.put("date", start.toString());
        body.put("end_date", end.toString());
        body.put("partner_listing_id", listingId(d));
        body.put("ref_code", reference + "-" + (index + 1));
        if (hotel) body.put("rooms", 1);
        if (d.get("image_url") != null) body.put("image_url", d.get("image_url"));
        Map<String, Object> response = created(bookings.bookingForPackage(userId, body));
        Map<?, ?> booking = (Map<?, ?>) response.get("booking");
        Map<String, Object> entry = entry(item);
        entry.put("booking_id", booking.get("id"));
        entry.put("reference", reference + "-" + (index + 1));
        entry.put("price", new BigDecimal(text(booking.get("price"))));
        entry.put("starts_at", start);
        entry.put("ends_at", end);
        return entry;
    }

    /**
     * Scoutly has no visa provider: the visa item is a Libyan visa assistance
     * request with status "requested". No visa document, no approval, and a
     * fee only when package.visa.libya.fee is configured.
     */
    private Map<String, Object> bookVisaRequest(
            long userId, Item item, BigDecimal fee, Map<String, Object> applicant,
            String reference, String packageId) {
        String name = bounded(applicant.get("applicant_name"), 255);
        String nationality = bounded(applicant.get("nationality"), 100);
        Map<String, Object> details = new LinkedHashMap<>();
        details.put("package_id", packageId);
        details.put("country", LibyaScope.COUNTRY_CODE);
        details.put("applicant_name", name);
        details.put("nationality", nationality);
        details.put("fee", fee);
        details.put("fee_configured", fee != null);
        Long id = jdbc.queryForObject("""
                INSERT INTO bookings
                    (user_id, type, status, total_amount, title, subtitle, "date", price,
                     ref_code, details, created_at, updated_at)
                VALUES (?, 'visa', 'requested', ?, ?, ?, NOW(), ?, ?, CAST(? AS JSONB), NOW(), NOW())
                RETURNING id
                """, Long.class,
                userId, fee == null ? BigDecimal.ZERO : fee,
                "Libyan visa assistance request", name.isBlank() ? "Libya" : name,
                fee == null ? BigDecimal.ZERO : fee, reference + "-VISA", json(details));
        Map<String, Object> entry = entry(item);
        entry.put("booking_id", id);
        entry.put("reference", reference + "-VISA");
        entry.put("status", "requested");
        entry.put("price", fee);
        entry.put("fee_configured", fee != null);
        return entry;
    }

    private static Map<String, Object> entry(Item item) {
        Map<String, Object> entry = new LinkedHashMap<>();
        entry.put("type", item.type());
        entry.put("summary", item.summary());
        entry.put("status", "upcoming");
        return entry;
    }

    private static Map<String, Object> created(ResponseEntity<?> response) {
        if (response.getStatusCode().value() != 201 || !(response.getBody() instanceof Map<?, ?> body)) {
            String message = response.getBody() instanceof Map<?, ?> error
                    ? text(error.get("message")) : "";
            throw new ResponseStatusException(
                    HttpStatus.valueOf(response.getStatusCode().value() >= 400
                            ? response.getStatusCode().value() : 409),
                    message.isBlank() ? "A package item could not be booked" : message);
        }
        Map<String, Object> result = new LinkedHashMap<>();
        body.forEach((key, value) -> result.put(text(key), value));
        return result;
    }

    // ── Idempotency and payment ──────────────────────────────────────────

    private ResponseEntity<?> existingConfirmation(long userId, String packageId) {
        List<Map<String, Object>> rows = jdbc.queryForList("""
                SELECT id, ref_code, price, details::text AS details
                FROM bookings
                WHERE user_id = ? AND type = 'package'
                  AND details ->> 'package_id' = ?
                ORDER BY id LIMIT 1
                """, userId, packageId);
        if (rows.isEmpty()) return null;
        Map<String, Object> row = rows.getFirst();
        List<Map<String, Object>> items = List.of();
        try {
            Map<?, ?> details = JSON.readValue(text(row.get("details")), Map.class);
            items = list(details.get("items"));
        } catch (com.fasterxml.jackson.core.JsonProcessingException exception) {
            LOG.warn("Unreadable package details for booking {}", row.get("id"));
        }
        Map<String, Object> body = confirmation(((Number) row.get("id")).longValue(),
                text(row.get("ref_code")), new BigDecimal(text(row.get("price"))), items);
        body.put("already_confirmed", true);
        return ResponseEntity.ok(body);
    }

    private static Map<String, Object> confirmation(
            long packageBookingId, String reference, BigDecimal total,
            List<Map<String, Object>> items) {
        Map<String, Object> body = new LinkedHashMap<>();
        body.put("package_booking_id", packageBookingId);
        body.put("reference", reference);
        body.put("currency", ZenTravelTools.CURRENCY);
        body.put("total", total);
        body.put("bookings", items);
        body.put("is_simulation", true);
        return body;
    }

    /** Whether the simulated payment covers the USD total, after currency conversion. */
    boolean covers(Map<String, Object> payment, BigDecimal totalUsd) {
        BigDecimal amount = new BigDecimal(text(payment.get("amount")));
        String currency = text(payment.get("currency")).trim().toUpperCase(Locale.ROOT);
        BigDecimal perUsd;
        if ("USD".equals(currency)) {
            perUsd = BigDecimal.ONE;
        } else if ("LYD".equals(currency)) {
            perUsd = appSettings.lydPerUsd();
        } else {
            Object rates = exchangeRates.latest().get("rates");
            Object rate = rates instanceof Map<?, ?> map ? map.get(currency) : null;
            if (rate == null) return false;
            perUsd = new BigDecimal(rate.toString());
        }
        if (perUsd == null || perUsd.signum() <= 0) return false;
        BigDecimal amountUsd = amount.divide(perUsd, 6, RoundingMode.HALF_UP);
        BigDecimal required = totalUsd.multiply(BigDecimal.ONE.subtract(PAYMENT_TOLERANCE));
        return amountUsd.compareTo(required) >= 0;
    }

    // ── Helpers ──────────────────────────────────────────────────────────

    private static String json(Object value) {
        try {
            return JSON.writeValueAsString(value);
        } catch (com.fasterxml.jackson.core.JsonProcessingException exception) {
            throw new IllegalStateException(exception);
        }
    }

    private static long listingId(Map<String, Object> details) {
        Object raw = details.get("listing_id");
        try {
            return raw instanceof Number number ? number.longValue() : Long.parseLong(text(raw));
        } catch (NumberFormatException exception) {
            throw invalid("Each package item needs its listing_id");
        }
    }

    private static int integer(Object raw, String field) {
        try {
            int value = raw instanceof Number number ? number.intValue() : Integer.parseInt(text(raw));
            if (value < 1 || value > 9) throw new NumberFormatException();
            return value;
        } catch (NumberFormatException exception) {
            throw invalid(field + " must be between 1 and 9");
        }
    }

    private static LocalDate date(Object raw, String field) {
        try {
            return LocalDate.parse(text(raw).trim());
        } catch (DateTimeParseException exception) {
            throw invalid(field + " must use YYYY-MM-DD");
        }
    }

    private static OffsetDateTime parseDateTime(Object raw) {
        String value = text(raw).trim();
        if (value.isEmpty()) return null;
        try {
            return OffsetDateTime.parse(value);
        } catch (DateTimeParseException exception) {
            try {
                return java.time.LocalDateTime.parse(value).atOffset(java.time.ZoneOffset.UTC);
            } catch (DateTimeParseException ignored) {
                return null;
            }
        }
    }

    private static BigDecimal decimal(Object raw, String field) {
        try {
            return new BigDecimal(text(raw).trim());
        } catch (NumberFormatException exception) {
            throw invalid(field + " must be a number");
        }
    }

    private static String bounded(Object raw, int max) {
        String value = text(raw).trim();
        return value.length() > max ? value.substring(0, max) : value;
    }

    @SuppressWarnings("unchecked")
    private static Map<String, Object> map(Object raw) {
        if (!(raw instanceof Map<?, ?> map)) return Map.of();
        Map<String, Object> result = new LinkedHashMap<>();
        map.forEach((key, value) -> result.put(text(key), value));
        return result;
    }

    private static List<Map<String, Object>> list(Object raw) {
        if (!(raw instanceof List<?> list)) return List.of();
        List<Map<String, Object>> result = new ArrayList<>();
        for (Object value : list) result.add(map(value));
        return result;
    }

    private static String text(Object value) {
        return value == null ? "" : value.toString();
    }

    private static ResponseStatusException invalid(String message) {
        return new ResponseStatusException(HttpStatus.UNPROCESSABLE_ENTITY, message);
    }

    private static long requireUserId(HttpServletRequest request) {
        Object userId = request.getAttribute("authUserId");
        if (!(userId instanceof Number number)) {
            throw new ResponseStatusException(HttpStatus.UNAUTHORIZED, "Unauthenticated");
        }
        return number.longValue();
    }
}
