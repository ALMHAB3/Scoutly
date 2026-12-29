-- =====================================================================
-- Scoutly: README steps 23-34 in one file
-- =====================================================================
-- Paste the WHOLE file into Supabase SQL Editor and press Run.
--
-- BEFORE RUNNING: take a backup (Database > Backups, or pg_dump).
--
-- Everything is one transaction: either all of it is applied or nothing is.
-- It first checks that the earlier steps it needs are there, and names those
-- that are not. It is safe to rerun, also when some steps were applied before.
-- No customer rows are deleted or changed; step 33 copies the requests of the
-- former offer form to the administrator's list, once.
--
-- The last result must show OK on every row. Steps 15-22 are only checked:
-- for one that is MISSING, run the file named beside it.
--
-- The sections are the project's own migration files without their
-- BEGIN/COMMIT; scripts/test-postgres.sh checks that they stay identical.
-- =====================================================================
BEGIN;

-- Give up instead of making the live app wait behind this file.
SET LOCAL lock_timeout = '10s';

DO $$
DECLARE
    missing TEXT;
BEGIN
    SELECT string_agg(step, ', ' ORDER BY step) INTO missing
    FROM (VALUES
        ('01 schema_migrations', to_regclass('public.schema_migrations') IS NOT NULL),
        ('03 role_access_rls',
            EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'zentrip_api_runtime')
            AND to_regprocedure('public.zentrip_rls_role()') IS NOT NULL
            AND to_regprocedure('public.zentrip_rls_user_id()') IS NOT NULL),
        ('09 user_notifications', to_regclass('public.user_notifications') IS NOT NULL),
        ('13 visa_applications', to_regclass('public.visa_applications') IS NOT NULL),
        ('21 announcements', to_regclass('public.announcements') IS NOT NULL),
        ('MyPay payments (supabase_sync_to_project.sql)',
            to_regprocedure('public.zentrip_rls_payment_session()') IS NOT NULL
            AND EXISTS (SELECT 1 FROM pg_constraint
                        WHERE conrelid = to_regclass('public.payment_attempts')
                          AND pg_get_constraintdef(oid) LIKE '%mypay%'))
    ) AS needed (step, present)
    WHERE NOT present;
    IF missing IS NOT NULL THEN
        RAISE EXCEPTION 'Nothing was changed. Apply these README steps first: %', missing;
    END IF;
END
$$;


-- ---------------------------------------------------------------------
-- Step 23: 20261228_admin_requests.sql
-- ---------------------------------------------------------------------
-- What the administrator decides on: passports customers add and trips they
-- request. Also discounts on offers, and announcements that open one offer.

DO $$
BEGIN
    IF to_regclass('public.schema_migrations') IS NULL
       OR to_regclass('public.users') IS NULL
       OR to_regclass('public.offers') IS NULL
       OR to_regclass('public.announcements') IS NULL
       OR to_regclass('public.user_notifications') IS NULL
       OR NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'zentrip_api_runtime')
       OR to_regprocedure('public.zentrip_rls_role()') IS NULL
       OR to_regprocedure('public.zentrip_rls_user_id()') IS NULL THEN
        RAISE EXCEPTION 'Migration 20261228_admin_requests requires offers, 20261101_role_access_rls, 20261107_user_notifications and 20261226_announcements';
    END IF;
END
$$;

-- The price before the discount, shown struck through. What a customer pays is
-- still the flight and hotel price. NULL = no discount.
ALTER TABLE public.offers
    ADD COLUMN IF NOT EXISTS original_price_per_person DECIMAL(10,2) NULL
        CHECK (original_price_per_person > 0);

-- The offer an announcement opens when its target is 'offer'.
ALTER TABLE public.announcements
    ADD COLUMN IF NOT EXISTS offer_id VARCHAR(64) NULL
        REFERENCES public.offers(id) ON DELETE SET NULL;
ALTER TABLE public.announcements DROP CONSTRAINT IF EXISTS announcements_target_check;
ALTER TABLE public.announcements ADD CONSTRAINT announcements_target_check
    CHECK (target IN ('none', 'offers', 'offer', 'hotels', 'cars', 'attractions', 'visa', 'url'));
CREATE INDEX IF NOT EXISTS announcements_offer_index
    ON public.announcements (offer_id) WHERE offer_id IS NOT NULL;

