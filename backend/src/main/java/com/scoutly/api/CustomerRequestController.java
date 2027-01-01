package com.scoutly.api;

import com.fasterxml.jackson.core.type.TypeReference;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.scoutly.api.PassportDataEncryptionService.Sealed;
import jakarta.servlet.http.HttpServletRequest;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.http.CacheControl;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;
import org.springframework.web.multipart.MultipartFile;
import org.springframework.web.server.ResponseStatusException;

import java.io.IOException;
import java.math.BigDecimal;
import java.time.LocalDate;
import java.time.ZoneId;
import java.time.format.DateTimeParseException;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/**
 * Requests an administrator approves or rejects: passports customers add to
 * their account, and trips they ask for. A trip request needs neither a
 * passport nor a payment; it is paid after its approval. Passports are stored sealed. SecurityConfig and the
 * tables' policies keep the admin paths to administrators.
 */
@RestController
@RequestMapping("/api")
public class CustomerRequestController {
    static final String NOT_INSTALLED = "ADMIN_REQUESTS_NOT_INSTALLED";
    static final String NOT_PAYABLE = "TRIP_REQUEST_NOT_PAYABLE";
    private static final ZoneId LIBYA = ZoneId.of("Africa/Tripoli");
    private static final int LISTED = 200;
    static final String DETAILS = "passport-request";
    static final String PHOTO = "passport-request-photo";
    private static final Logger LOG = LoggerFactory.getLogger(CustomerRequestController.class);
    private static final ObjectMapper JSON = new ObjectMapper();
    private static final List<String> PASSPORT_FIELDS = List.of(
            "full_name", "nationality", "passport_number", "date_of_birth", "passport_expiry");
    private static final String PASSPORT_COLUMNS = """
            r.id, r.user_id, r.key_id, r.sealed_details,
            r.full_name, r.nationality, r.passport_number,
            r.date_of_birth::text AS date_of_birth, r.passport_expiry::text AS passport_expiry,
            COALESCE(r.sealed_photo, r.photo) IS NOT NULL AS has_photo, r.status, r.review_note,
            r.created_at::text AS created_at
            """;
    /** Approved, not paid yet and still ahead; false until payments of requests are installed. */
    private static final String PAYABLE = """
            (r.status = 'approved' AND jsonb_exists(to_jsonb(r), 'paid_at')
                AND to_jsonb(r) ->> 'paid_at' IS NULL AND r.price_per_person > 0
                AND r.start_date >= (NOW() AT TIME ZONE 'Africa/Tripoli')::date)
            """;
    private static final String TRIP_COLUMNS = """
            r.id, r.offer_id, r.offer_title, r.offer_title_ar, r.price_per_person,
            r.duration_nights, r.start_date::text AS start_date, r.travelers, r.phone, r.note,
            r.status, r.review_note, r.created_at::text AS created_at,
            to_jsonb(r) ->> 'paid_at' AS paid_at,
            (to_jsonb(r) ->> 'paid_amount')::numeric AS paid_amount,
            to_jsonb(r) ->> 'paid_currency' AS paid_currency,
            """ + PAYABLE + " AS payable ";

    private final JdbcTemplate jdbc;
    private final PassportDataEncryptionService encryption;
    private final ApiController payments;

    public CustomerRequestController(
            JdbcTemplate jdbc, PassportDataEncryptionService encryption,
            ApiController payments) {
        this.jdbc = jdbc;
        this.encryption = encryption;
        this.payments = payments;
    }

    // ── Customer ─────────────────────────────────────────────────────────

    @GetMapping("/passport-requests")
    public Map<String, Object> myPassports(HttpServletRequest request) {
        requirePassportsInstalled();
        return Map.of("requests", readable(encryption, DETAILS, jdbc.queryForList(
                "SELECT " + PASSPORT_COLUMNS + " FROM passport_requests r"
                        + " WHERE r.user_id = ? ORDER BY r.id DESC LIMIT 20", userId(request))));
    }

