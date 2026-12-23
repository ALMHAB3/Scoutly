-- Refresh tokens for app sessions.
--
-- Until now a sign-in gave one access token valid for 30 days. With this
-- migration a sign-in gives a short access token (1 hour) and a refresh
-- token (60 days). The app trades the refresh token for a new pair when the
-- access token expires; each refresh token works once (rotation). Using a
-- refresh token again more than a minute later means it was copied, so the
-- whole session (its family) is revoked. Within that minute it is accepted,
-- because the app retries when the network loses the first answer.
--
-- App versions that do not announce refresh support keep getting a 30-day
-- access token, so installed apps are not signed out every hour.
--
-- Like api_tokens, only hashes (SHA-256) are stored, never the tokens.
BEGIN;

DO $$
BEGIN
    IF to_regprocedure('public.zentrip_rls_user_id()') IS NULL
       OR to_regprocedure('public.zentrip_rls_role()') IS NULL
       OR to_regclass('public.api_tokens') IS NULL THEN
        RAISE EXCEPTION 'Migration 20261223_refresh_tokens requires 20261101_role_access_rls';
    END IF;
END
$$;

CREATE TABLE IF NOT EXISTS public.api_refresh_tokens (
    id BIGSERIAL PRIMARY KEY,
    user_id BIGINT NOT NULL REFERENCES public.users(id) ON DELETE CASCADE,
    family_id UUID NOT NULL,
    token_hash TEXT NOT NULL UNIQUE CHECK (token_hash ~ '^[0-9a-f]{64}$'),
    expires_at TIMESTAMPTZ NOT NULL,
    used_at TIMESTAMPTZ NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS api_refresh_tokens_user_index
    ON public.api_refresh_tokens (user_id);
CREATE INDEX IF NOT EXISTS api_refresh_tokens_family_index
    ON public.api_refresh_tokens (family_id);
CREATE INDEX IF NOT EXISTS api_refresh_tokens_expiry_index
    ON public.api_refresh_tokens (expires_at);

-- Which session (refresh family) an access token belongs to, so signing out
-- or a detected reuse ends the access tokens of that session too.
ALTER TABLE public.api_tokens
    ADD COLUMN IF NOT EXISTS refresh_family_id UUID NULL;
CREATE INDEX IF NOT EXISTS api_tokens_refresh_family_index
    ON public.api_tokens (refresh_family_id);

ALTER TABLE public.api_refresh_tokens ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.api_refresh_tokens FROM PUBLIC, anon, authenticated;
REVOKE ALL ON SEQUENCE public.api_refresh_tokens_id_seq FROM PUBLIC, anon, authenticated;
GRANT SELECT, INSERT, DELETE ON public.api_refresh_tokens TO zentrip_api_runtime;
GRANT USAGE, SELECT ON SEQUENCE public.api_refresh_tokens_id_seq TO zentrip_api_runtime;

-- Signed-in requests (runtime role) may only see, add and remove their own
-- refresh tokens: sign-in, sign-out and password change.
DROP POLICY IF EXISTS zentrip_api_refresh_tokens_owner ON public.api_refresh_tokens;
CREATE POLICY zentrip_api_refresh_tokens_owner
    ON public.api_refresh_tokens FOR ALL TO zentrip_api_runtime
    USING (user_id = public.zentrip_rls_user_id())
    WITH CHECK (
        user_id = public.zentrip_rls_user_id()
        AND public.zentrip_rls_role() IN ('admin', 'partner', 'customer')
    );

-- The refresh endpoint runs before any user is known, so RLS hides every
-- refresh token from it. This function does the whole rotation in one step:
-- it finds the token by hash, revokes the session if the token was used
-- over a minute ago, otherwise marks it used and stores the new pair in the same
-- session. Outcomes: ok, invalid, expired, reused.
CREATE OR REPLACE FUNCTION public.zentrip_rotate_refresh_token(
    p_old_hash TEXT,
    p_new_refresh_hash TEXT,
    p_new_access_hash TEXT,
    p_access_expires TIMESTAMPTZ,
    p_refresh_expires TIMESTAMPTZ
) RETURNS TABLE (user_id BIGINT, outcome TEXT)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
    v_row public.api_refresh_tokens%ROWTYPE;
BEGIN
    IF p_old_hash !~ '^[0-9a-f]{64}$'
       OR p_new_refresh_hash !~ '^[0-9a-f]{64}$'
       OR p_new_access_hash !~ '^[0-9a-f]{64}$'
       OR p_access_expires <= NOW()
       OR p_refresh_expires <= NOW()
       OR p_access_expires > NOW() + INTERVAL '1 day'
       OR p_refresh_expires > NOW() + INTERVAL '90 days' THEN
        RETURN QUERY SELECT NULL::BIGINT, 'invalid'::TEXT;
        RETURN;
    END IF;

    SELECT * INTO v_row FROM public.api_refresh_tokens t
    WHERE t.token_hash = p_old_hash
    FOR UPDATE;
    IF NOT FOUND THEN
        RETURN QUERY SELECT NULL::BIGINT, 'invalid'::TEXT;
        RETURN;
    END IF;

    IF v_row.used_at <= NOW() - INTERVAL '60 seconds' THEN
        DELETE FROM public.api_refresh_tokens t WHERE t.family_id = v_row.family_id;
        DELETE FROM public.api_tokens a WHERE a.refresh_family_id = v_row.family_id;
        RETURN QUERY SELECT v_row.user_id, 'reused'::TEXT;
        RETURN;
    END IF;

    IF v_row.expires_at <= NOW() THEN
        RETURN QUERY SELECT v_row.user_id, 'expired'::TEXT;
        RETURN;
    END IF;

    UPDATE public.api_refresh_tokens t SET used_at = COALESCE(t.used_at, NOW()) WHERE t.id = v_row.id;
    INSERT INTO public.api_refresh_tokens (user_id, family_id, token_hash, expires_at)
    VALUES (v_row.user_id, v_row.family_id, p_new_refresh_hash, p_refresh_expires);
    INSERT INTO public.api_tokens (user_id, token_hash, expires_at, refresh_family_id)
    VALUES (v_row.user_id, p_new_access_hash, p_access_expires, v_row.family_id);
    -- Old rows of this user that can no longer be used.
    DELETE FROM public.api_tokens a WHERE a.user_id = v_row.user_id AND a.expires_at <= NOW();
    DELETE FROM public.api_refresh_tokens t
    WHERE t.user_id = v_row.user_id AND t.expires_at <= NOW() - INTERVAL '1 day';
    RETURN QUERY SELECT v_row.user_id, 'ok'::TEXT;
END
$$;

REVOKE ALL ON FUNCTION public.zentrip_rotate_refresh_token(TEXT, TEXT, TEXT, TIMESTAMPTZ, TIMESTAMPTZ)
    FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.zentrip_rotate_refresh_token(TEXT, TEXT, TEXT, TIMESTAMPTZ, TIMESTAMPTZ)
    TO zentrip_api_runtime;

INSERT INTO public.schema_migrations (version, name)
VALUES ('20261223_refresh_tokens', 'refresh_tokens')
ON CONFLICT (version) DO NOTHING;

COMMIT;
