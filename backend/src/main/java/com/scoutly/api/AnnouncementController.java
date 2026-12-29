package com.scoutly.api;

import jakarta.servlet.http.HttpServletRequest;
import org.springframework.http.CacheControl;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;
import org.springframework.web.multipart.MultipartFile;
import org.springframework.web.server.ResponseStatusException;

import java.io.IOException;
import java.net.URI;
import java.time.Duration;
import java.time.LocalDate;
import java.time.format.DateTimeParseException;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.UUID;

/**
 * The announcement board on the home screen. Everyone reads what is current;
 * SecurityConfig and the table's policy leave the rest to administrators.
 */
@RestController
@RequestMapping("/api")
public class AnnouncementController {
    private static final Set<String> TARGETS =
            Set.of("none", "offers", "hotels", "cars", "attractions", "visa", "url");
    private static final int SHOWN_AT_ONCE = 10;
    private static final int MAX_IMAGE_BYTES = 3 * 1024 * 1024;
    private static final String IMAGE_PATH = "/api/announcements/images/";
    /** Dates are Libyan days, wherever the server runs. */
    private static final String TODAY = "(NOW() AT TIME ZONE 'Africa/Tripoli')::date";

    private final JdbcTemplate jdbc;

    public AnnouncementController(JdbcTemplate jdbc) {
        this.jdbc = jdbc;
    }

    @GetMapping("/announcements")
    public Map<String, Object> current() {
        // The home screen simply has no board until the migration is applied.
        if (!installed()) return Map.of("announcements", List.of());
        return Map.of("announcements", jdbc.queryForList("""
                SELECT %s FROM announcements
                WHERE is_active
                  AND (starts_on IS NULL OR starts_on <= %s)
                  AND (ends_on IS NULL OR ends_on >= %s)
                ORDER BY sort_order, id DESC LIMIT %d
                """.formatted(columns(), TODAY, TODAY, SHOWN_AT_ONCE)));
    }

    @GetMapping("/admin/announcements")
    public Map<String, Object> all() {
        requireInstalled();
        return Map.of("announcements", jdbc.queryForList("""
                SELECT %s,
                       CASE WHEN NOT is_active THEN 'hidden'
                            WHEN ends_on < %s THEN 'ended'
                            WHEN starts_on > %s THEN 'scheduled'
                            ELSE 'live' END AS status
                FROM announcements ORDER BY sort_order, id DESC
                """.formatted(columns(), TODAY, TODAY)));
    }

    @PostMapping("/admin/announcements")
    @ResponseStatus(HttpStatus.CREATED)
    public Map<String, Object> create(
            @RequestBody Map<String, Object> body, HttpServletRequest request) {
        requireInstalled();
        Announcement value = Announcement.from(body);
        boolean offerLinksReady = offerLinksReady();
        validateOfferLink(value, offerLinksReady);
        Long id;
        if (offerLinksReady) {
            id = jdbc.queryForObject("""
                    INSERT INTO announcements (title, title_ar, body, body_ar, image_url,
                        target, offer_id, link_url, starts_on, ends_on, is_active, sort_order,
                        created_by)
                    VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?) RETURNING id
                    """, Long.class, value.title, value.titleAr, value.body, value.bodyAr,
                    value.imageUrl, value.target, nullable(value.offerId), value.linkUrl,
                    value.startsOn, value.endsOn, value.active, value.sortOrder,
                    request.getAttribute("authUserId"));
        } else {
            id = jdbc.queryForObject("""
                    INSERT INTO announcements (title, title_ar, body, body_ar, image_url, target,
                        link_url, starts_on, ends_on, is_active, sort_order, created_by)
                    VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?) RETURNING id
                    """, Long.class, value.title, value.titleAr, value.body, value.bodyAr,
                    value.imageUrl, value.target, value.linkUrl, value.startsOn, value.endsOn,
                    value.active, value.sortOrder, request.getAttribute("authUserId"));
        }
        return Map.of("id", id);
    }

