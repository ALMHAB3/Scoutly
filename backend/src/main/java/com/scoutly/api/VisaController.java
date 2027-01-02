package com.scoutly.api;

import java.security.SecureRandom;
import java.time.LocalDate;
import java.time.format.DateTimeParseException;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Set;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.dao.DataAccessException;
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
import org.springframework.web.bind.annotation.RestController;
import org.springframework.web.multipart.MultipartFile;
import org.springframework.web.server.ResponseStatusException;

import jakarta.servlet.http.HttpServletRequest;

/**
 * Libyan visa applications. Customers apply and follow their applications;
 * administrators forward requests to the Ministry and then upload the
 * Ministry's official approval document (or record a rejection). Approval
 * records the visa number, validity window, uploaded approval document, and
 * prepaid SIM (eSIM) activation code for calls and mobile internet in Libya.
 * Passports and approval documents are stored sealed.
 */
@RestController
@RequestMapping("/api")
public class VisaController {
    private static final Logger LOG = LoggerFactory.getLogger(VisaController.class);
    static final String MIGRATION_REQUIRED =
            "Visa storage migrations 20261130_visa_applications, 20261212_visa_ministry_workflow,"
                    + " 20261215_visa_types, 20261215_visa_residence,"
                    + " 20261229_visa_passport_encryption and 20261229_visa_document_encryption"
                    + " are required";
    static final String DETAILS = "visa-application";
    private static final String OWN_DOCUMENTS = "/visa/applications";
    private static final String ALL_DOCUMENTS = "/admin/visa-applications";
    static final String DOCUMENT = "visa-approval-document";
    static final Set<String> PURPOSES = Set.of("tourism", "business", "family", "other");
    private static final Set<String> STATUSES =
            Set.of("pending", "submitted_to_ministry", "approved", "rejected");
    static final Set<String> VISA_TYPES = Set.of("visit_single", "family_reunification", "work",
            "business_single_1m", "single_3m", "multiple_6m", "multiple_12m");

    private static final int MAX_STAY_DAYS = 365;
    // No 0/O/1/I so codes are easy to read and type.
    private static final char[] CODE_ALPHABET =
            "ABCDEFGHJKLMNPQRSTUVWXYZ23456789".toCharArray();
    private static final String COLUMNS = """
            id, user_id, key_id, sealed_details, reference, full_name, nationality, residence,
            date_of_birth::text AS date_of_birth, passport_number,
            passport_expiry::text AS passport_expiry, email, phone, arrival_date, stay_days,
            purpose, visa_type, referral_reference, status,
            ministry_reference, submitted_to_ministry_at,
            visa_number, valid_from, valid_until,
            (sealed_document IS NOT NULL OR approval_document_url IS NOT NULL) AS has_document,
            approval_document_name, esim_activation_code, esim_plan,
            review_note, reviewed_at, created_at
            """;

    private final JdbcTemplate jdbc;
    private final PassportDataEncryptionService encryption;
    private final SecureRandom random = new SecureRandom();
    private final String esimPlan;
    private final VisaDocumentStorage documentStorage;
    private final CustomerInbox inbox;

    public VisaController(
            JdbcTemplate jdbc,
            PassportDataEncryptionService encryption,
            @Value("${visa.esim-plan:Libya prepaid SIM · 20 GB internet + 100 local minutes · 30 days}")
                    String esimPlan,
            VisaDocumentStorage documentStorage,
            CustomerInbox inbox) {
        this.jdbc = jdbc;
        this.encryption = encryption;
        this.esimPlan = esimPlan;
        this.documentStorage = documentStorage;
        this.inbox = inbox;
    }

    // ── Customer ─────────────────────────────────────────────────────────

    @GetMapping("/visa/applications")
    public Map<String, Object> myApplications(HttpServletRequest request) {
        long userId = requireUserId(request);
        requireTable();
        List<Map<String, Object>> rows = jdbc.queryForList(
                "SELECT " + COLUMNS + " FROM public.visa_applications"
                        + " WHERE user_id = ? ORDER BY created_at DESC, id DESC",
                userId);
        return Map.of("applications", payloads(rows, OWN_DOCUMENTS));
    }

