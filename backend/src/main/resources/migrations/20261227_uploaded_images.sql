-- Account photos and partners' hotel and car photos. Kept here because files
-- beside the server are lost when it is deployed again.
BEGIN;

DO $$
BEGIN
    IF to_regclass('public.schema_migrations') IS NULL
       OR to_regclass('public.user_profiles') IS NULL
       OR NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'zentrip_api_runtime')
       OR to_regprocedure('public.zentrip_rls_user_id()') IS NULL THEN
        RAISE EXCEPTION 'Migration 20261227_uploaded_images requires user_profiles and the 20261101_role_access_rls runtime role/helpers';
    END IF;
END
$$;

CREATE TABLE IF NOT EXISTS public.uploaded_images (
    -- The last part of the picture's address: /uploads/<file_name>.
    file_name VARCHAR(41) PRIMARY KEY
        CHECK (file_name ~ '^[0-9a-f-]{36}\.(jpg|png|webp)$'),
    content_type VARCHAR(20) NOT NULL
        CHECK (content_type IN ('image/jpeg', 'image/png', 'image/webp')),
    content BYTEA NOT NULL CHECK (octet_length(content) BETWEEN 1 AND 5242880),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

ALTER TABLE public.uploaded_images ENABLE ROW LEVEL SECURITY;

-- The pictures are public by address, as the files were.
DROP POLICY IF EXISTS uploaded_images_read ON public.uploaded_images;
CREATE POLICY uploaded_images_read
    ON public.uploaded_images
    FOR SELECT TO zentrip_api_runtime
    USING (TRUE);

-- A visitor may add a photo while signing up, before having an account.
DROP POLICY IF EXISTS uploaded_images_add ON public.uploaded_images;
CREATE POLICY uploaded_images_add
    ON public.uploaded_images
    FOR INSERT TO zentrip_api_runtime
    WITH CHECK (TRUE);

-- Users may remove only the photo their own account shows.
DROP POLICY IF EXISTS uploaded_images_remove_own ON public.uploaded_images;
CREATE POLICY uploaded_images_remove_own
    ON public.uploaded_images
    FOR DELETE TO zentrip_api_runtime
    USING (EXISTS (
        SELECT 1 FROM public.user_profiles p
        WHERE p.user_id = public.zentrip_rls_user_id()
          AND p.photo_url = '/uploads/' || uploaded_images.file_name));

GRANT SELECT, INSERT, DELETE ON public.uploaded_images TO zentrip_api_runtime;
REVOKE ALL ON public.uploaded_images FROM PUBLIC, anon, authenticated;

INSERT INTO public.schema_migrations (version, name)
VALUES ('20261227_uploaded_images', 'uploaded_images')
ON CONFLICT (version) DO NOTHING;

COMMIT;