    @PutMapping("/admin/announcements/{id}")
    public Map<String, Object> update(
            @PathVariable long id, @RequestBody Map<String, Object> body) {
        requireInstalled();
        Announcement value = Announcement.from(body);
        boolean offerLinksReady = offerLinksReady();
        validateOfferLink(value, offerLinksReady);
        if (offerLinksReady) {
            requireFound(jdbc.update("""
                    UPDATE announcements SET title = ?, title_ar = ?, body = ?, body_ar = ?,
                        image_url = ?, target = ?, offer_id = ?, link_url = ?, starts_on = ?,
                        ends_on = ?, is_active = ?, sort_order = ?, updated_at = NOW()
                    WHERE id = ?
                    """, value.title, value.titleAr, value.body, value.bodyAr, value.imageUrl,
                    value.target, nullable(value.offerId), value.linkUrl, value.startsOn,
                    value.endsOn, value.active, value.sortOrder, id));
        } else {
            requireFound(jdbc.update("""
                    UPDATE announcements SET title = ?, title_ar = ?, body = ?, body_ar = ?,
                        image_url = ?, target = ?, link_url = ?, starts_on = ?, ends_on = ?,
                        is_active = ?, sort_order = ?, updated_at = NOW()
                    WHERE id = ?
                    """, value.title, value.titleAr, value.body, value.bodyAr, value.imageUrl,
                    value.target, value.linkUrl, value.startsOn, value.endsOn, value.active,
                    value.sortOrder, id));
        }
        return Map.of("id", id);
    }

    @DeleteMapping("/admin/announcements/{id}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void delete(@PathVariable long id) {
        requireInstalled();
        requireFound(jdbc.update("DELETE FROM announcements WHERE id = ?", id));
    }

    /** Stores a picture; an announcement then uses the returned address. */
    @PostMapping("/admin/announcement-images")
    @ResponseStatus(HttpStatus.CREATED)
    public Map<String, Object> uploadImage(@RequestParam("image") MultipartFile image)
            throws IOException {
        requireInstalled();
        if (image.getSize() > MAX_IMAGE_BYTES) {
            throw new ResponseStatusException(
                    HttpStatus.UNPROCESSABLE_ENTITY, "ANNOUNCEMENT_IMAGE_TOO_LARGE");
        }
        byte[] content = image.getBytes();
        String type = ProfilePhotoStorage.imageType(content);
        if (type == null) {
            throw new ResponseStatusException(
                    HttpStatus.UNPROCESSABLE_ENTITY, "ANNOUNCEMENT_IMAGE_TYPE");
        }
        // Pictures uploaded but never saved, or replaced since.
        jdbc.update("""
                DELETE FROM announcement_images i
                WHERE created_at < NOW() - INTERVAL '1 day' AND NOT EXISTS (
                    SELECT 1 FROM announcements a WHERE a.image_url = ? || i.id::text)
                """, IMAGE_PATH);
        UUID id = UUID.randomUUID();
        jdbc.update("INSERT INTO announcement_images (id, content_type, content) VALUES (?, ?, ?)",
                id, type, content);
        return Map.of("image_url", IMAGE_PATH + id);
    }

    @GetMapping("/announcements/images/{id}")
    public ResponseEntity<byte[]> image(@PathVariable UUID id) {
        List<Map<String, Object>> rows = installed() ? jdbc.queryForList(
                "SELECT content_type, content FROM announcement_images WHERE id = ?", id) : List.of();
        if (rows.isEmpty()) {
            throw new ResponseStatusException(HttpStatus.NOT_FOUND, "Image not found");
        }
        // A picture never changes: a new one gets a new address.
        return ResponseEntity.ok()
                .cacheControl(CacheControl.maxAge(Duration.ofDays(30)).cachePublic().immutable())
                .contentType(MediaType.parseMediaType((String) rows.getFirst().get("content_type")))
                .body((byte[]) rows.getFirst().get("content"));
    }

    /** Asked first: a failed query would abort the request's transaction. */
    private boolean installed() {
        return Boolean.TRUE.equals(jdbc.queryForObject(
                "SELECT to_regclass('public.announcement_images') IS NOT NULL", Boolean.class));
    }

    private String columns() {
        String offerId = offerLinksReady() ? "offer_id" : "NULL::varchar AS offer_id";
        return """
                id, title, title_ar, body, body_ar, image_url, target, %s, link_url,
                starts_on::text AS starts_on, ends_on::text AS ends_on, is_active, sort_order
                """.formatted(offerId);
    }

