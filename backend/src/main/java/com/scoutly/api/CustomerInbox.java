package com.scoutly.api;

import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Component;

import java.util.ArrayList;
import java.util.List;

/** What is written to the notifications of a customer, in both languages. */
@Component
class CustomerInbox {
    /**
     * The page a message is about and, for an offer, which one. The table takes only trips and
     * bookings as targets; the event names the other pages.
     */
    static final String PAGE = """
            COALESCE(target_type, CASE
                WHEN event_key LIKE 'visa-%' THEN 'visa'
                WHEN event_key LIKE 'passport-%' THEN 'passport'
                WHEN event_key LIKE 'trip-request-%' THEN 'trip_request'
                WHEN event_key LIKE 'offer:%' THEN 'offer' END) AS target_type,
            CASE WHEN event_key LIKE 'offer:%' THEN substr(event_key, 7) END AS offer_id
            """;

    private final JdbcTemplate jdbc;
    private final PhoneMessages phones;

    CustomerInbox(JdbcTemplate jdbc, PhoneMessages phones) {
        this.jdbc = jdbc;
        this.phones = phones;
    }

    /** Shows a message that was just written on the customer's phones too, once it is saved. */
    void showOnPhones(long customer, String event) {
        phones.onceSaved(() -> phones.show(customer, event));
    }

    /** Tells the administrators' phones about a request that waits for a decision. */
    void tellAdministrators(String request) {
        phones.onceSaved(() -> phones.showAdministrators(
                "طلب جديد", "وصل " + request + " ينتظر قرارك."));
    }

    /** Tells a customer about an event, as an administrator may; once for each {@code event}. */
    void tell(long customer, String event, String kind, String titleEn, String titleAr,
              String bodyEn, String bodyAr) {
        jdbc.update("""
                INSERT INTO user_notifications
                    (user_id, event_key, kind, title_en, title_ar, body_en, body_ar)
                VALUES (?, ?, ?, ?, ?, ?, ?)
                """, customer, event, kind, titleEn, titleAr, bodyEn, bodyAr);
        showOnPhones(customer, event);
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
     * What the customer did not hear of yet: a flight that leaves soon and a new offer, each
     * only as long as the customer wants to be told. Answers the events it added.
     */
    List<String> addNews(long customer) {
        List<String> added = new ArrayList<>();
        if (Boolean.TRUE.equals(jdbc.queryForObject(
                "SELECT to_regclass('public.user_settings') IS NOT NULL", Boolean.class))) {
            added.addAll(remindOfFlights(customer));
            added.addAll(tellOfOffers(customer));
        }
        return added;
    }

    /**
     * Reminds the customer once of each flight that leaves within three days, unless the
     * customer turned trip reminders off. The day is the one the app shows, as stored.
     */
    private List<String> remindOfFlights(long customer) {
        return jdbc.queryForList("""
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
                RETURNING event_key
                """, String.class, customer);
    }

    /**
     * Tells the customer once of each offer an administrator added in the last week, unless
     * the customer turned offers off. Those of the catalog have names as ids, and whoever
     * joined later finds the offer on the page of the offers.
     */
    private List<String> tellOfOffers(long customer) {
        return jdbc.queryForList("""
                INSERT INTO user_notifications
                    (user_id, event_key, kind, title_en, title_ar, body_en, body_ar, created_at)
                SELECT u.id, 'offer:' || o.id, 'promo', 'New offer', 'عرض جديد',
                       'The offer "' || o.title || '" was added.',
                       'أُضيف عرض «' || COALESCE(NULLIF(o.title_ar, ''), o.title) || '».', o.added
                FROM (SELECT id, title, is_active, to_jsonb(offers) ->> 'title_ar' AS title_ar,
                             (to_jsonb(offers) ->> 'created_at')::timestamptz AS added
                      FROM offers) o
                JOIN users u ON u.id = ? AND u.created_at <= o.added
                WHERE o.is_active AND o.id ~ '^[0-9a-f]{8}-[0-9a-f]{4}-'
                  AND o.added > NOW() - INTERVAL '7 days'
                  AND NOT EXISTS (SELECT 1 FROM user_settings s
                      WHERE s.user_id = u.id AND s.settings -> 'notif_promo' = 'false'::jsonb)
                  AND NOT EXISTS (SELECT 1 FROM user_notifications n
                      WHERE n.user_id = u.id AND n.event_key = 'offer:' || o.id)
                ON CONFLICT (user_id, event_key) DO NOTHING
                RETURNING event_key
                """, String.class, customer);
    }
}
