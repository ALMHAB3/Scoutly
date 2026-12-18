-- Rate limits shared by every backend instance and kept across restarts.
--
-- The sign-up, seat-hold, reset-code and reset-guess limits were held only in
-- the memory of one backend process, so a restart or a second instance reset
-- them. These functions keep the same sliding-window counts in the database.
--
-- Keys arrive already hashed (SHA-256 hex) from the backend; client addresses
-- and emails are never stored. The table is reachable only through the two
-- functions below, which are granted to the runtime role.
BEGIN;

CREATE TABLE IF NOT EXISTS public.zentrip_rate_limit_events (
    id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    key_hash CHAR(64) NOT NULL CHECK (key_hash ~ '^[0-9a-f]{64}$'),
    hit_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS zentrip_rate_limit_events_key_index
    ON public.zentrip_rate_limit_events (key_hash, hit_at);
CREATE INDEX IF NOT EXISTS zentrip_rate_limit_events_hit_index
    ON public.zentrip_rate_limit_events (hit_at);

ALTER TABLE public.zentrip_rate_limit_events ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.zentrip_rate_limit_events
    FROM PUBLIC, anon, authenticated, zentrip_api_runtime;

-- Whether the key has fewer than p_max events in the last p_window_seconds.
CREATE OR REPLACE FUNCTION public.zentrip_rate_limit_allowed(
    p_key_hash TEXT, p_window_seconds INTEGER, p_max INTEGER)
RETURNS BOOLEAN
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
    IF p_key_hash IS NULL OR p_key_hash !~ '^[0-9a-f]{64}$'
       OR p_window_seconds NOT BETWEEN 1 AND 172800
       OR p_max NOT BETWEEN 1 AND 10000 THEN
        RAISE EXCEPTION 'invalid rate limit arguments';
    END IF;
    RETURN (
        SELECT COUNT(*) < p_max
        FROM public.zentrip_rate_limit_events e
        WHERE e.key_hash = p_key_hash
          AND e.hit_at > NOW() - make_interval(secs => p_window_seconds)
    );
END
$$;

-- Records one event for the key and returns TRUE, unless it already has
-- p_max events in the window; then it records nothing and returns FALSE.
CREATE OR REPLACE FUNCTION public.zentrip_rate_limit_hit(
    p_key_hash TEXT, p_window_seconds INTEGER, p_max INTEGER)
RETURNS BOOLEAN
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    recent INTEGER;
BEGIN
    IF p_key_hash IS NULL OR p_key_hash !~ '^[0-9a-f]{64}$'
       OR p_window_seconds NOT BETWEEN 1 AND 172800
       OR p_max NOT BETWEEN 1 AND 10000 THEN
        RAISE EXCEPTION 'invalid rate limit arguments';
    END IF;

    -- Serialize concurrent hits on the same key so the count cannot be raced.
    PERFORM pg_advisory_xact_lock(hashtextextended(p_key_hash, 0));

    DELETE FROM public.zentrip_rate_limit_events e
    WHERE e.key_hash = p_key_hash
      AND e.hit_at <= NOW() - make_interval(secs => p_window_seconds);

    SELECT COUNT(*) INTO recent
    FROM public.zentrip_rate_limit_events e
    WHERE e.key_hash = p_key_hash;

    -- Now and then, drop events of keys that are no longer active. No window
    -- is longer than two days.
    IF random() < 0.01 THEN
        DELETE FROM public.zentrip_rate_limit_events e
        WHERE e.id IN (
            SELECT s.id FROM public.zentrip_rate_limit_events s
            WHERE s.hit_at < NOW() - INTERVAL '2 days'
            LIMIT 5000
        );
    END IF;

    IF recent >= p_max THEN
        RETURN FALSE;
    END IF;
    INSERT INTO public.zentrip_rate_limit_events (key_hash) VALUES (p_key_hash);
    RETURN TRUE;
END
$$;

REVOKE ALL ON FUNCTION public.zentrip_rate_limit_allowed(TEXT, INTEGER, INTEGER)
    FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.zentrip_rate_limit_hit(TEXT, INTEGER, INTEGER)
    FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.zentrip_rate_limit_allowed(TEXT, INTEGER, INTEGER)
    TO zentrip_api_runtime;
GRANT EXECUTE ON FUNCTION public.zentrip_rate_limit_hit(TEXT, INTEGER, INTEGER)
    TO zentrip_api_runtime;

INSERT INTO public.schema_migrations (version, name)
VALUES ('20261218_shared_rate_limits', 'shared_rate_limits')
ON CONFLICT (version) DO NOTHING;

COMMIT;