    /** Only impossible values are refused here; the administrator judges the rest. */
    @PostMapping("/passport-requests")
    @ResponseStatus(HttpStatus.CREATED)
    @Transactional
    public Map<String, Object> addPassport(
            @RequestParam Map<String, String> form,
            @RequestParam(value = "photo", required = false) MultipartFile photo,
            HttpServletRequest request) throws IOException {
        requirePassportsInstalled();
        long owner = userId(request);
        String name = required(form, "full_name", 255);
        String nationality = required(form, "nationality", 100);
        String number = required(form, "passport_number", 30);
        LocalDate born = date(form, "date_of_birth");
        LocalDate expiry = date(form, "passport_expiry");
        if (!born.isBefore(today()) || born.isBefore(today().minusYears(120))) {
            throw invalid("date_of_birth is not valid");
        }
        byte[] content = photo == null || photo.isEmpty() ? null : photo.getBytes();
        String type = content == null ? null : ProfilePhotoStorage.imageType(content);
        if (content != null && type == null) throw invalid("PASSPORT_PHOTO_TYPE");
        Sealed details = encryption.seal(owner, DETAILS, JSON.writeValueAsBytes(Map.of(
                "full_name", name, "nationality", nationality, "passport_number", number,
                "date_of_birth", born.toString(), "passport_expiry", expiry.toString())));
        return created(jdbc.queryForList("""
                INSERT INTO passport_requests (user_id, key_id, sealed_details,
                    photo_type, sealed_photo)
                VALUES (?, ?, ?, ?, ?)
                ON CONFLICT DO NOTHING RETURNING id
                """, Long.class, owner, details.keyId(), details.data(), type,
                content == null ? null : encryption.seal(owner, PHOTO, content).data()),
                "PASSPORT_REQUEST_PENDING");
    }

    @GetMapping("/trip-requests")
    public Map<String, Object> myTrips(HttpServletRequest request) {
        requireInstalled();
        return Map.of("requests", jdbc.queryForList(
                "SELECT " + TRIP_COLUMNS + " FROM trip_requests r"
                        + " WHERE r.user_id = ? ORDER BY r.id DESC LIMIT " + LISTED,
                userId(request)));
    }

    @PostMapping("/trip-requests")
    @ResponseStatus(HttpStatus.CREATED)
    @Transactional
    public Map<String, Object> requestTrip(
            @RequestBody Map<String, Object> body, HttpServletRequest request) {
        requireInstalled();
        String offer = required(body, "offer_id", 64);
        LocalDate start = date(body, "start_date");
        if (start.isBefore(today()) || start.isAfter(today().plusYears(2))) {
            throw invalid("start_date must be within the next two years");
        }
        if (!(body.get("travelers") instanceof Integer travelers)
                || travelers < 1 || travelers > 20) {
            throw invalid("travelers must be between 1 and 20");
        }
        String phone = required(body, "phone", 32);
        if (!phone.matches("\\+?[0-9 ()-]{6,32}")) throw invalid("phone is not valid");
        String note = text(body, "note", 500);
        if (jdbc.queryForObject("SELECT COUNT(*) FROM offers WHERE id = ? AND is_active",
                Integer.class, offer) == 0) {
            throw new ResponseStatusException(HttpStatus.NOT_FOUND, "Offer not found");
        }
        // The price customers see: the linked flight's current price and the hotel nights,
        // or the offer's one price when it is not split.
        return created(jdbc.queryForList("""
                INSERT INTO trip_requests (user_id, offer_id, offer_title, offer_title_ar,
                    price_per_person, duration_nights, start_date, travelers, phone, note)
                SELECT ?, o.id, o.title, COALESCE(to_jsonb(o)->>'title_ar', ''),
                       COALESCE(NULLIF(COALESCE(f.price, o.flight_price_per_person)
                           + o.hotel_price_per_night * o.duration_nights, 0),
                           o.price_per_person),
                       o.duration_nights, ?, ?, ?, ?
                FROM offers o LEFT JOIN partner_listings f
                    ON f.id = (to_jsonb(o)->>'flight_listing_id')::bigint
                WHERE o.id = ?
                ON CONFLICT DO NOTHING RETURNING id
                """, Long.class, userId(request), start, travelers, phone, note, offer),
                "TRIP_REQUEST_PENDING");
    }

