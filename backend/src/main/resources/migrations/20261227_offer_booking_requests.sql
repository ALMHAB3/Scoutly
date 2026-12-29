-- Estimated weekly programs can collect booking requests without pretending
-- that flights or hotel rooms are already reserved.
BEGIN;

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

COMMIT;
