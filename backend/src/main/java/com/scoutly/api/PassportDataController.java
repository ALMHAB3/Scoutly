package com.scoutly.api;

import com.fasterxml.jackson.core.type.TypeReference;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.scoutly.api.PassportDataEncryptionService.Sealed;
import jakarta.servlet.http.HttpServletRequest;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.http.CacheControl;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;
import org.springframework.web.server.ResponseStatusException;

import java.io.IOException;
import java.util.ArrayList;
import java.util.Base64;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/**
 * Reads the travelers of a booked flight, whose passports are sealed, and
 * reseals passport data that is still readable or uses a replaced key.
 * SecurityConfig and the trips policies keep each path to its role; an airline
 * reaches the trips on its own flights only.
 */
@RestController
@RequestMapping("/api")
public class PassportDataController {
    static final String PASSENGERS = "booking-passengers";
    static final String SEALED_PASSENGERS = "passengers_sealed";
    private static final Logger LOG = LoggerFactory.getLogger(PassportDataController.class);
    private static final ObjectMapper JSON = new ObjectMapper();
    /** Photos are up to 5 MB, so one call reseals only this many rows of a table. */
    private static final int RESEAL_BATCH = 50;
    /** Readable, or sealed with a replaced key that is still configured. */
    private static final String OUTDATED_PASSPORTS = " FROM %s"
            + " WHERE key_id IS NULL OR (key_id <> ? AND key_id = ANY(?))";
    private static final String TRIP_KEY = "details -> '" + SEALED_PASSENGERS + "' ->> 'key_id'";
    private static final String OUTDATED_TRIPS = " FROM trips"
            + " WHERE jsonb_typeof(details -> 'passengers') = 'array'"
            + " OR (" + TRIP_KEY + " <> ? AND " + TRIP_KEY + " = ANY(?))";

    private final JdbcTemplate jdbc;
    private final PassportDataEncryptionService encryption;

    public PassportDataController(JdbcTemplate jdbc, PassportDataEncryptionService encryption) {
        this.jdbc = jdbc;
        this.encryption = encryption;
    }

    @GetMapping({"/admin/trips/{id}/passengers", "/partner/trips/{id}/passengers"})
    public ResponseEntity<Map<String, Object>> passengers(
            @PathVariable long id, HttpServletRequest request) {
        List<Map<String, Object>> rows = jdbc.queryForList(
                "SELECT user_id, details::text AS details FROM trips WHERE id = ?", id);
        if (rows.isEmpty()) {
            throw new ResponseStatusException(HttpStatus.NOT_FOUND, "Trip not found");
        }
        long owner = ((Number) rows.getFirst().get("user_id")).longValue();
        List<Map<String, Object>> passengers =
                passengers(owner, details(rows.getFirst().get("details")));
        LOG.info("Passport access: {} {} read the travelers of trip {}",
                request.getAttribute("authRole"), request.getAttribute("authUserId"), id);
        return ResponseEntity.ok().cacheControl(CacheControl.noStore())
                .body(Map.of("passengers", passengers));
    }

    /** Call until {@code remaining} is 0; then the replaced key can be removed. */
    @PostMapping("/admin/passport-data/reseal")
    @Transactional
    public Map<String, Object> reseal() {
        String current = encryption.currentKeyId();
        String[] known = encryption.knownKeyIds().toArray(String[]::new);
        int resealed = resealTrips(current, known);
        int remaining = count(OUTDATED_TRIPS, current, known);
        for (var table : Map.of("passport_requests", CustomerRequestController.DETAILS,
                "visa_applications", VisaController.DETAILS).entrySet()) {
            if (!Boolean.TRUE.equals(
                    CustomerRequestController.sealsPassports(jdbc, table.getKey()))) continue;
            resealed += resealPassports(table.getKey(), table.getValue(), current, known);
            remaining += count(OUTDATED_PASSPORTS.formatted(table.getKey()), current, known);
        }
        return Map.of("resealed", resealed, "remaining", remaining);
    }

