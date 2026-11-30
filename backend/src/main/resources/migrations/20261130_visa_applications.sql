-- Libyan visa applications submitted in the app. A customer applies, an
-- administrator approves or rejects, and an approved visa carries a visa
-- number and a prepaid SIM (eSIM) activation code for calls and internet.
-- Owner-scoped through RLS; administrators review every application.
-- Safe to rerun.
BEGIN;

DO $$
BEGIN
    IF to_regclass('public.schema_migrations') IS NULL
       OR to_regclass('public.users') IS NULL
       OR NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'zentrip_api_runtime')
       OR to_regprocedure('public.zentrip_rls_user_id()') IS NULL
       OR to_regprocedure('public.zentrip_rls_role()') IS NULL THEN
        RAISE EXCEPTION 'Migration 20261130_visa_applications requires users and the 20261101_role_access_rls runtime role/helpers';
    END IF;
END
$$;

CREATE TABLE IF NOT EXISTS public.visa_applications (
    id BIGSERIAL PRIMARY KEY,
    user_id BIGINT NOT NULL REFERENCES public.users(id) ON DELETE CASCADE,
    reference VARCHAR(32) NOT NULL UNIQUE,
    full_name VARCHAR(255) NOT NULL CHECK (length(btrim(full_name)) > 0),
    nationality VARCHAR(100) NOT NULL CHECK (length(btrim(nationality)) > 0),
    date_of_birth DATE NOT NULL,
    passport_number VARCHAR(20) NOT NULL CHECK (passport_number ~ '^[A-Z0-9]{5,20}$'),
    passport_expiry DATE NOT NULL,
    email VARCHAR(255) NOT NULL,
    phone VARCHAR(32) NOT NULL,
    arrival_date DATE NOT NULL,
    stay_days INTEGER NOT NULL CHECK (stay_days BETWEEN 1 AND 90),
    purpose VARCHAR(32) NOT NULL
        CHECK (purpose IN ('tourism', 'business', 'family', 'other')),
    status VARCHAR(16) NOT NULL DEFAULT 'pending'
        CHECK (status IN ('pending', 'approved', 'rejected')),
    visa_number VARCHAR(32) UNIQUE,
    valid_from DATE,
    valid_until DATE,
    esim_activation_code VARCHAR(64) UNIQUE,
    esim_plan VARCHAR(120),
    review_note VARCHAR(500),
    reviewed_by BIGINT REFERENCES public.users(id) ON DELETE SET NULL,
    reviewed_at TIMESTAMPTZ,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT visa_applications_approval_complete CHECK (
        status <> 'approved'
        OR (visa_number IS NOT NULL AND esim_activation_code IS NOT NULL
            AND valid_from IS NOT NULL AND valid_until IS NOT NULL)
    )
);
CREATE INDEX IF NOT EXISTS visa_applications_user_created_index
    ON public.visa_applications (user_id, created_at DESC);
CREATE INDEX IF NOT EXISTS visa_applications_status_created_index
    ON public.visa_applications (status, created_at DESC);

ALTER TABLE public.visa_applications ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS visa_applications_owner_read ON public.visa_applications;
CREATE POLICY visa_applications_owner_read
    ON public.visa_applications FOR SELECT TO zentrip_api_runtime
    USING (user_id = public.zentrip_rls_user_id());

-- Customers may only create their own pending application; the visa number
-- and SIM code are issued by an administrator.
DROP POLICY IF EXISTS visa_applications_owner_insert ON public.visa_applications;
CREATE POLICY visa_applications_owner_insert
    ON public.visa_applications FOR INSERT TO zentrip_api_runtime
    WITH CHECK (
        user_id = public.zentrip_rls_user_id()
        AND status = 'pending'
        AND visa_number IS NULL
        AND esim_activation_code IS NULL
        AND reviewed_by IS NULL
    );

DROP POLICY IF EXISTS visa_applications_admin_all ON public.visa_applications;
CREATE POLICY visa_applications_admin_all
    ON public.visa_applications FOR ALL TO zentrip_api_runtime
    USING (public.zentrip_rls_role() = 'admin')
    WITH CHECK (public.zentrip_rls_role() = 'admin');

GRANT SELECT, INSERT, UPDATE ON public.visa_applications TO zentrip_api_runtime;
GRANT USAGE, SELECT ON SEQUENCE public.visa_applications_id_seq TO zentrip_api_runtime;
REVOKE ALL ON public.visa_applications FROM PUBLIC, anon, authenticated;

INSERT INTO public.schema_migrations (version, name)
VALUES ('20261130_visa_applications', 'visa_applications')
ON CONFLICT (version) DO NOTHING;

COMMIT;