    /** What the customer owes for a request, in dollars; refused when it cannot be paid. */
    static BigDecimal payableTotal(JdbcTemplate jdbc, long id, long customer) {
        List<BigDecimal> total = jdbc.queryForList(
                "SELECT r.price_per_person * r.travelers FROM trip_requests r"
                        + " WHERE r.id = ? AND r.user_id = ? AND " + PAYABLE,
                BigDecimal.class, id, customer);
        if (total.isEmpty()) {
            throw new ResponseStatusException(HttpStatus.CONFLICT, NOT_PAYABLE);
        }
        return total.getFirst();
    }

    /**
     * Settles an approved request with the given payment, or with one opened
     * for it earlier. Without any it answers that it is not paid, and the app
     * opens the checkout: the customer is never asked to pay twice.
     */
    @PostMapping("/trip-requests/{id}/pay")
    @Transactional
    public Map<String, Object> payTrip(
            @PathVariable long id, @RequestBody Map<String, Object> body,
            HttpServletRequest request) {
        requireInstalled();
        long customer = userId(request);
        List<Map<String, Object>> rows = jdbc.queryForList("""
                SELECT r.status, r.price_per_person * r.travelers AS total,
                       jsonb_exists(to_jsonb(r), 'paid_at') AS installed,
                       to_jsonb(r) ->> 'paid_at' AS paid_at
                FROM trip_requests r WHERE r.id = ? AND r.user_id = ?
                """, id, customer);
        if (rows.isEmpty()) {
            throw new ResponseStatusException(HttpStatus.NOT_FOUND, "Request not found");
        }
        Map<String, Object> trip = rows.getFirst();
        if (trip.get("paid_at") != null) return Map.of("paid", true);
        if (!Boolean.TRUE.equals(trip.get("installed")) || !"approved".equals(trip.get("status"))) {
            throw new ResponseStatusException(HttpStatus.CONFLICT, NOT_PAYABLE);
        }
        Long attempt = body.get("payment_attempt_id") instanceof Number given
                ? Long.valueOf(given.longValue()) : payments.paidForTripRequest(id, request);
        if (attempt == null) return Map.of("paid", false);
        Map<String, Object> payment = payments.usePaymentForTripRequest(
                attempt, customer, id, (BigDecimal) trip.get("total"));
        if (jdbc.update("""
                UPDATE trip_requests SET payment_attempt_id = ?, paid_at = NOW(),
                    paid_amount = ?, paid_currency = ?
                WHERE id = ? AND user_id = ? AND status = 'approved' AND paid_at IS NULL
                """, attempt, payment.get("amount"), payment.get("currency"), id, customer) == 0) {
            throw new ResponseStatusException(HttpStatus.CONFLICT, NOT_PAYABLE);
        }
        notify(customer, "trip-request-paid-" + id, "booking",
                "Payment received", "تم استلام دفعتك",
                "Your payment for \"" + title(id, false) + "\" was received.",
                "تم استلام دفعتك لرحلة «" + title(id, true) + "».");
        return Map.of("paid", true);
    }

    // ── Administrator ────────────────────────────────────────────────────

    /** How many requests of each kind wait for a decision. */
    @GetMapping("/admin/requests/pending")
    public Map<String, Object> pending() {
        return Map.of(
                "trips", pending("trip_requests"),
                "passports", pending("passport_requests"),
                "visas", pending("visa_applications"));
    }

