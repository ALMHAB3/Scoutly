-- Announcement board: messages an administrator publishes on the home screen.
BEGIN;

DO $$
BEGIN
    IF to_regclass('public.schema_migrations') IS NULL
       OR to_regclass('public.users') IS NULL
       OR NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'zentrip_api_runtime')
       OR to_regprocedure('public.zentrip_rls_role()') IS NULL THEN
        RAISE EXCEPTION 'Migration 20261226_announcements requires users and the 20261101_role_access_rls runtime role/helpers';
    END IF;
END
$$;

CREATE TABLE IF NOT EXISTS public.announcements (
    id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    title VARCHAR(120) NOT NULL DEFAULT '',
    title_ar VARCHAR(120) NOT NULL DEFAULT '',
    body VARCHAR(1000) NOT NULL DEFAULT '',
    body_ar VARCHAR(1000) NOT NULL DEFAULT '',
    image_url VARCHAR(2048) NOT NULL DEFAULT '',
    -- Where the announcement's button leads; 'url' uses link_url.
    target VARCHAR(20) NOT NULL DEFAULT 'none'
        CHECK (target IN ('none', 'offers', 'hotels', 'cars', 'attractions', 'visa', 'url')),
    link_url VARCHAR(2048) NOT NULL DEFAULT '',
    -- First and last day it is shown (both included, Libyan time); NULL = no limit.
    starts_on DATE NULL,
    ends_on DATE NULL,
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    sort_order INTEGER NOT NULL DEFAULT 0,
    created_by BIGINT REFERENCES public.users(id) ON DELETE SET NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT announcements_have_a_title CHECK (title <> '' OR title_ar <> ''),
    CONSTRAINT announcements_url_target CHECK (target <> 'url' OR link_url LIKE 'https://%'),
    CONSTRAINT announcements_date_order CHECK (ends_on >= starts_on)
);

ALTER TABLE public.announcements ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS announcements_read ON public.announcements;
CREATE POLICY announcements_read
    ON public.announcements
    FOR SELECT TO zentrip_api_runtime
    USING (is_active);

DROP POLICY IF EXISTS announcements_admin ON public.announcements;
CREATE POLICY announcements_admin
    ON public.announcements
    FOR ALL TO zentrip_api_runtime
    USING (public.zentrip_rls_role() = 'admin')
    WITH CHECK (public.zentrip_rls_role() = 'admin');

GRANT SELECT, INSERT, UPDATE, DELETE ON public.announcements TO zentrip_api_runtime;
REVOKE ALL ON public.announcements FROM PUBLIC, anon, authenticated;

-- Pictures the admin uploads. Kept here because files beside the server are
-- lost when it is deployed again.
CREATE TABLE IF NOT EXISTS public.announcement_images (
    id UUID PRIMARY KEY,
    content_type VARCHAR(20) NOT NULL
        CHECK (content_type IN ('image/jpeg', 'image/png', 'image/webp')),
    content BYTEA NOT NULL CHECK (octet_length(content) BETWEEN 1 AND 3145728),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

ALTER TABLE public.announcement_images ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS announcement_images_read ON public.announcement_images;
CREATE POLICY announcement_images_read
    ON public.announcement_images
    FOR SELECT TO zentrip_api_runtime
    USING (TRUE);

DROP POLICY IF EXISTS announcement_images_admin ON public.announcement_images;
CREATE POLICY announcement_images_admin
    ON public.announcement_images
    FOR ALL TO zentrip_api_runtime
    USING (public.zentrip_rls_role() = 'admin')
    WITH CHECK (public.zentrip_rls_role() = 'admin');

GRANT SELECT, INSERT, DELETE ON public.announcement_images TO zentrip_api_runtime;
REVOKE ALL ON public.announcement_images FROM PUBLIC, anon, authenticated;

INSERT INTO public.schema_migrations (version, name)
VALUES ('20261226_announcements', 'announcements')
ON CONFLICT (version) DO NOTHING;

COMMIT;
