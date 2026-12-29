-- Link a home-board announcement directly to one active travel offer.
BEGIN;

DO $$
BEGIN
    IF to_regclass('public.schema_migrations') IS NULL
       OR to_regclass('public.announcements') IS NULL
       OR to_regclass('public.offers') IS NULL THEN
        RAISE EXCEPTION 'Migration 20261227_announcement_offer_link requires announcements and offers';
    END IF;
END
$$;

ALTER TABLE public.announcements
    ADD COLUMN IF NOT EXISTS offer_id VARCHAR(64)
        REFERENCES public.offers(id) ON DELETE SET NULL;

CREATE INDEX IF NOT EXISTS announcements_offer_id_index
    ON public.announcements (offer_id)
    WHERE offer_id IS NOT NULL;

INSERT INTO public.schema_migrations (version, name)
VALUES ('20261227_announcement_offer_link', 'announcement_offer_link')
ON CONFLICT (version) DO NOTHING;

COMMIT;