CREATE TABLE IF NOT EXISTS public.passport_requests (
    id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    user_id BIGINT NOT NULL REFERENCES public.users(id) ON DELETE CASCADE,
    full_name VARCHAR(255) NOT NULL,
    nationality VARCHAR(100) NOT NULL,
    passport_number VARCHAR(30) NOT NULL,
    date_of_birth DATE NOT NULL,
    passport_expiry DATE NOT NULL,
    -- Kept only until the administrator decides.
    photo_type VARCHAR(20) NULL
        CHECK (photo_type IN ('image/jpeg', 'image/png', 'image/webp')),
    photo BYTEA NULL CHECK (octet_length(photo) BETWEEN 1 AND 5242880),
    status VARCHAR(20) NOT NULL DEFAULT 'pending'
        CHECK (status IN ('pending', 'approved', 'rejected')),
    review_note VARCHAR(500) NULL,
    reviewed_by BIGINT NULL REFERENCES public.users(id) ON DELETE SET NULL,
    reviewed_at TIMESTAMPTZ NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT passport_requests_rejected_with_reason
        CHECK (status <> 'rejected' OR review_note IS NOT NULL)
);
CREATE UNIQUE INDEX IF NOT EXISTS passport_requests_one_pending
    ON public.passport_requests (user_id) WHERE status = 'pending';
CREATE INDEX IF NOT EXISTS passport_requests_user_index
    ON public.passport_requests (user_id, id DESC);

