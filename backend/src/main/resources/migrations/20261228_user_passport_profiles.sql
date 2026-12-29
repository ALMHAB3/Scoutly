-- RSA-wrapped AES-GCM passport data, accessible only to its owner through the API.
BEGIN;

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

COMMIT;