    @GetMapping("/visa/applications/{id}/document")
    public ResponseEntity<byte[]> myDocument(@PathVariable long id, HttpServletRequest request) {
        long userId = requireUserId(request);
        requireTable();
        return document(" WHERE id = ? AND user_id = ?", id, userId);
    }

    @PostMapping("/visa/applications")
    @Transactional
    public ResponseEntity<Map<String, Object>> apply(
            @RequestBody Map<String, Object> body,
            HttpServletRequest request) {
        long userId = requireUserId(request);
        requireTable();
        String fullName = bounded(body.get("full_name"), "full_name", 255);
        String nationality = bounded(body.get("nationality"), "nationality", 100);
        if (LibyaScope.isLibya(nationality)) {
            throw invalid("Libyan citizens do not need a visa to enter Libya");
        }
        String residence = text(body.get("residence")).trim();
        if (residence.isEmpty()) {
            residence = null;
        } else if (residence.length() > 100) {
            throw invalid("residence must be 100 characters or fewer");
        }
        LocalDate today = LocalDate.now();
        LocalDate dateOfBirth = date(body.get("date_of_birth"), "date_of_birth");
        if (!dateOfBirth.isBefore(today) || dateOfBirth.isBefore(today.minusYears(120))) {
            throw invalid("date_of_birth is not valid");
        }
        String passport = text(body.get("passport_number")).trim()
                .replace(" ", "").toUpperCase(Locale.ROOT);
        if (!passport.matches("[A-Z0-9]{5,20}")) {
            throw invalid("passport_number must be 5 to 20 letters or digits");
        }
        String email = bounded(body.get("email"), "email", 255);
        if (!email.matches("[^@\\s]+@[^@\\s]+\\.[^@\\s]+")) throw invalid("email is not valid");
        String phone = bounded(body.get("phone"), "phone", 32);
        if (!phone.matches("\\+?[0-9 ()-]{6,32}")) throw invalid("phone is not valid");
        LocalDate arrival = date(body.get("arrival_date"), "arrival_date");
        if (arrival.isBefore(today) || arrival.isAfter(today.plusYears(1))) {
            throw invalid("arrival_date must be within the next 12 months");
        }
        int stayDays = integer(body.get("stay_days"), "stay_days");
        if (stayDays < 1 || stayDays > MAX_STAY_DAYS) {
            throw invalid("stay_days must be between 1 and " + MAX_STAY_DAYS);
        }
        LocalDate passportExpiry = date(body.get("passport_expiry"), "passport_expiry");
        // The passport must stay valid for six months after the planned departure.
        if (passportExpiry.isBefore(arrival.plusMonths(6))) {
            throw invalid("The passport must be valid for 6 months after your arrival in Libya");
        }
        String purpose = text(body.get("purpose")).trim().toLowerCase(Locale.ROOT);
        if (purpose.isEmpty()) purpose = null;
        if (purpose != null && !PURPOSES.contains(purpose)) throw invalid("purpose is not supported");
        String visaType = text(body.get("visa_type")).trim().toLowerCase(Locale.ROOT);
        if (visaType.isEmpty()) visaType = null;
        if (visaType != null && !VISA_TYPES.contains(visaType)) throw invalid("visa_type is not supported");
        String referralReference = text(body.get("referral_reference")).trim();
        if (referralReference.length() > 100) throw invalid("referral_reference must be 100 characters or fewer");
        if (referralReference.isEmpty()) referralReference = null;

        Integer pending = jdbc.queryForObject(
                "SELECT COUNT(*) FROM public.visa_applications"
                        + " WHERE user_id = ? AND status IN ('pending', 'submitted_to_ministry')",
                Integer.class, userId);
        if (pending != null && pending > 0) {
            throw new ResponseStatusException(HttpStatus.CONFLICT,
                    "You already have a visa application under review");
        }

        PassportDataEncryptionService.Sealed passportDetails = encryption.seal(userId, DETAILS,
                PassportDataController.write(Map.of(
                        "full_name", fullName, "nationality", nationality,
                        "passport_number", passport, "date_of_birth", dateOfBirth.toString(),
                        "passport_expiry", passportExpiry.toString()))
                        .getBytes(java.nio.charset.StandardCharsets.UTF_8));
        String reference = "LYV-" + code(8);
        Map<String, Object> row = jdbc.queryForMap("""
                INSERT INTO public.visa_applications
                    (user_id, reference, key_id, sealed_details, residence, email, phone,
                     arrival_date, stay_days, purpose, visa_type, referral_reference)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                RETURNING
                """ + COLUMNS,
                userId, reference, passportDetails.keyId(), passportDetails.data(),
                residence, email, phone, arrival, stayDays, purpose, visaType,
                referralReference);
        inbox.tellAdministrators("طلب تأشيرة");
        return ResponseEntity.status(HttpStatus.CREATED)
                .body(Map.of("application", payloads(List.of(row), OWN_DOCUMENTS).getFirst()));
    }