    @GetMapping("/admin/passport-requests")
    public Map<String, Object> passports(HttpServletRequest request) {
        requirePassportsInstalled();
        LOG.info("Passport access: admin {} listed the passport requests", userId(request));
        return Map.of("requests", readable(encryption, DETAILS, jdbc.queryForList("SELECT " + PASSPORT_COLUMNS + """
                    , u.name AS customer_name, u.email AS customer_email,
                    u.phone AS customer_phone
                FROM passport_requests r JOIN users u ON u.id = r.user_id
                ORDER BY (r.status = 'pending') DESC, r.id DESC LIMIT
                """ + " " + LISTED)));
    }

    @GetMapping("/admin/passport-requests/{id}/photo")
    public ResponseEntity<byte[]> passportPhoto(
            @PathVariable long id, HttpServletRequest request) {
        requirePassportsInstalled();
        List<Map<String, Object>> rows = jdbc.queryForList(
                "SELECT user_id, key_id, photo_type, photo, sealed_photo FROM passport_requests"
                        + " WHERE id = ? AND COALESCE(sealed_photo, photo) IS NOT NULL", id);
        if (rows.isEmpty()) {
            throw new ResponseStatusException(HttpStatus.NOT_FOUND, "Photo not found");
        }
        byte[] photo = photo(encryption, rows.getFirst());
        LOG.info("Passport access: admin {} opened the photo of request {}", userId(request), id);
        return ResponseEntity.ok().cacheControl(CacheControl.noStore())
                .contentType(MediaType.parseMediaType((String) rows.getFirst().get("photo_type")))
                .body(photo);
    }

    @GetMapping("/admin/trip-requests")
    public Map<String, Object> trips() {
        requireInstalled();
        return Map.of("requests", jdbc.queryForList("SELECT " + TRIP_COLUMNS + """
                    , u.name AS customer_name, u.email AS customer_email,
                    COALESCE((SELECT p.status FROM passport_requests p
                              WHERE p.user_id = r.user_id ORDER BY p.id DESC LIMIT 1),
                             'none') AS passport_status
                FROM trip_requests r JOIN users u ON u.id = r.user_id
                ORDER BY (r.status = 'pending') DESC, r.id DESC LIMIT
                """ + " " + LISTED));
    }

    @PostMapping("/admin/passport-requests/{id}/approve")
    @Transactional
    public Map<String, Object> approvePassport(@PathVariable long id, HttpServletRequest request) {
        long customer = decide("passport_requests", id, "approved", null, request);
        notify(customer, "passport-" + id, "booking",
                "Passport approved", "تم قبول جواز سفرك",
                "Your passport details were approved.", "تمت الموافقة على بيانات جواز سفرك.");
        return Map.of("status", "approved");
    }

    @PostMapping("/admin/passport-requests/{id}/reject")
    @Transactional
    public Map<String, Object> rejectPassport(
            @PathVariable long id, @RequestBody Map<String, Object> body,
            HttpServletRequest request) {
        String note = text(body, "note", 500);
        if (note.isEmpty()) throw invalid("REVIEW_REASON_REQUIRED");
        long customer = decide("passport_requests", id, "rejected", note, request);
        notify(customer, "passport-" + id, "cancel",
                "Passport not accepted", "لم يُقبل جواز سفرك",
                "Reason: " + note, "السبب: " + note);
        return Map.of("status", "rejected");
    }

    @PostMapping("/admin/trip-requests/{id}/approve")
    @Transactional
    public Map<String, Object> approveTrip(@PathVariable long id, HttpServletRequest request) {
        long customer = decide("trip_requests", id, "approved", null, request);
        boolean payable = Boolean.TRUE.equals(jdbc.queryForObject(
                "SELECT " + PAYABLE + " FROM trip_requests r WHERE r.id = ?", Boolean.class, id));
        notify(customer, "trip-request-" + id, "booking",
                "Trip request approved", "تمت الموافقة على رحلتك",
                "Your request for \"" + title(id, false) + "\" was approved."
                        + (payable ? " Pay now from \"My trip requests\"."
                            : " The administrator will contact you to complete the payment."),
                "تمت الموافقة على طلبك لرحلة «" + title(id, true) + "»."
                        + (payable ? " ادفع الآن من «طلبات رحلاتي»."
                            : " ستتواصل معك الإدارة لإتمام الدفع."));
        return Map.of("status", "approved");
    }

