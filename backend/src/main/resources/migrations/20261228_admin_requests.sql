-- What the administrator decides on: passports customers add and trips they
-- request. Also discounts on offers, and announcements that open one offer.
BEGIN;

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

COMMIT;