    // ── Administrator ────────────────────────────────────────────────────

    @GetMapping("/admin/visa-applications")
    public Map<String, Object> adminApplications(
            @RequestParam(required = false) String status,
            HttpServletRequest request) {
        long adminId = requireAdminId(request);
        requireTable();
        LOG.info("Passport access: admin {} listed the visa applications", adminId);
        String filter = status == null ? "" : status.trim().toLowerCase(Locale.ROOT);
        if (!filter.isEmpty() && !STATUSES.contains(filter)) throw invalid("Unknown status");
        List<Map<String, Object>> rows = filter.isEmpty()
                ? jdbc.queryForList("SELECT " + COLUMNS + " FROM public.visa_applications"
                        + " ORDER BY (status IN ('pending', 'submitted_to_ministry')) DESC, created_at DESC LIMIT 200")
                : jdbc.queryForList("SELECT " + COLUMNS + " FROM public.visa_applications"
                        + " WHERE status = ? ORDER BY created_at DESC LIMIT 200", filter);
        return Map.of("applications", payloads(rows, ALL_DOCUMENTS));
    }

    @GetMapping("/admin/visa-applications/{id}/document")
    public ResponseEntity<byte[]> applicantDocument(
            @PathVariable long id, HttpServletRequest request) {
        long adminId = requireAdminId(request);
        requireTable();
        LOG.info("Passport access: admin {} opened the approval document of visa application {}",
                adminId, id);
        return document(" WHERE id = ?", id);
    }

    @PostMapping("/admin/visa-applications/{id}/submit-ministry")
    @Transactional
    public Map<String, Object> submitToMinistry(
            @PathVariable long id,
            @RequestBody(required = false) Map<String, Object> body,
            HttpServletRequest request) {
        long adminId = requireAdminId(request);
        requireTable();
        Map<String, Object> current = openApplication(id, true);
        if (!"pending".equals(current.get("status"))) {
            throw new ResponseStatusException(HttpStatus.CONFLICT,
                    "Only pending visa applications can be submitted to the Ministry");
        }
        String ministryRef = text(body == null ? null : body.get("ministry_reference")).trim();
        if (ministryRef.length() > 64) {
            throw invalid("ministry_reference must be 64 characters or fewer");
        }
        Map<String, Object> row = jdbc.queryForMap("""
                UPDATE public.visa_applications
                SET status = 'submitted_to_ministry',
                    ministry_reference = ?,
                    submitted_by = ?,
                    submitted_to_ministry_at = NOW(),
                    updated_at = NOW()
                WHERE id = ? AND status = 'pending'
                RETURNING
                """ + COLUMNS,
                ministryRef.isEmpty() ? null : ministryRef,
                adminId,
                id);
        return Map.of("application", payloads(List.of(row), ALL_DOCUMENTS).getFirst());
    }

