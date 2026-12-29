package com.scoutly.api;

import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.web.server.ResponseStatusException;

import java.util.List;
import java.util.Map;

/** Whether an offer is on the announcement board, chosen on the offer itself. */
final class OfferAnnouncements {
    private static final String LIVE = " AND is_active AND (ends_on IS NULL OR ends_on >= "
            + AnnouncementController.TODAY + ")";

    private OfferAnnouncements() { }

    /** The offers with an announcement that is shown now or later. */
    static List<String> announced(JdbcTemplate jdbc) {
        return AnnouncementController.opensOffers(jdbc) ? jdbc.queryForList(
                "SELECT DISTINCT offer_id FROM announcements WHERE target = 'offer'"
                        + " AND offer_id IS NOT NULL" + LIVE, String.class) : List.of();
    }

    /**
     * Shows or hides the offer on the board. The administrator's own
     * announcement of it is kept and shown again; only an offer without one
     * gets a new one, with the offer's words and picture.
     */
    static void save(JdbcTemplate jdbc, String id, boolean shown, Map<String, Object> offer,
                     long adminId) {
        if (!AnnouncementController.opensOffers(jdbc)) {
            if (!shown) return;
            throw new ResponseStatusException(
                    HttpStatus.CONFLICT, CustomerRequestController.NOT_INSTALLED);
        }
        String ofOffer = " WHERE target = 'offer' AND offer_id = ?";
        if (!shown) {
            jdbc.update("UPDATE announcements SET is_active = FALSE, updated_at = NOW()"
                    + ofOffer + " AND is_active", id);
            return;
        }
        if (jdbc.queryForObject("SELECT COUNT(*) FROM announcements" + ofOffer + LIVE,
                Integer.class, id) > 0) return;
        int again = jdbc.update("""
                UPDATE announcements SET is_active = TRUE, updated_at = NOW(),
                    ends_on = CASE WHEN ends_on < %s THEN NULL ELSE ends_on END
                WHERE id = (SELECT MAX(id) FROM announcements %s)
                """.formatted(AnnouncementController.TODAY, ofOffer), id);
        if (again > 0) return;
        String image = (String) offer.get("image_url");
        jdbc.update("""
                INSERT INTO announcements (title, title_ar, body, body_ar, image_url,
                    target, offer_id, created_by)
                VALUES (LEFT(?, 120), LEFT(?, 120), LEFT(?, 1000), LEFT(?, 1000), ?, 'offer', ?, ?)
                """, offer.get("title"), offer.get("title_ar"), offer.get("description"),
                offer.get("description_ar"), image.startsWith("https://") ? image : "", id, adminId);
    }
}