    @PostMapping("/admin/trip-requests/{id}/reject")
    @Transactional
    public Map<String, Object> rejectTrip(
            @PathVariable long id, @RequestBody Map<String, Object> body,
            HttpServletRequest request) {
        String note = text(body, "note", 500);
        long customer = decide("trip_requests", id, "rejected",
                note.isEmpty() ? null : note, request);
        notify(customer, "trip-request-" + id, "cancel",
                "Trip request declined", "لم تُقبل رحلتك",
                "Your request for \"" + title(id, false) + "\" was declined."
                        + (note.isEmpty() ? "" : " Reason: " + note),
                "لم يُقبل طلبك لرحلة «" + title(id, true) + "»."
                        + (note.isEmpty() ? "" : " السبب: " + note));
        return Map.of("status", "rejected");
    }

    // ── Helpers ──────────────────────────────────────────────────────────

    /** One passport that cannot be opened must not hide the others. */
    static List<Map<String, Object>> readable(PassportDataEncryptionService encryption,
                                              String field, List<Map<String, Object>> rows) {
        return rows.stream().map(row -> {
            Map<String, Object> shown = new LinkedHashMap<>(row);
            try {
                shown.putAll(passport(encryption, field, row));
            } catch (ResponseStatusException exception) {
                if (exception.getStatusCode() == HttpStatus.SERVICE_UNAVAILABLE) throw exception;
                LOG.error("The passport of {} {} cannot be opened with the configured keys",
                        field, row.get("id"));
                PASSPORT_FIELDS.forEach(name -> shown.put(name, ""));
                shown.put("unreadable", true);
            }
            shown.keySet().removeAll(List.of("user_id", "key_id", "sealed_details"));
            return shown;
        }).toList();
    }

    /** The passport in a row, sealed or stored before passports were sealed. */
    static Map<String, String> passport(PassportDataEncryptionService encryption,
                                        String field, Map<String, Object> row) {
        if (row.get("sealed_details") instanceof byte[] sealed) {
            try {
                return JSON.readValue(encryption.open(((Number) row.get("user_id")).longValue(),
                        field, new Sealed((String) row.get("key_id"), sealed)),
                        new TypeReference<>() { });
            } catch (IOException exception) {
                throw new IllegalStateException("Sealed passport is not valid JSON");
            }
        }
        Map<String, String> passport = new LinkedHashMap<>();
        PASSPORT_FIELDS.forEach(name -> passport.put(name, (String) row.get(name)));
        return passport;
    }

    static byte[] photo(PassportDataEncryptionService encryption, Map<String, Object> row) {
        return row.get("sealed_photo") instanceof byte[] sealed
                ? encryption.open(((Number) row.get("user_id")).longValue(), PHOTO,
                        new Sealed((String) row.get("key_id"), sealed))
                : (byte[]) row.get("photo");
    }

    /** Whether a table can keep sealed passports. */
    static Boolean sealsPassports(JdbcTemplate jdbc, String table) {
        return jdbc.queryForObject("""
                SELECT EXISTS (SELECT 1 FROM pg_attribute
                    WHERE attrelid = to_regclass('public.%s')
                      AND attname = 'key_id' AND NOT attisdropped)
                """.formatted(table), Boolean.class);
    }

    private void requirePassportsInstalled() {
        if (!Boolean.TRUE.equals(sealsPassports(jdbc, "passport_requests"))) {
            throw new ResponseStatusException(HttpStatus.CONFLICT, NOT_INSTALLED);
        }
    }