    @PostMapping(value = "/admin/visa-applications/{id}/approve",
            consumes = MediaType.MULTIPART_FORM_DATA_VALUE)
    @Transactional
    public Map<String, Object> approveWithDocument(
            @PathVariable long id,
            @RequestParam(value = "document", required = false) MultipartFile document,
            @RequestParam(value = "visa_number", required = false) String officialVisaNumber,
            @RequestParam(value = "ministry_reference", required = false) String ministryReference,
            HttpServletRequest request) {
        return completeApproval(id, document, officialVisaNumber, ministryReference, request);
    }

    @PostMapping("/admin/visa-applications/{id}/approve")
    @Transactional
    public Map<String, Object> approve(@PathVariable long id, HttpServletRequest request) {
        return completeApproval(id, null, null, null, request);
    }

    private Map<String, Object> completeApproval(
            long id,
            MultipartFile document,
            String officialVisaNumber,
            String ministryReference,
            HttpServletRequest request) {
        long adminId = requireAdminId(request);
        requireTable();
        Map<String, Object> current = openApplication(id, false);
        LocalDate validFrom = toLocalDate(current.get("arrival_date"));
        int stayDays = ((Number) current.get("stay_days")).intValue();

        String cleanedVisaNumber = text(officialVisaNumber).trim();
        if (cleanedVisaNumber.length() > 32) {
            throw invalid("visa_number must be 32 characters or fewer");
        }
        String visaNumber = cleanedVisaNumber.isEmpty()
                ? "LY-EV-" + LocalDate.now().getYear() + "-" + code(6)
                : cleanedVisaNumber;

        String cleanedMinistryRef = text(ministryReference).trim();
        if (cleanedMinistryRef.length() > 64) {
            throw invalid("ministry_reference must be 64 characters or fewer");
        }

        VisaDocumentStorage.Document approval = documentStorage.read(document);
        PassportDataEncryptionService.Sealed sealed = approval == null ? null : encryption.seal(
                ((Number) current.get("user_id")).longValue(), DOCUMENT, approval.content());

        Map<String, Object> row = jdbc.queryForMap("""
                UPDATE public.visa_applications
                SET status = 'approved',
                    visa_number = ?,
                    valid_from = ?,
                    valid_until = ?,
                    esim_activation_code = ?,
                    esim_plan = ?,
                    sealed_document = ?,
                    document_key_id = ?,
                    approval_document_name = ?,
                    ministry_reference = COALESCE(?, ministry_reference),
                    review_note = NULL,
                    reviewed_by = ?,
                    reviewed_at = NOW(),
                    updated_at = NOW()
                WHERE id = ? AND status IN ('pending', 'submitted_to_ministry')
                RETURNING
                """ + COLUMNS,
                visaNumber,
                validFrom,
                validFrom.plusDays(stayDays),
                "SIM-" + code(4) + "-" + code(4) + "-" + code(4) + "-" + code(4),
                esimPlan,
                sealed == null ? null : sealed.data(),
                sealed == null ? null : sealed.keyId(),
                approval == null ? null : approval.name(),
                cleanedMinistryRef.isEmpty() ? null : cleanedMinistryRef,
                adminId,
                id);
        if (inbox.takesDecisions()) {
            inbox.tell(((Number) row.get("user_id")).longValue(), "visa-" + id, "booking",
                    "Visa approved", "تمت الموافقة على تأشيرتك",
                    "Your visa application was approved. Open \"Libya visa\" to see it.",
                    "تمت الموافقة على طلب تأشيرتك. افتح صفحة «تأشيرة ليبيا» لعرضها.");
        }
        return Map.of("application", payloads(List.of(row), ALL_DOCUMENTS).getFirst());
    }

