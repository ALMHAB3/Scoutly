-- Every request for an offer now waits in trip_requests for the administrator.
-- Copies what customers sent with the former program form; nothing is deleted.
BEGIN;

DO $$
BEGIN
    IF to_regclass('public.schema_migrations') IS NULL
       OR to_regclass('public.trip_requests') IS NULL THEN
        RAISE EXCEPTION 'Migration 20261230_offer_requests_to_admin requires 20261228_admin_requests';
    END IF;
    -- Once only: running it again must not copy them twice.
    IF to_regclass('public.offer_booking_requests') IS NOT NULL
       AND NOT EXISTS (SELECT 1 FROM public.schema_migrations
                       WHERE version = '20261230_offer_requests_to_admin') THEN
        INSERT INTO public.trip_requests (user_id, offer_id, offer_title, offer_title_ar,
            price_per_person, duration_nights, start_date, travelers, phone, note,
            status, review_note, reviewed_by, reviewed_at, created_at)
        SELECT r.user_id, r.offer_id, r.offer_title, r.offer_title_ar,
               COALESCE(r.confirmed_price_usd, r.estimated_price_usd),
               o.duration_nights, r.preferred_travel_date, r.travelers,
               LEFT(COALESCE(u.phone, ''), 32), LEFT(r.customer_note, 500),
               CASE r.status WHEN 'availability_confirmed' THEN 'approved'
                             WHEN 'unavailable' THEN 'rejected'
                             ELSE 'pending' END,
               NULLIF(LEFT(r.admin_note, 500), ''), r.reviewed_by, r.reviewed_at, r.created_at
        FROM public.offer_booking_requests r
        JOIN public.offers o ON o.id = r.offer_id
        JOIN public.users u ON u.id = r.user_id
        ORDER BY r.id DESC
        -- One waiting request per customer and offer: the latest is kept.
        ON CONFLICT DO NOTHING;
    END IF;
END
$$;

INSERT INTO public.schema_migrations (version, name)
VALUES ('20261230_offer_requests_to_admin', 'offer_requests_to_admin')
ON CONFLICT (version) DO NOTHING;

COMMIT;
