-- The Ministry's approval document is kept sealed in the database instead of as
-- a file that anyone with its address could open and a deployment could erase.
-- Documents saved as files earlier keep approval_document_url; only the API,
-- after checking who asks, still reads them.
BEGIN;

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

COMMIT;
