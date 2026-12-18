-- Purge of expired landmark search-area cache rows.
--
-- landmark_search_areas keeps one row per searched area and query. Rows
-- expire after 30 days but were never removed, so the table grew with every
-- new search. Expired rows still serve as a fallback while OpenTripMap is
-- down, so a row is only removed once it has been expired for 30 more days.
--
-- The runtime role has no DELETE grant on the table. This function performs
-- exactly this purge and nothing else, in batches, so the API can call it
-- without being able to delete arbitrary rows.
BEGIN;

DO $$
BEGIN
    IF to_regclass('public.landmark_search_areas') IS NULL THEN
        RAISE EXCEPTION 'Migration 20261218_landmark_search_area_purge requires 20261102_landmark_catalog';
    END IF;
END
$$;

CREATE OR REPLACE FUNCTION public.zentrip_purge_expired_landmark_areas()
RETURNS INTEGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    removed INTEGER;
BEGIN
    DELETE FROM public.landmark_search_areas a
    WHERE a.cache_key IN (
        SELECT s.cache_key
        FROM public.landmark_search_areas s
        WHERE s.expires_at < NOW() - INTERVAL '30 days'
        ORDER BY s.expires_at
        LIMIT 5000
    );
    GET DIAGNOSTICS removed = ROW_COUNT;
    RETURN removed;
END
$$;

REVOKE ALL ON FUNCTION public.zentrip_purge_expired_landmark_areas()
    FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.zentrip_purge_expired_landmark_areas()
    TO zentrip_api_runtime;

INSERT INTO public.schema_migrations (version, name)
VALUES ('20261218_landmark_search_area_purge', 'landmark_search_area_purge')
ON CONFLICT (version) DO NOTHING;

COMMIT;
