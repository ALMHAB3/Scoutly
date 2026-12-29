-- Passport requests keep the passport sealed (AES-256-GCM, wrapped with the
-- server's RSA key) instead of readable. Rows stored earlier stay readable until
-- an administrator calls POST /api/admin/passport-data/reseal.
BEGIN;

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

COMMIT;
