-- Public user names (@name), shown in the profile instead of the email.
--
-- Optional: existing accounts have none until the user chooses one. Names are
-- stored in lower case, so the unique index also refuses "Ali" beside "ali".
BEGIN;

DO $$
BEGIN
    IF to_regclass('public.users') IS NULL
       OR to_regclass('public.schema_migrations') IS NULL THEN
        RAISE EXCEPTION 'Migration 20261224_usernames requires the users table and 20261101_schema_migrations';
    END IF;
END
$$;

ALTER TABLE public.users ADD COLUMN IF NOT EXISTS username VARCHAR(20) NULL;
ALTER TABLE public.users DROP CONSTRAINT IF EXISTS users_username_format;
ALTER TABLE public.users ADD CONSTRAINT users_username_format
    CHECK (username ~ '^[a-z][a-z0-9_]{3,19}$');
CREATE UNIQUE INDEX IF NOT EXISTS users_username_unique ON public.users (username);

INSERT INTO public.schema_migrations (version, name)
VALUES ('20261224_usernames', 'usernames')
ON CONFLICT (version) DO NOTHING;

COMMIT;