    /** Decides a waiting request once; returns whose it is. */
    private long decide(String table, long id, String status, String note,
                        HttpServletRequest request) {
        boolean passport = "passport_requests".equals(table);
        if (passport) requirePassportsInstalled(); else requireInstalled();
        // A passport picture is not kept once it was looked at.
        String clear = passport ? ", photo = NULL, sealed_photo = NULL, photo_type = NULL" : "";
        List<Long> owner = jdbc.queryForList("UPDATE " + table
                + " SET status = ?, review_note = ?, reviewed_by = ?, reviewed_at = NOW()" + clear
                + " WHERE id = ? AND status = 'pending' RETURNING user_id",
                Long.class, status, note, userId(request), id);
        if (!owner.isEmpty()) return owner.getFirst();
        boolean exists = jdbc.queryForObject(
                "SELECT COUNT(*) FROM " + table + " WHERE id = ?", Integer.class, id) > 0;
        throw exists
                ? new ResponseStatusException(HttpStatus.CONFLICT, "REQUEST_ALREADY_REVIEWED")
                : new ResponseStatusException(HttpStatus.NOT_FOUND, "Request not found");
    }

    private void notify(long customer, String key, String kind, String titleEn, String titleAr,
                        String bodyEn, String bodyAr) {
        jdbc.update("""
                INSERT INTO user_notifications
                    (user_id, event_key, kind, title_en, title_ar, body_en, body_ar)
                VALUES (?, ?, ?, ?, ?, ?, ?)
                """, customer, key, kind, titleEn, titleAr, bodyEn, bodyAr);
    }

    private String title(long id, boolean arabic) {
        return jdbc.queryForObject("SELECT " + (arabic
                ? "COALESCE(NULLIF(offer_title_ar, ''), offer_title)" : "offer_title")
                + " FROM trip_requests WHERE id = ?", String.class, id);
    }

    private int pending(String table) {
        if (!exists(table)) return 0;
        return jdbc.queryForObject("SELECT COUNT(*) FROM " + table + " WHERE status = 'pending'",
                Integer.class);
    }

    private static Map<String, Object> created(List<Long> ids, String alreadyPending) {
        if (ids.isEmpty()) throw new ResponseStatusException(HttpStatus.CONFLICT, alreadyPending);
        return Map.of("id", ids.getFirst());
    }

    /** Asked first: a failed query would abort the request's transaction. */
    private boolean exists(String table) {
        return Boolean.TRUE.equals(jdbc.queryForObject(
                "SELECT to_regclass('public." + table + "') IS NOT NULL", Boolean.class));
    }

    private void requireInstalled() {
        if (!exists("trip_requests")) {
            throw new ResponseStatusException(HttpStatus.CONFLICT, NOT_INSTALLED);
        }
    }

    private static long userId(HttpServletRequest request) {
        if (request.getAttribute("authUserId") instanceof Number number) return number.longValue();
        throw new ResponseStatusException(HttpStatus.UNAUTHORIZED, "Unauthenticated");
    }

    private static LocalDate today() {
        return LocalDate.now(LIBYA);
    }

    private static String text(Map<String, ?> body, String key, int max) {
        String value = body.get(key) == null ? "" : body.get(key).toString().trim();
        if (value.length() > max) throw invalid(key + " must be " + max + " characters or fewer");
        return value;
    }

    private static String required(Map<String, ?> body, String key, int max) {
        String value = text(body, key, max);
        if (value.isEmpty()) throw invalid(key + " is required");
        return value;
    }

    private static LocalDate date(Map<String, ?> body, String key) {
        try {
            return LocalDate.parse(required(body, key, 10));
        } catch (DateTimeParseException exception) {
            throw invalid(key + " must be a date (YYYY-MM-DD)");
        }
    }

    private static ResponseStatusException invalid(String reason) {
        return new ResponseStatusException(HttpStatus.UNPROCESSABLE_ENTITY, reason);
    }
}
