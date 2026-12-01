-- Structured content for Scoutly AI chat messages (the travel package card a
-- reply proposes), so the card can be restored with the conversation.
-- Additive: the chat keeps working without this column (the backend checks
-- for it and stores text only). Existing rows stay valid (payload NULL).
-- Row access is unchanged: the existing ai_chat_messages owner policy and
-- table grants cover the new column. Safe to rerun.
BEGIN;

DO $$
BEGIN
    IF to_regclass('public.schema_migrations') IS NULL
       OR to_regclass('public.ai_chat_messages') IS NULL THEN
        RAISE EXCEPTION 'Migration 20261201_ai_chat_message_payload requires schema_migrations and ai_chat_messages';
    END IF;
END
$$;

ALTER TABLE public.ai_chat_messages
    ADD COLUMN IF NOT EXISTS payload JSONB;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conname = 'ai_chat_messages_payload_object'
          AND conrelid = 'public.ai_chat_messages'::regclass
    ) THEN
        ALTER TABLE public.ai_chat_messages
            ADD CONSTRAINT ai_chat_messages_payload_object
            CHECK (payload IS NULL OR jsonb_typeof(payload) = 'object');
    END IF;
END
$$;

INSERT INTO public.schema_migrations (version, name)
VALUES ('20261201_ai_chat_message_payload', 'ai_chat_message_payload')
ON CONFLICT (version) DO NOTHING;

COMMIT;
