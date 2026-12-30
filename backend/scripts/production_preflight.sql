-- Scoutly production pre-flight check (READ-ONLY).
-- Paste into the Supabase SQL Editor and run. It changes nothing.
-- Each row says whether an object the backend expects exists, and which
-- migration file creates it. Run the migrations whose rows say "MISSING",
-- in the order shown in the README ("Supabase migration order"). From 215 on
-- the number is 200 + the README's step.
-- Step 33 (20261230_offer_requests_to_admin.sql) only copies old requests and
-- leaves nothing to look for: supabase_steps_23_to_34.sql applies it.
-- Turn OFF the SQL Editor's "limit 100 rows" option so no rows are hidden.

WITH columns AS (
    SELECT relation.relname || '.' || attribute.attname AS name
    FROM pg_attribute AS attribute
    JOIN pg_class AS relation ON relation.oid = attribute.attrelid
    WHERE relation.relnamespace = 'public'::regnamespace
      AND attribute.attnum > 0 AND NOT attribute.attisdropped
),
checks(sort_order, item, present, fixed_by) AS (
    VALUES
    -- Prerequisites created by the one-time role baseline.
    (1,  'role zentrip_api_runtime',
         EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'zentrip_api_runtime'),
         '20261101_role_access_rls.sql (baseline - compare first, do not replay blindly)'),
    (2,  'function public.zentrip_rls_user_id()',
         to_regprocedure('public.zentrip_rls_user_id()') IS NOT NULL,
         '20261101_role_access_rls.sql'),
    (3,  'function public.zentrip_rls_role()',
         to_regprocedure('public.zentrip_rls_role()') IS NOT NULL,
         '20261101_role_access_rls.sql'),
    (4,  'function public.zentrip_rls_partner_id()',
         to_regprocedure('public.zentrip_rls_partner_id()') IS NOT NULL,
         '20261101_role_access_rls.sql'),

    -- Migration ledger.
    (10, 'table public.schema_migrations',
         to_regclass('public.schema_migrations') IS NOT NULL,
         '20261101_schema_migrations.sql'),

    (11, 'column airports.icao_code  (airport directory)',
         EXISTS (SELECT 1 FROM columns WHERE name = 'airports.icao_code'),
         '20261101_global_airport_directory.sql'),

    -- Feature tables. When these are missing the API either falls back
    -- (landmarks, hotel destinations, notifications) or FAILS (payments).
    (20, 'tables landmark_places / aliases / search_areas / merge_candidates',
         to_regclass('public.landmark_places') IS NOT NULL
         AND to_regclass('public.landmark_place_aliases') IS NOT NULL
         AND to_regclass('public.landmark_search_areas') IS NOT NULL
         AND to_regclass('public.landmark_merge_candidates') IS NOT NULL,
         '20261102_landmark_catalog.sql'),
    (30, 'table public.hotel_destinations',
         to_regclass('public.hotel_destinations') IS NOT NULL,
         '20261103_hotel_destination_catalog.sql'),
    (40, 'table public.legacy_attraction_partner_reviews',
         to_regclass('public.legacy_attraction_partner_reviews') IS NOT NULL,
         '20261104_core_data_rls.sql'),
    (41, 'RLS enabled on attraction_visit_counts',
         COALESCE((SELECT relrowsecurity FROM pg_class
                   WHERE oid = to_regclass('public.attraction_visit_counts')), FALSE),
         '20261104_core_data_rls.sql'),
    (42, 'RLS enabled on attraction_visit_dedup',
         COALESCE((SELECT relrowsecurity FROM pg_class
                   WHERE oid = to_regclass('public.attraction_visit_dedup')), FALSE),
         '20261104_core_data_rls.sql'),
    (43, 'anon has NO direct INSERT on attraction_visit_counts',
         to_regclass('public.attraction_visit_counts') IS NULL
         OR NOT has_table_privilege('anon', 'public.attraction_visit_counts', 'INSERT'),
         '20261104_core_data_rls.sql'),
    (50, 'table public.payment_attempts  (REQUIRED for every checkout)',
         to_regclass('public.payment_attempts') IS NOT NULL,
         '20261104_payment_attempts.sql'),
    (60, 'table public.user_push_tokens',
         to_regclass('public.user_push_tokens') IS NOT NULL,
         '20261105_user_push_tokens.sql'),
    (70, 'table public.user_notifications',
         to_regclass('public.user_notifications') IS NOT NULL,
         '20261107_user_notifications.sql'),
    (80, 'column offers.flight_listing_id  (REQUIRED to create offers)',
         EXISTS (SELECT 1 FROM pg_attribute
                 WHERE attrelid = to_regclass('public.offers')
                   AND attname = 'flight_listing_id' AND NOT attisdropped),
         '20261107_offer_flight_link.sql'),
    (90, 'tables user_favorites / user_price_alerts / user_settings',
         to_regclass('public.user_favorites') IS NOT NULL
         AND to_regclass('public.user_price_alerts') IS NOT NULL
         AND to_regclass('public.user_settings') IS NOT NULL,
         '20261115_user_saved_data.sql'),
    (100, 'Arabic offer fields',
          EXISTS (SELECT 1 FROM pg_attribute
                  WHERE attrelid = to_regclass('public.offers')
                    AND attname = 'title_ar' AND NOT attisdropped)
          AND EXISTS (SELECT 1 FROM pg_attribute
                  WHERE attrelid = to_regclass('public.offers')
                    AND attname = 'highlights_ar' AND NOT attisdropped)
          AND EXISTS (SELECT 1 FROM pg_attribute
                  WHERE attrelid = to_regclass('public.tourist_monuments')
                    AND attname = 'name_ar' AND NOT attisdropped),
          'backend/scripts/migrate_20261108_arabic_catalog_fields.sql'),
    (110, 'table public.app_settings  (admin dinar rate)',
          to_regclass('public.app_settings') IS NOT NULL,
          '20261122_app_settings.sql'),
    (115, 'column offer_catalog_metadata.itinerary  (day plan of an offer)',
          EXISTS (SELECT 1 FROM columns WHERE name = 'offer_catalog_metadata.itinerary'),
          '20261124_offer_itinerary.sql'),
    (120, 'table public.visa_applications  (Libyan visa + SIM)',
          to_regclass('public.visa_applications') IS NOT NULL,
          '20261130_visa_applications.sql'),
    (130, 'column ai_chat_messages.payload  (AI package cards)',
          EXISTS (SELECT 1 FROM pg_attribute
                  WHERE attrelid = to_regclass('public.ai_chat_messages')
                    AND attname = 'payload' AND NOT attisdropped),
          '20261201_ai_chat_message_payload.sql'),
    (140, 'column payment_attempts.provider  (real payments ledger)',
          EXISTS (SELECT 1 FROM pg_attribute
                  WHERE attrelid = to_regclass('public.payment_attempts')
                    AND attname = 'provider' AND NOT attisdropped),
          '20261208_plutu_payments.sql'),
    (160, 'payment_attempts accepts provider mypay  (MyPay hosted page)',
          COALESCE((SELECT pg_get_constraintdef(oid) LIKE '%mypay%' FROM pg_constraint
                    WHERE conrelid = to_regclass('public.payment_attempts')
                      AND conname = 'payment_attempts_provider_check'), FALSE),
          '20261210_mypay_payments.sql'),

    -- README steps 15-34, as supabase_steps_23_to_34.sql checks them.
    (215, 'seats held by other customers',
        to_regprocedure('public.zentrip_flight_seat_occupancy(bigint)') IS NOT NULL,
        '20261213_flight_seat_occupancy.sql'),
    (216, 'landmark cache cleanup (optional)',
        to_regprocedure('public.zentrip_purge_expired_landmark_areas()') IS NOT NULL,
        '20261218_landmark_search_area_purge.sql'),
    (217, 'shared rate limits (optional)',
        to_regclass('public.zentrip_rate_limit_events') IS NOT NULL,
        '20261218_shared_rate_limits.sql'),
    (218, 'taxi driver details',
        EXISTS (SELECT 1 FROM columns WHERE name = 'transfers.driver_name'),
        '20261222_transfer_driver_details.sql'),
    (219, 'refresh tokens',
        to_regclass('public.api_refresh_tokens') IS NOT NULL,
        '20261223_refresh_tokens.sql'),
    (220, 'user names',
        EXISTS (SELECT 1 FROM columns WHERE name = 'users.username'),
        '20261224_usernames.sql'),
    (221, 'announcements',
        to_regclass('public.announcements') IS NOT NULL,
        '20261226_announcements.sql'),
    (222, 'uploaded images',
        to_regclass('public.uploaded_images') IS NOT NULL,
        '20261227_uploaded_images.sql'),
    (223, 'trip and passport requests',
        to_regclass('public.trip_requests') IS NOT NULL
        AND EXISTS (SELECT 1 FROM columns WHERE name = 'announcements.offer_id'),
        '20261228_admin_requests.sql'),
    (224, 'encrypted passport requests',
        EXISTS (SELECT 1 FROM columns WHERE name = 'passport_requests.sealed_details'),
        '20261229_passport_encryption.sql'),
    (225, 'encrypted visa passports',
        EXISTS (SELECT 1 FROM columns WHERE name = 'visa_applications.sealed_details'),
        '20261229_visa_passport_encryption.sql'),
    (226, 'visa Ministry workflow',
        EXISTS (SELECT 1 FROM columns WHERE name = 'visa_applications.approval_document_url'),
        '20261212_visa_ministry_workflow.sql'),
    (227, 'visa types',
        EXISTS (SELECT 1 FROM columns WHERE name = 'visa_applications.visa_type'),
        '20261215_visa_types.sql'),
    (228, 'visa residence',
        EXISTS (SELECT 1 FROM columns WHERE name = 'visa_applications.residence'),
        '20261215_visa_residence.sql'),
    (229, 'estimated program requests',
        to_regclass('public.offer_booking_requests') IS NOT NULL,
        '20261227_offer_booking_requests.sql'),
    (230, 'passport kept in the profile',
        to_regclass('public.user_passport_profiles') IS NOT NULL,
        '20261228_user_passport_profiles.sql'),
    (231, 'profile passport keys',
        EXISTS (SELECT 1 FROM columns WHERE name = 'user_passport_profiles.key_id'),
        '20261229_passport_profile_keys.sql'),
    (232, 'encrypted visa documents',
        EXISTS (SELECT 1 FROM columns WHERE name = 'visa_applications.sealed_document'),
        '20261229_visa_document_encryption.sql'),
    (234, 'payment after approval',
        EXISTS (SELECT 1 FROM columns WHERE name = 'trip_requests.paid_at')
        AND EXISTS (SELECT 1 FROM columns WHERE name = 'payment_attempts.trip_request_id'),
        '20261231_trip_request_payments.sql')
)
SELECT sort_order,
       item,
       CASE WHEN present THEN 'OK' ELSE 'MISSING' END AS status,
       fixed_by
FROM checks
ORDER BY sort_order;

-- Migrations already recorded (empty / error if the ledger is missing):
-- SELECT version, applied_at FROM public.schema_migrations ORDER BY version;
