package com.scoutly.api;

import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Component;

/** What is written to the notifications of a customer, in both languages. */
@Component
class CustomerInbox {
    private final JdbcTemplate jdbc;

    CustomerInbox(JdbcTemplate jdbc) {
        this.jdbc = jdbc;
    }

    /** Tells a customer about an event, as an administrator may; once for each {@code event}. */
    void tell(long customer, String event, String kind, String titleEn, String titleAr,
              String bodyEn, String bodyAr) {
        jdbc.update("""
                INSERT INTO user_notifications
                    (user_id, event_key, kind, title_en, title_ar, body_en, body_ar)
                VALUES (?, ?, ?, ?, ?, ?, ?)
                """, customer, event, kind, titleEn, titleAr, bodyEn, bodyAr);
    }

    /**
     * Whether an administrator may write to the inbox (migration 20261228_admin_requests).
     * Asked first: a refused message would undo the decision it tells about.
     */
    boolean takesDecisions() {
        return Boolean.TRUE.equals(jdbc.queryForObject("""
                SELECT EXISTS (SELECT 1 FROM pg_policies
                    WHERE schemaname = 'public' AND tablename = 'user_notifications'
                      AND policyname = 'user_notifications_admin_insert')
                """, Boolean.class));
    }

    /**
     * Reminds the customer once of each flight that leaves within three days, unless the
     * customer turned trip reminders off. The day is the one the app shows, as stored.
     */
    void remindOfFlights(long customer) {
        if (!Boolean.TRUE.equals(jdbc.queryForObject(
                "SELECT to_regclass('public.user_settings') IS NOT NULL", Boolean.class))) return;
        jdbc.update("""
                INSERT INTO user_notifications
                    (user_id, event_key, kind, title_en, title_ar, body_en, body_ar,
                     target_type, target_id)
                SELECT t.user_id, t.event, 'reminder', 'Upcoming trip', 'رحلة قريبة',
                       'Your flight from ' || t.origin || ' to ' || t.goal || ' leaves on '
                           || to_char(t.leaves, 'FMDD Mon YYYY') || '.',
                       'رحلتك من ' || t.origin || ' إلى ' || t.goal || ' يوم '
                           || to_char(t.leaves, 'FMDD/FMMM/YYYY') || '.',
                       'trip', t.id
                FROM (SELECT id, user_id, 'trip-reminder:' || id AS event,
                             COALESCE(NULLIF(origin_city, ''), origin_code) AS origin,
                             COALESCE(NULLIF(destination_city, ''), destination) AS goal,
                             departure_date AT TIME ZONE 'UTC' AS leaves
                      FROM trips
                      WHERE user_id = ? AND status = 'upcoming'
                        AND departure_date BETWEEN NOW() AND NOW() + INTERVAL '3 days') t
                WHERE t.origin IS NOT NULL
                  AND NOT EXISTS (SELECT 1 FROM user_settings s
                      WHERE s.user_id = t.user_id AND s.settings -> 'notif_trip' = 'false'::jsonb)
                  AND NOT EXISTS (SELECT 1 FROM user_notifications n
                      WHERE n.user_id = t.user_id AND n.event_key = t.event)
                ON CONFLICT (user_id, event_key) DO NOTHING
                """, customer);
    }
}