    private boolean offerLinksReady() {
        return Boolean.TRUE.equals(jdbc.queryForObject("""
                SELECT EXISTS (
                    SELECT 1 FROM pg_attribute
                    WHERE attrelid = 'public.announcements'::regclass
                      AND attname = 'offer_id' AND NOT attisdropped
                )
                """, Boolean.class));
    }

    private void validateOfferLink(Announcement value, boolean offerLinksReady) {
        if (value.offerId.isEmpty()) return;
        if (!offerLinksReady) {
            throw new ResponseStatusException(
                    HttpStatus.CONFLICT, "ANNOUNCEMENT_OFFER_LINKS_NOT_INSTALLED");
        }
        if (!Boolean.TRUE.equals(jdbc.queryForObject("""
                SELECT EXISTS (
                    SELECT 1 FROM offers WHERE id = ? AND is_active = TRUE
                )
                """, Boolean.class, value.offerId))) {
            throw new ResponseStatusException(
                    HttpStatus.UNPROCESSABLE_ENTITY, "ANNOUNCEMENT_OFFER_UNAVAILABLE");
        }
    }

    private static String nullable(String value) {
        return value.isEmpty() ? null : value;
    }

    private void requireInstalled() {
        if (!installed()) {
            throw new ResponseStatusException(HttpStatus.CONFLICT, "ANNOUNCEMENTS_NOT_INSTALLED");
        }
    }

    private static void requireFound(int rows) {
        if (rows == 0) {
            throw new ResponseStatusException(HttpStatus.NOT_FOUND, "Announcement not found");
        }
    }

    record Announcement(String title, String titleAr, String body, String bodyAr,
                        String imageUrl, String target, String offerId, String linkUrl,
                        LocalDate startsOn, LocalDate endsOn, boolean active, int sortOrder) {

        static Announcement from(Map<String, Object> raw) {
            String title = text(raw, "title", 120);
            String titleAr = text(raw, "title_ar", 120);
            if (title.isEmpty() && titleAr.isEmpty()) throw invalid("A title is required");
            String target = text(raw, "target", 20);
            if (target.isEmpty()) target = "none";
            if (!TARGETS.contains(target)) throw invalid("Unknown target");
            String link = "url".equals(target) ? httpsLink(raw, "link_url") : "";
            if ("url".equals(target) && link.isEmpty()) throw invalid("link_url is required");
            String offerId = "offers".equals(target) ? text(raw, "offer_id", 64) : "";
            LocalDate starts = date(raw, "starts_on");
            LocalDate ends = date(raw, "ends_on");
            if (starts != null && ends != null && ends.isBefore(starts)) {
                throw invalid("ends_on must not be before starts_on");
            }
            Object order = raw.get("sort_order");
            return new Announcement(title, titleAr, text(raw, "body", 1000),
                    text(raw, "body_ar", 1000), imageAddress(raw), target, offerId, link,
                    starts, ends, !Boolean.FALSE.equals(raw.get("is_active")),
                    order instanceof Number number ? number.intValue() : 0);
        }

        private static String text(Map<String, Object> raw, String key, int max) {
            String value = raw.get(key) == null ? "" : raw.get(key).toString().trim();
            if (value.length() > max) throw invalid(key + " must be " + max + " characters or fewer");
            return value;
        }

        private static String imageAddress(Map<String, Object> raw) {
            String value = text(raw, "image_url", 2048);
            return value.matches(IMAGE_PATH + "[0-9a-f-]{36}") ? value : httpsLink(raw, "image_url");
        }

        private static String httpsLink(Map<String, Object> raw, String key) {
            String value = text(raw, key, 2048);
            if (value.isEmpty()) return value;
            try {
                URI uri = URI.create(value);
                if ("https".equals(uri.getScheme()) && uri.getHost() != null) return value;
            } catch (IllegalArgumentException exception) {
                // Reported below like any other unusable link.
            }
            throw invalid(key + " must be a link starting with https://");
        }

        private static LocalDate date(Map<String, Object> raw, String key) {
            String value = text(raw, key, 10);
            if (value.isEmpty()) return null;
            try {
                return LocalDate.parse(value);
            } catch (DateTimeParseException exception) {
                throw invalid(key + " must be a date (YYYY-MM-DD)");
            }
        }

        private static ResponseStatusException invalid(String reason) {
            return new ResponseStatusException(HttpStatus.UNPROCESSABLE_ENTITY, reason);
        }
    }
}