    private int resealTrips(String current, String[] known) {
        List<Map<String, Object>> rows = jdbc.queryForList(
                "SELECT id, user_id, details::text AS details" + OUTDATED_TRIPS
                        + " ORDER BY id LIMIT " + RESEAL_BATCH + " FOR UPDATE",
                current, known);
        for (Map<String, Object> row : rows) {
            long owner = ((Number) row.get("user_id")).longValue();
            Map<String, Object> sealed = seal(
                    encryption, owner, passengers(owner, details(row.get("details"))));
            jdbc.update("""
                    UPDATE trips SET details = (details - 'passengers') || ?::jsonb WHERE id = ?
                    """, write(Map.of(SEALED_PASSENGERS, sealed)), row.get("id"));
        }
        return rows.size();
    }

    private int resealPassports(String table, String field, String current, String[] known) {
        // Only passport requests have a photo.
        boolean photos = "passport_requests".equals(table);
        List<Map<String, Object>> rows = jdbc.queryForList(
                "SELECT id, user_id, key_id, sealed_details, full_name, nationality,"
                        + " passport_number, date_of_birth::text AS date_of_birth,"
                        + " passport_expiry::text AS passport_expiry"
                        + (photos ? ", photo, sealed_photo" : "")
                        + OUTDATED_PASSPORTS.formatted(table)
                        + " ORDER BY id LIMIT " + RESEAL_BATCH + " FOR UPDATE",
                current, known);
        for (Map<String, Object> row : rows) {
            long owner = ((Number) row.get("user_id")).longValue();
            Sealed details = encryption.seal(owner, field,
                    write(CustomerRequestController.passport(encryption, field, row))
                            .getBytes(java.nio.charset.StandardCharsets.UTF_8));
            // One statement: a row is never partly sealed.
            List<Object> values = new ArrayList<>(List.of(details.keyId(), details.data()));
            if (photos) {
                byte[] photo = CustomerRequestController.photo(encryption, row);
                values.add(photo == null ? null
                        : encryption.seal(owner, CustomerRequestController.PHOTO, photo).data());
            }
            values.add(row.get("id"));
            jdbc.update("UPDATE " + table + " SET key_id = ?, sealed_details = ?,"
                    + (photos ? " sealed_photo = ?, photo = NULL," : "")
                    + " full_name = NULL, nationality = NULL, passport_number = NULL,"
                    + " date_of_birth = NULL, passport_expiry = NULL WHERE id = ?",
                    values.toArray());
        }
        return rows.size();
    }

    private int count(String outdated, String current, String[] known) {
        return jdbc.queryForObject(
                "SELECT COUNT(*)" + outdated, Integer.class, current, known);
    }

    private List<Map<String, Object>> passengers(long owner, Map<String, Object> details) {
        try {
            if (details.get(SEALED_PASSENGERS) instanceof Map<?, ?> sealed) {
                return JSON.readValue(encryption.open(owner, PASSENGERS, new Sealed(
                        String.valueOf(sealed.get("key_id")),
                        Base64.getDecoder().decode(String.valueOf(sealed.get("data"))))),
                        new TypeReference<>() { });
            }
            return details.get("passengers") == null ? List.of()
                    : JSON.convertValue(details.get("passengers"), new TypeReference<>() { });
        } catch (IOException exception) {
            throw new IllegalStateException("Stored travelers are not valid JSON");
        }
    }

    /** What a trip's details keep instead of its travelers. */
    static Map<String, Object> seal(PassportDataEncryptionService encryption, long owner,
                                    List<Map<String, Object>> passengers) {
        Sealed sealed = encryption.seal(owner, PASSENGERS,
                write(passengers).getBytes(java.nio.charset.StandardCharsets.UTF_8));
        return Map.of("key_id", sealed.keyId(),
                "data", Base64.getEncoder().encodeToString(sealed.data()));
    }

    private static Map<String, Object> details(Object json) {
        try {
            return json == null ? Map.of()
                    : JSON.readValue(json.toString(), new TypeReference<LinkedHashMap<String, Object>>() { });
        } catch (IOException exception) {
            throw new IllegalStateException("Trip details are not valid JSON");
        }
    }

    static String write(Object value) {
        try {
            return JSON.writeValueAsString(value);
        } catch (IOException exception) {
            throw new IllegalStateException("Passport data could not be encoded");
        }
    }
}