    @PostMapping("/admin/visa-applications/{id}/reject")
    @Transactional
    public Map<String, Object> reject(
            @PathVariable long id,
            @RequestBody(required = false) Map<String, Object> body,
            HttpServletRequest request) {
        long adminId = requireAdminId(request);
        requireTable();
        openApplication(id, false);
        String note = text(body == null ? null : body.get("note")).trim();
        if (note.length() > 500) throw invalid("note must be 500 characters or fewer");
        Map<String, Object> row = jdbc.queryForMap("""
                UPDATE public.visa_applications
                SET status = 'rejected', review_note = ?, reviewed_by = ?,
                    reviewed_at = NOW(), updated_at = NOW()
                WHERE id = ? AND status IN ('pending', 'submitted_to_ministry')
                RETURNING
                """ + COLUMNS,
                note.isEmpty() ? null : note, adminId, id);
        if (inbox.takesDecisions()) {
            inbox.tell(((Number) row.get("user_id")).longValue(), "visa-" + id, "cancel",
                    "Visa not approved", "لم تُقبل تأشيرتك",
                    "Your visa application was declined."
                            + (note.isEmpty() ? "" : " Reason: " + note),
                    "لم يُقبل طلب تأشيرتك." + (note.isEmpty() ? "" : " السبب: " + note));
        }
        return Map.of("application", payloads(List.of(row), ALL_DOCUMENTS).getFirst());
    }

    // ── Helpers ──────────────────────────────────────────────────────────

    private ResponseEntity<byte[]> document(String where, Object... args) {
        List<Map<String, Object>> rows = jdbc.queryForList("""
                SELECT user_id, sealed_document, document_key_id, approval_document_url
                FROM public.visa_applications""" + where, args);
        byte[] content = null;
        if (!rows.isEmpty()) {
            Map<String, Object> row = rows.getFirst();
            content = row.get("sealed_document") instanceof byte[] sealed
                    ? encryption.open(((Number) row.get("user_id")).longValue(), DOCUMENT,
                            new PassportDataEncryptionService.Sealed(
                                    (String) row.get("document_key_id"), sealed))
                    : documentStorage.earlierFile((String) row.get("approval_document_url"));
        }
        String type = content == null ? null : VisaDocumentStorage.contentType(content);
        if (type == null) {
            throw new ResponseStatusException(HttpStatus.NOT_FOUND, "Visa document not found");
        }
        return ResponseEntity.ok().cacheControl(CacheControl.noStore())
                .contentType(MediaType.parseMediaType(type)).body(content);
    }

    private Map<String, Object> openApplication(long id, boolean pendingOnly) {
        List<Map<String, Object>> rows = jdbc.queryForList(
                "SELECT id, user_id, status, arrival_date, stay_days"
                        + " FROM public.visa_applications"
                        + " WHERE id = ? FOR UPDATE", id);
        if (rows.isEmpty()) {
            throw new ResponseStatusException(HttpStatus.NOT_FOUND, "Visa application not found");
        }
        String status = String.valueOf(rows.getFirst().get("status"));
        boolean allowed = pendingOnly
                ? "pending".equals(status)
                : ("pending".equals(status) || "submitted_to_ministry".equals(status));
        if (!allowed) {
            throw new ResponseStatusException(HttpStatus.CONFLICT,
                    "This visa application has already been reviewed");
        }
        return rows.getFirst();
    }

    private List<Map<String, Object>> payloads(
            List<Map<String, Object>> rows, String documentsPath) {
        return CustomerRequestController.readable(encryption, DETAILS, rows).stream()
                .map(row -> {
                    Map<String, Object> payload = payload(row);
                    // Relative to the API, which checks who asks for it.
                    payload.put("approval_document_url",
                            Boolean.TRUE.equals(row.get("has_document"))
                                    ? documentsPath + "/" + payload.get("id") + "/document" : null);
                    return payload;
                }).toList();
    }