-- A trip a customer asks for. No passport and no payment are needed.
CREATE TABLE IF NOT EXISTS public.trip_requests (
    id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    user_id BIGINT NOT NULL REFERENCES public.users(id) ON DELETE CASCADE,
    offer_id VARCHAR(64) NULL REFERENCES public.offers(id) ON DELETE SET NULL,
    -- The offer as it was when the customer asked.
    offer_title VARCHAR(255) NOT NULL,
    offer_title_ar VARCHAR(255) NOT NULL DEFAULT '',
    price_per_person DECIMAL(10,2) NOT NULL,
    duration_nights SMALLINT NOT NULL,
    start_date DATE NOT NULL,
    travelers SMALLINT NOT NULL CHECK (travelers BETWEEN 1 AND 20),
    phone VARCHAR(32) NOT NULL,
    note VARCHAR(500) NOT NULL DEFAULT '',
    status VARCHAR(20) NOT NULL DEFAULT 'pending'
        CHECK (status IN ('pending', 'approved', 'rejected')),
    review_note VARCHAR(500) NULL,
    reviewed_by BIGINT NULL REFERENCES public.users(id) ON DELETE SET NULL,
    reviewed_at TIMESTAMPTZ NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE UNIQUE INDEX IF NOT EXISTS trip_requests_one_pending_per_offer
    ON public.trip_requests (user_id, offer_id) WHERE status = 'pending';
CREATE INDEX IF NOT EXISTS trip_requests_user_index
    ON public.trip_requests (user_id, id DESC);
CREATE INDEX IF NOT EXISTS trip_requests_offer_index
    ON public.trip_requests (offer_id);

-- Customers read and add their own requests; only an administrator decides.
DO $$
DECLARE
    name TEXT;
BEGIN
    FOREACH name IN ARRAY ARRAY['passport_requests', 'trip_requests'] LOOP
        EXECUTE format('ALTER TABLE public.%I ENABLE ROW LEVEL SECURITY', name);
        EXECUTE format('DROP POLICY IF EXISTS %I ON public.%I', name || '_owner_read', name);
        EXECUTE format('CREATE POLICY %I ON public.%I FOR SELECT TO zentrip_api_runtime
            USING (user_id = public.zentrip_rls_user_id())', name || '_owner_read', name);
        EXECUTE format('DROP POLICY IF EXISTS %I ON public.%I', name || '_owner_insert', name);
        EXECUTE format('CREATE POLICY %I ON public.%I FOR INSERT TO zentrip_api_runtime
            WITH CHECK (user_id = public.zentrip_rls_user_id() AND status = ''pending''
                AND review_note IS NULL AND reviewed_by IS NULL AND reviewed_at IS NULL)',
            name || '_owner_insert', name);
        EXECUTE format('DROP POLICY IF EXISTS %I ON public.%I', name || '_admin', name);
        EXECUTE format('CREATE POLICY %I ON public.%I FOR ALL TO zentrip_api_runtime
            USING (public.zentrip_rls_role() = ''admin'')
            WITH CHECK (public.zentrip_rls_role() = ''admin'')', name || '_admin', name);
        EXECUTE format('GRANT SELECT, INSERT, UPDATE ON public.%I TO zentrip_api_runtime', name);
        EXECUTE format('REVOKE ALL ON public.%I FROM PUBLIC, anon, authenticated', name);
    END LOOP;
END
$$;

-- The decision reaches the customer's inbox.
DROP POLICY IF EXISTS user_notifications_admin_insert ON public.user_notifications;
CREATE POLICY user_notifications_admin_insert
    ON public.user_notifications
    FOR INSERT TO zentrip_api_runtime
    WITH CHECK (public.zentrip_rls_role() = 'admin');

INSERT INTO public.schema_migrations (version, name)
VALUES ('20261228_admin_requests', 'admin_requests')
ON CONFLICT (version) DO NOTHING;

-- ---------------------------------------------------------------------
-- Step 24: 20261229_passport_encryption.sql
-- ---------------------------------------------------------------------
-- Passport requests keep the passport sealed (AES-256-GCM, wrapped with the
-- server's RSA key) instead of readable. Rows stored earlier stay readable until
-- an administrator calls POST /api/admin/passport-data/reseal.

DO $$
BEGIN
    IF to_regclass('public.schema_migrations') IS NULL
       OR to_regclass('public.passport_requests') IS NULL THEN
        RAISE EXCEPTION 'Migration 20261229_passport_encryption requires 20261228_admin_requests';
    END IF;
END
$$;

ALTER TABLE public.passport_requests
    ADD COLUMN IF NOT EXISTS key_id VARCHAR(16) NULL,
    ADD COLUMN IF NOT EXISTS sealed_details BYTEA NULL,
    ADD COLUMN IF NOT EXISTS sealed_photo BYTEA NULL,
    ALTER COLUMN full_name DROP NOT NULL,
    ALTER COLUMN nationality DROP NOT NULL,
    ALTER COLUMN passport_number DROP NOT NULL,
    ALTER COLUMN date_of_birth DROP NOT NULL,
    ALTER COLUMN passport_expiry DROP NOT NULL;

-- Either sealed with nothing readable left, or a complete earlier row.
ALTER TABLE public.passport_requests
    DROP CONSTRAINT IF EXISTS passport_requests_sealed_or_earlier;
ALTER TABLE public.passport_requests
    ADD CONSTRAINT passport_requests_sealed_or_earlier CHECK (
        (key_id IS NOT NULL AND sealed_details IS NOT NULL
         AND num_nonnulls(full_name, nationality, passport_number,
                          date_of_birth, passport_expiry, photo) = 0)
        OR
        (num_nonnulls(key_id, sealed_details, sealed_photo) = 0
         AND num_nulls(full_name, nationality, passport_number,
                       date_of_birth, passport_expiry) = 0)
    );

INSERT INTO public.schema_migrations (version, name)
VALUES ('20261229_passport_encryption', 'passport_encryption')
ON CONFLICT (version) DO NOTHING;

-- ---------------------------------------------------------------------
-- Step 25: 20261229_visa_passport_encryption.sql
-- ---------------------------------------------------------------------
-- Visa applications keep the passport sealed (AES-256-GCM, wrapped with the
-- server's RSA key) instead of readable. Rows stored earlier stay readable until
-- an administrator calls POST /api/admin/passport-data/reseal.

DO $$
BEGIN
    IF to_regclass('public.schema_migrations') IS NULL
       OR to_regclass('public.visa_applications') IS NULL THEN
        RAISE EXCEPTION 'Migration 20261229_visa_passport_encryption requires 20261130_visa_applications';
    END IF;
END
$$;

ALTER TABLE public.visa_applications
    ADD COLUMN IF NOT EXISTS key_id VARCHAR(16) NULL,
    ADD COLUMN IF NOT EXISTS sealed_details BYTEA NULL,
    ALTER COLUMN full_name DROP NOT NULL,
    ALTER COLUMN nationality DROP NOT NULL,
    ALTER COLUMN passport_number DROP NOT NULL,
    ALTER COLUMN date_of_birth DROP NOT NULL,
    ALTER COLUMN passport_expiry DROP NOT NULL;

-- Either sealed with nothing readable left, or a complete earlier row.
ALTER TABLE public.visa_applications
    DROP CONSTRAINT IF EXISTS visa_applications_sealed_or_earlier;
ALTER TABLE public.visa_applications
    ADD CONSTRAINT visa_applications_sealed_or_earlier CHECK (
        (key_id IS NOT NULL AND sealed_details IS NOT NULL
         AND num_nonnulls(full_name, nationality, passport_number,
                          date_of_birth, passport_expiry) = 0)
        OR
        (num_nonnulls(key_id, sealed_details) = 0
         AND num_nulls(full_name, nationality, passport_number,
                       date_of_birth, passport_expiry) = 0)
    );

INSERT INTO public.schema_migrations (version, name)
VALUES ('20261229_visa_passport_encryption', 'visa_passport_encryption')
ON CONFLICT (version) DO NOTHING;

-- ---------------------------------------------------------------------
-- Step 26: 20261212_visa_ministry_workflow.sql
-- ---------------------------------------------------------------------
-- Updates Libyan visa applications to reflect the real-world Ministry workflow:
-- 1. Traveler submits a pending application.
-- 2. Administrator forwards/submits the application to the Ministry
--    (status = 'submitted_to_ministry', optional ministry_reference).
-- 3. Once the Ministry issues the visa, the administrator uploads the official
--    approval document (PDF/image) and records the approval (or rejection).
-- Safe to rerun.

DO $$
BEGIN
    IF to_regclass('public.visa_applications') IS NULL
       OR to_regclass('public.schema_migrations') IS NULL THEN
        RAISE EXCEPTION 'Migration 20261212_visa_ministry_workflow requires 20261130_visa_applications';
    END IF;
END
$$;

ALTER TABLE public.visa_applications
    ADD COLUMN IF NOT EXISTS ministry_reference VARCHAR(64),
    ADD COLUMN IF NOT EXISTS submitted_to_ministry_at TIMESTAMPTZ,
    ADD COLUMN IF NOT EXISTS submitted_by BIGINT REFERENCES public.users(id) ON DELETE SET NULL,
    ADD COLUMN IF NOT EXISTS approval_document_url VARCHAR(500),
    ADD COLUMN IF NOT EXISTS approval_document_name VARCHAR(255);

ALTER TABLE public.visa_applications
    DROP CONSTRAINT IF EXISTS visa_applications_status_check;

ALTER TABLE public.visa_applications
    ADD CONSTRAINT visa_applications_status_check
    CHECK (status IN ('pending', 'submitted_to_ministry', 'approved', 'rejected'));

DROP POLICY IF EXISTS visa_applications_owner_insert ON public.visa_applications;
-- 'submitted_to_ministry' does not fit the original 16 characters. The policy
-- reads the column, so it can only be widened while the policy is dropped.
ALTER TABLE public.visa_applications
    ALTER COLUMN status TYPE VARCHAR(32);
CREATE POLICY visa_applications_owner_insert
    ON public.visa_applications FOR INSERT TO zentrip_api_runtime
    WITH CHECK (
        user_id = public.zentrip_rls_user_id()
        AND status = 'pending'
        AND visa_number IS NULL
        AND esim_activation_code IS NULL
        AND reviewed_by IS NULL
        AND submitted_by IS NULL
        AND submitted_to_ministry_at IS NULL
        AND approval_document_url IS NULL
        AND approval_document_name IS NULL
    );

INSERT INTO public.schema_migrations (version, name)
VALUES ('20261212_visa_ministry_workflow', 'visa_ministry_workflow')
ON CONFLICT (version) DO NOTHING;

-- ---------------------------------------------------------------------
-- Step 27: 20261215_visa_types.sql
-- ---------------------------------------------------------------------
-- Visa type replaces purpose of visit; optional referral reference; stays up to a year.
ALTER TABLE IF EXISTS public.visa_applications ADD COLUMN IF NOT EXISTS visa_type VARCHAR(32);
ALTER TABLE IF EXISTS public.visa_applications ADD COLUMN IF NOT EXISTS referral_reference VARCHAR(100);

-- purpose is legacy: new applications send visa_type instead, old rows keep their value.
ALTER TABLE IF EXISTS public.visa_applications ALTER COLUMN purpose DROP NOT NULL;

-- Stays of six months and one year are visa classes now, so the old 90 day ceiling no longer holds.
ALTER TABLE IF EXISTS public.visa_applications DROP CONSTRAINT IF EXISTS visa_applications_stay_days_check;
ALTER TABLE IF EXISTS public.visa_applications ADD CONSTRAINT visa_applications_stay_days_check CHECK (stay_days BETWEEN 1 AND 365);

ALTER TABLE IF EXISTS public.visa_applications DROP CONSTRAINT IF EXISTS visa_applications_visa_type_check;
ALTER TABLE IF EXISTS public.visa_applications ADD CONSTRAINT visa_applications_visa_type_check CHECK (visa_type IS NULL OR visa_type IN ('visit_single', 'family_reunification', 'work', 'business_single_1m', 'single_3m', 'multiple_6m', 'multiple_12m'));

COMMENT ON COLUMN public.visa_applications.visa_type IS 'Visa class chosen by the applicant; see VISA_TYPES in VisaController';
COMMENT ON COLUMN public.visa_applications.referral_reference IS 'Optional referral or approval reference from the Passport and Immigration Office';

-- ---------------------------------------------------------------------
-- Step 28: 20261215_visa_residence.sql
-- ---------------------------------------------------------------------
-- Country of residence for the visa applicant, separate from nationality.
-- Nullable on purpose: applications created before this column existed keep working.
ALTER TABLE IF EXISTS public.visa_applications
    ADD COLUMN IF NOT EXISTS residence VARCHAR(100);

COMMENT ON COLUMN public.visa_applications.residence IS
    'Applicant country of residence (country name as shown in the app), separate from nationality';

-- ---------------------------------------------------------------------
-- Step 29: 20261227_offer_booking_requests.sql
-- ---------------------------------------------------------------------
-- Estimated weekly programs can collect booking requests without pretending
-- that flights or hotel rooms are already reserved.

DO $$
BEGIN
    IF to_regclass('public.schema_migrations') IS NULL
       OR to_regclass('public.users') IS NULL
       OR to_regclass('public.offers') IS NULL
       OR NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'zentrip_api_runtime')
       OR to_regprocedure('public.zentrip_rls_role()') IS NULL
       OR to_regprocedure('public.zentrip_rls_user_id()') IS NULL THEN
        RAISE EXCEPTION 'Migration 20261227_offer_booking_requests requires offers and the 20261101_role_access_rls runtime role/helpers';
    END IF;
END
$$;

CREATE TABLE IF NOT EXISTS public.offer_booking_requests (
    id BIGSERIAL PRIMARY KEY,
    reference VARCHAR(20) NOT NULL UNIQUE
        CHECK (reference ~ '^OR-[A-F0-9]{8}$'),
    user_id BIGINT NOT NULL
        REFERENCES public.users(id) ON DELETE CASCADE,
    offer_id VARCHAR(64) NOT NULL
        REFERENCES public.offers(id) ON DELETE RESTRICT,
    offer_title VARCHAR(255) NOT NULL,
    offer_title_ar VARCHAR(255) NOT NULL DEFAULT '',
    offer_location VARCHAR(255) NOT NULL DEFAULT '',
    offer_image_url VARCHAR(2048) NOT NULL DEFAULT '',
    estimated_price_usd NUMERIC(10,2) NOT NULL
        CHECK (estimated_price_usd >= 0),
    preferred_travel_date DATE NOT NULL,
    travelers SMALLINT NOT NULL CHECK (travelers BETWEEN 1 AND 10),
    customer_note TEXT NOT NULL DEFAULT ''
        CHECK (length(customer_note) <= 1000),
    status VARCHAR(32) NOT NULL DEFAULT 'pending'
        CHECK (status IN ('pending', 'availability_confirmed', 'unavailable')),
    confirmed_price_usd NUMERIC(10,2)
        CHECK (confirmed_price_usd IS NULL OR confirmed_price_usd > 0),
    admin_note TEXT NOT NULL DEFAULT ''
        CHECK (length(admin_note) <= 1000),
    reviewed_by BIGINT REFERENCES public.users(id) ON DELETE SET NULL,
    reviewed_at TIMESTAMPTZ,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS offer_booking_requests_user_created_index
    ON public.offer_booking_requests (user_id, created_at DESC, id DESC);
CREATE INDEX IF NOT EXISTS offer_booking_requests_status_created_index
    ON public.offer_booking_requests (status, created_at DESC, id DESC);
CREATE UNIQUE INDEX IF NOT EXISTS offer_booking_requests_pending_offer_date_unique
    ON public.offer_booking_requests (user_id, offer_id, preferred_travel_date)
    WHERE status = 'pending';

ALTER TABLE public.offer_booking_requests ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS offer_booking_requests_owner_read
    ON public.offer_booking_requests;
CREATE POLICY offer_booking_requests_owner_read
    ON public.offer_booking_requests
    FOR SELECT TO zentrip_api_runtime
    USING (
        public.zentrip_rls_role() = 'customer'
        AND user_id = public.zentrip_rls_user_id()
    );

DROP POLICY IF EXISTS offer_booking_requests_owner_insert
    ON public.offer_booking_requests;
CREATE POLICY offer_booking_requests_owner_insert
    ON public.offer_booking_requests
    FOR INSERT TO zentrip_api_runtime
    WITH CHECK (
        public.zentrip_rls_role() = 'customer'
        AND user_id = public.zentrip_rls_user_id()
    );

DROP POLICY IF EXISTS offer_booking_requests_admin
    ON public.offer_booking_requests;
CREATE POLICY offer_booking_requests_admin
    ON public.offer_booking_requests
    FOR ALL TO zentrip_api_runtime
    USING (public.zentrip_rls_role() = 'admin')
    WITH CHECK (public.zentrip_rls_role() = 'admin');

GRANT SELECT, INSERT, UPDATE ON public.offer_booking_requests
    TO zentrip_api_runtime;
GRANT USAGE, SELECT ON SEQUENCE public.offer_booking_requests_id_seq
    TO zentrip_api_runtime;
REVOKE ALL ON public.offer_booking_requests FROM PUBLIC, anon, authenticated;

INSERT INTO public.schema_migrations (version, name)
VALUES ('20261227_offer_booking_requests', 'offer_booking_requests')
ON CONFLICT (version) DO NOTHING;

-- ---------------------------------------------------------------------
-- Step 30: 20261228_user_passport_profiles.sql
-- ---------------------------------------------------------------------
-- RSA-wrapped AES-GCM passport data, accessible only to its owner through the API.

DO $$
BEGIN
    IF to_regclass('public.schema_migrations') IS NULL
       OR to_regclass('public.users') IS NULL
       OR NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'zentrip_api_runtime')
       OR to_regprocedure('public.zentrip_rls_user_id()') IS NULL THEN
        RAISE EXCEPTION 'Migration 20261228_user_passport_profiles requires the core user and RLS runtime migration';
    END IF;
END
$$;

CREATE TABLE IF NOT EXISTS public.user_passport_profiles (
    user_id BIGINT PRIMARY KEY REFERENCES public.users(id) ON DELETE CASCADE,
    profile_key_envelope BYTEA NOT NULL
        CHECK (octet_length(profile_key_envelope) = 384),
    profile_nonce BYTEA NOT NULL
        CHECK (octet_length(profile_nonce) = 12),
    profile_ciphertext BYTEA NOT NULL
        CHECK (octet_length(profile_ciphertext) BETWEEN 17 AND 8192),
    image_key_envelope BYTEA,
    image_nonce BYTEA,
    image_ciphertext BYTEA,
    passport_image_content_type VARCHAR(20)
        CHECK (passport_image_content_type IS NULL
               OR passport_image_content_type IN ('image/jpeg', 'image/png', 'image/webp')),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT user_passport_profiles_image_fields_consistent CHECK (
        (image_key_envelope IS NULL
         AND image_nonce IS NULL
         AND image_ciphertext IS NULL
         AND passport_image_content_type IS NULL)
        OR
        (octet_length(image_key_envelope) = 384
         AND octet_length(image_nonce) = 12
         AND octet_length(image_ciphertext) BETWEEN 17 AND 5242896
         AND passport_image_content_type IS NOT NULL)
    )
);

ALTER TABLE public.user_passport_profiles ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS user_passport_profiles_owner_all
    ON public.user_passport_profiles;
CREATE POLICY user_passport_profiles_owner_all
    ON public.user_passport_profiles FOR ALL TO zentrip_api_runtime
    USING (user_id = public.zentrip_rls_user_id())
    WITH CHECK (user_id = public.zentrip_rls_user_id());

GRANT SELECT, INSERT, UPDATE, DELETE
    ON public.user_passport_profiles TO zentrip_api_runtime;
REVOKE ALL ON public.user_passport_profiles FROM PUBLIC, anon, authenticated;

INSERT INTO public.schema_migrations (version, name)
VALUES ('20261228_user_passport_profiles', 'user_passport_profiles')
ON CONFLICT (version) DO NOTHING;

-- ---------------------------------------------------------------------
-- Step 31: 20261229_passport_profile_keys.sql
-- ---------------------------------------------------------------------
-- Passport profiles name the key that seals them, so an administrator can move
-- them to a new key with POST /api/admin/passport-data/reseal. Profiles without
-- a name were saved earlier; the API finds their key by trying the known ones.

DO $$
BEGIN
    IF to_regclass('public.schema_migrations') IS NULL
       OR to_regclass('public.user_passport_profiles') IS NULL
       OR to_regprocedure('public.zentrip_rls_role()') IS NULL THEN
        RAISE EXCEPTION 'Migration 20261229_passport_profile_keys requires 20261228_user_passport_profiles';
    END IF;
END
$$;

ALTER TABLE public.user_passport_profiles
    ADD COLUMN IF NOT EXISTS key_id VARCHAR(16) NULL;

-- 384 bytes is a 3072-bit key; larger keys are allowed too.
ALTER TABLE public.user_passport_profiles
    DROP CONSTRAINT IF EXISTS user_passport_profiles_profile_key_envelope_check,
    DROP CONSTRAINT IF EXISTS user_passport_profiles_image_fields_consistent;
ALTER TABLE public.user_passport_profiles
    ADD CONSTRAINT user_passport_profiles_profile_key_envelope_check
        CHECK (octet_length(profile_key_envelope) BETWEEN 384 AND 1024),
    ADD CONSTRAINT user_passport_profiles_image_fields_consistent CHECK (
        num_nonnulls(image_key_envelope, image_nonce, image_ciphertext,
                     passport_image_content_type) = 0
        OR (num_nulls(image_key_envelope, image_nonce, image_ciphertext,
                      passport_image_content_type) = 0
            AND octet_length(image_key_envelope) BETWEEN 384 AND 1024
            AND octet_length(image_nonce) = 12
            AND octet_length(image_ciphertext) BETWEEN 17 AND 5242896)
    );

-- Only for resealing: the rows are encrypted and no screen lists them.
DROP POLICY IF EXISTS user_passport_profiles_admin_read ON public.user_passport_profiles;
CREATE POLICY user_passport_profiles_admin_read
    ON public.user_passport_profiles FOR SELECT TO zentrip_api_runtime
    USING (public.zentrip_rls_role() = 'admin');
DROP POLICY IF EXISTS user_passport_profiles_admin_update ON public.user_passport_profiles;
CREATE POLICY user_passport_profiles_admin_update
    ON public.user_passport_profiles FOR UPDATE TO zentrip_api_runtime
    USING (public.zentrip_rls_role() = 'admin')
    WITH CHECK (public.zentrip_rls_role() = 'admin');

INSERT INTO public.schema_migrations (version, name)
VALUES ('20261229_passport_profile_keys', 'passport_profile_keys')
ON CONFLICT (version) DO NOTHING;

-- ---------------------------------------------------------------------
-- Step 32: 20261229_visa_document_encryption.sql
-- ---------------------------------------------------------------------
-- The Ministry's approval document is kept sealed in the database instead of as
-- a file that anyone with its address could open and a deployment could erase.
-- Documents saved as files earlier keep approval_document_url; only the API,
-- after checking who asks, still reads them.

DO $$
BEGIN
    IF to_regclass('public.schema_migrations') IS NULL
       OR NOT EXISTS (SELECT 1 FROM pg_attribute
                      WHERE attrelid = to_regclass('public.visa_applications')
                        AND attname = 'approval_document_url' AND NOT attisdropped) THEN
        RAISE EXCEPTION 'Migration 20261229_visa_document_encryption requires 20261212_visa_ministry_workflow';
    END IF;
END
$$;

ALTER TABLE public.visa_applications
    ADD COLUMN IF NOT EXISTS document_key_id VARCHAR(16) NULL,
    ADD COLUMN IF NOT EXISTS sealed_document BYTEA NULL;
ALTER TABLE public.visa_applications
    DROP CONSTRAINT IF EXISTS visa_applications_document_sealed;
ALTER TABLE public.visa_applications
    ADD CONSTRAINT visa_applications_document_sealed
        CHECK ((document_key_id IS NULL) = (sealed_document IS NULL));

-- Only an administrator attaches a document.
DROP POLICY IF EXISTS visa_applications_owner_insert ON public.visa_applications;
CREATE POLICY visa_applications_owner_insert
    ON public.visa_applications FOR INSERT TO zentrip_api_runtime
    WITH CHECK (
        user_id = public.zentrip_rls_user_id()
        AND status = 'pending'
        AND visa_number IS NULL
        AND esim_activation_code IS NULL
        AND reviewed_by IS NULL
        AND submitted_by IS NULL
        AND submitted_to_ministry_at IS NULL
        AND approval_document_url IS NULL
        AND approval_document_name IS NULL
        AND sealed_document IS NULL
    );

INSERT INTO public.schema_migrations (version, name)
VALUES ('20261229_visa_document_encryption', 'visa_document_encryption')
ON CONFLICT (version) DO NOTHING;


-- ---------------------------------------------------------------------
-- Step 33: 20261230_offer_requests_to_admin.sql
-- ---------------------------------------------------------------------
-- Every request for an offer now waits in trip_requests for the administrator.
-- Copies what customers sent with the former program form; nothing is deleted.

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


-- ---------------------------------------------------------------------
-- Step 34: 20261231_trip_request_payments.sql
-- ---------------------------------------------------------------------
-- The customer pays for a trip request once an administrator approved it.

DO $$
BEGIN
    IF to_regclass('public.schema_migrations') IS NULL
       OR to_regclass('public.trip_requests') IS NULL
       OR NOT EXISTS (SELECT 1 FROM public.schema_migrations
                      WHERE version = '20261210_mypay_payments') THEN
        RAISE EXCEPTION 'Migration 20261231_trip_request_payments requires 20261210_mypay_payments and 20261228_admin_requests';
    END IF;
END
$$;

-- The request a payment is for: known from the start of the checkout, so that
-- a payment is found again when the app was closed before it could say so.
ALTER TABLE public.payment_attempts
    ADD COLUMN IF NOT EXISTS trip_request_id BIGINT NULL
        REFERENCES public.trip_requests(id) ON DELETE SET NULL;
CREATE INDEX IF NOT EXISTS payment_attempts_trip_request_index
    ON public.payment_attempts (trip_request_id) WHERE trip_request_id IS NOT NULL;
-- One payment pays for one thing.
ALTER TABLE public.payment_attempts
    DROP CONSTRAINT IF EXISTS payment_attempts_single_booking_link;
ALTER TABLE public.payment_attempts
    ADD CONSTRAINT payment_attempts_single_booking_link
        CHECK (num_nonnulls(booking_id, trip_id, transfer_id, trip_request_id) <= 1);

-- The payment that settled the request, and what the customer was charged.
ALTER TABLE public.trip_requests
    ADD COLUMN IF NOT EXISTS payment_attempt_id BIGINT NULL UNIQUE
        REFERENCES public.payment_attempts(id) ON DELETE SET NULL,
    ADD COLUMN IF NOT EXISTS paid_at TIMESTAMPTZ NULL,
    ADD COLUMN IF NOT EXISTS paid_amount NUMERIC(12, 2) NULL,
    ADD COLUMN IF NOT EXISTS paid_currency VARCHAR(3) NULL;
ALTER TABLE public.trip_requests
    DROP CONSTRAINT IF EXISTS trip_requests_paid_when_approved;
ALTER TABLE public.trip_requests
    ADD CONSTRAINT trip_requests_paid_when_approved
        CHECK (paid_at IS NULL OR (status = 'approved'
            AND paid_amount IS NOT NULL AND paid_currency IS NOT NULL));

-- The only change customers can make: an approved request becomes paid, with
-- their own successful payment for it.
DROP POLICY IF EXISTS trip_requests_owner_pay ON public.trip_requests;
CREATE POLICY trip_requests_owner_pay
    ON public.trip_requests FOR UPDATE TO zentrip_api_runtime
    USING (user_id = public.zentrip_rls_user_id()
           AND status = 'approved' AND paid_at IS NULL)
    WITH CHECK (user_id = public.zentrip_rls_user_id()
                AND status = 'approved' AND paid_at IS NOT NULL
                AND EXISTS (SELECT 1 FROM public.payment_attempts p
                            WHERE p.id = payment_attempt_id
                              AND p.trip_request_id = trip_requests.id
                              AND p.user_id = public.zentrip_rls_user_id()
                              AND p.status = 'success'));

INSERT INTO public.schema_migrations (version, name)
VALUES ('20261231_trip_request_payments', 'trip_request_payments')
ON CONFLICT (version) DO NOTHING;

COMMIT;


-- ---------------------------------------------------------------------
-- Result: every row must be OK (read-only)
-- ---------------------------------------------------------------------
WITH columns AS (
    SELECT relation.relname || '.' || attribute.attname AS name
    FROM pg_attribute AS attribute
    JOIN pg_class AS relation ON relation.oid = attribute.attrelid
    WHERE relation.relnamespace = 'public'::regnamespace
      AND attribute.attnum > 0 AND NOT attribute.attisdropped
),
checks (step, item, present, fixed_by) AS (
    VALUES
    (15, 'seats held by other customers',
        to_regprocedure('public.zentrip_flight_seat_occupancy(bigint)') IS NOT NULL,
        '20261213_flight_seat_occupancy.sql'),
    (16, 'landmark cache cleanup (optional)',
        to_regprocedure('public.zentrip_purge_expired_landmark_areas()') IS NOT NULL,
        '20261218_landmark_search_area_purge.sql'),
    (17, 'shared rate limits (optional)',
        to_regclass('public.zentrip_rate_limit_events') IS NOT NULL,
        '20261218_shared_rate_limits.sql'),
    (18, 'taxi driver details',
        EXISTS (SELECT 1 FROM columns WHERE name = 'transfers.driver_name'),
        '20261222_transfer_driver_details.sql'),
    (19, 'refresh tokens',
        to_regclass('public.api_refresh_tokens') IS NOT NULL,
        '20261223_refresh_tokens.sql'),
    (20, 'user names',
        EXISTS (SELECT 1 FROM columns WHERE name = 'users.username'),
        '20261224_usernames.sql'),
    (21, 'announcements',
        to_regclass('public.announcements') IS NOT NULL,
        '20261226_announcements.sql'),
    (22, 'uploaded images',
        to_regclass('public.uploaded_images') IS NOT NULL,
        '20261227_uploaded_images.sql'),
    (23, 'trip and passport requests',
        to_regclass('public.trip_requests') IS NOT NULL
        AND EXISTS (SELECT 1 FROM columns WHERE name = 'announcements.offer_id'),
        '20261228_admin_requests.sql'),
    (24, 'encrypted passport requests',
        EXISTS (SELECT 1 FROM columns WHERE name = 'passport_requests.sealed_details'),
        '20261229_passport_encryption.sql'),
    (25, 'encrypted visa passports',
        EXISTS (SELECT 1 FROM columns WHERE name = 'visa_applications.sealed_details'),
        '20261229_visa_passport_encryption.sql'),
    (26, 'visa Ministry workflow',
        EXISTS (SELECT 1 FROM columns WHERE name = 'visa_applications.approval_document_url'),
        '20261212_visa_ministry_workflow.sql'),
    (27, 'visa types',
        EXISTS (SELECT 1 FROM columns WHERE name = 'visa_applications.visa_type'),
        '20261215_visa_types.sql'),
    (28, 'visa residence',
        EXISTS (SELECT 1 FROM columns WHERE name = 'visa_applications.residence'),
        '20261215_visa_residence.sql'),
    (29, 'estimated program requests',
        to_regclass('public.offer_booking_requests') IS NOT NULL,
        '20261227_offer_booking_requests.sql'),
    (30, 'passport kept in the profile',
        to_regclass('public.user_passport_profiles') IS NOT NULL,
        '20261228_user_passport_profiles.sql'),
    (31, 'profile passport keys',
        EXISTS (SELECT 1 FROM columns WHERE name = 'user_passport_profiles.key_id'),
        '20261229_passport_profile_keys.sql'),
    (32, 'encrypted visa documents',
        EXISTS (SELECT 1 FROM columns WHERE name = 'visa_applications.sealed_document'),
        '20261229_visa_document_encryption.sql'),
    (33, 'former offer requests sent to the administrator',
        EXISTS (SELECT 1 FROM public.schema_migrations
                WHERE version = '20261230_offer_requests_to_admin'),
        '20261230_offer_requests_to_admin.sql'),
    (34, 'payment after approval',
        EXISTS (SELECT 1 FROM columns WHERE name = 'trip_requests.paid_at')
        AND EXISTS (SELECT 1 FROM columns WHERE name = 'payment_attempts.trip_request_id'),
        '20261231_trip_request_payments.sql')
)
SELECT step, item, CASE WHEN present THEN 'OK' ELSE 'MISSING' END AS status, fixed_by
FROM checks
ORDER BY step;
