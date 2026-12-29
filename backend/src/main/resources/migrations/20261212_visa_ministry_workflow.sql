-- Updates Libyan visa applications to reflect the real-world Ministry workflow:
-- 1. Traveler submits a pending application.
-- 2. Administrator forwards/submits the application to the Ministry
--    (status = 'submitted_to_ministry', optional ministry_reference).
-- 3. Once the Ministry issues the visa, the administrator uploads the official
--    approval document (PDF/image) and records the approval (or rejection).
-- Safe to rerun.
BEGIN;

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

COMMIT;