    static Map<String, Object> payload(Map<String, Object> row) {
        Map<String, Object> payload = new LinkedHashMap<>();
        payload.put("id", row.get("id") instanceof Number n ? n.longValue() : row.get("id"));
        for (String key : List.of("reference", "full_name", "nationality", "residence", "passport_number",
                "email", "phone", "purpose", "status", "ministry_reference", "visa_type", "referral_reference", "visa_number",
                "approval_document_name",
                "esim_activation_code", "esim_plan", "review_note")) {
            Object value = row.get(key);
            payload.put(key, value == null ? null : value.toString());
        }
        for (String key : List.of("date_of_birth", "passport_expiry", "arrival_date",
                "submitted_to_ministry_at", "valid_from", "valid_until", "reviewed_at", "created_at")) {
            Object value = row.get(key);
            payload.put(key, value == null ? null : value.toString());
        }
        payload.put("stay_days",
                row.get("stay_days") instanceof Number n ? n.intValue() : row.get("stay_days"));
        if (row.containsKey("unreadable")) payload.put("unreadable", true);
        return payload;
    }

    private String code(int length) {
        StringBuilder builder = new StringBuilder(length);
        for (int i = 0; i < length; i++) {
            builder.append(CODE_ALPHABET[random.nextInt(CODE_ALPHABET.length)]);
        }
        return builder.toString();
    }

    private void requireTable() {
        Boolean exists;
        try {
            exists = jdbc.queryForObject("""
                    SELECT COUNT(*) = 5 FROM pg_attribute
                    WHERE attrelid = to_regclass('public.visa_applications') AND NOT attisdropped
                      AND attname IN ('sealed_details', 'approval_document_url', 'visa_type',
                                      'residence', 'sealed_document')
                    """, Boolean.class);
        } catch (DataAccessException exception) {
            LOG.warn("Could not check visa migration status", exception);
            return;
        }
        if (Boolean.FALSE.equals(exists)) {
            throw new ResponseStatusException(HttpStatus.SERVICE_UNAVAILABLE, MIGRATION_REQUIRED);
        }
    }

    private long requireAdminId(HttpServletRequest request) {
        long userId = requireUserId(request);
        String role = jdbc.queryForObject(
                "SELECT role FROM users WHERE id = ?", String.class, userId);
        if (!"admin".equalsIgnoreCase(role)) {
            throw new ResponseStatusException(
                    HttpStatus.FORBIDDEN, "Administrator access required");
        }
        return userId;
    }

    private static long requireUserId(HttpServletRequest request) {
        Object userId = request.getAttribute("authUserId");
        if (!(userId instanceof Number number)) {
            throw new ResponseStatusException(HttpStatus.UNAUTHORIZED, "Unauthenticated");
        }
        return number.longValue();
    }

    private static LocalDate toLocalDate(Object value) {
        if (value instanceof java.sql.Date date) return date.toLocalDate();
        if (value instanceof LocalDate date) return date;
        return LocalDate.parse(text(value).substring(0, 10));
    }

    private static String bounded(Object value, String field, int max) {
        String text = text(value).trim();
        if (text.isEmpty()) throw invalid(field + " is required");
        if (text.length() > max) throw invalid(field + " must be " + max + " characters or fewer");
        return text;
    }

    private static LocalDate date(Object value, String field) {
        String raw = text(value).trim();
        if (raw.length() >= 10) raw = raw.substring(0, 10);
        try {
            return LocalDate.parse(raw);
        } catch (DateTimeParseException exception) {
            throw invalid(field + " must be YYYY-MM-DD");
        }
    }

    private static int integer(Object value, String field) {
        if (value instanceof Number number) return number.intValue();
        try {
            return Integer.parseInt(text(value).trim());
        } catch (NumberFormatException exception) {
            throw invalid(field + " must be a whole number");
        }
    }

    private static String text(Object value) {
        return value == null ? "" : value.toString();
    }

    private static ResponseStatusException invalid(String message) {
        return new ResponseStatusException(HttpStatus.UNPROCESSABLE_ENTITY, message);
    }
}
