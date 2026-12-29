-- Passport profiles name the key that seals them, so an administrator can move
-- them to a new key with POST /api/admin/passport-data/reseal. Profiles without
-- a name were saved earlier; the API finds their key by trying the known ones.
BEGIN;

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

COMMIT;
