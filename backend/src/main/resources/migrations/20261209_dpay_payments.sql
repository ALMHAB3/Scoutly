-- Real payments through the DPAY gateway (https://dpay.ly) for Yusr Pay and
-- Masrafi Pay. The ledger row keeps DPAY's session id in process_id and its
-- tx_id in transaction_id, like Plutu's. Only the provider list changes.
BEGIN;

DO $$
BEGIN
    IF to_regclass('public.payment_attempts') IS NULL
       OR NOT EXISTS (SELECT 1 FROM pg_attribute
                      WHERE attrelid = to_regclass('public.payment_attempts')
                        AND attname = 'provider' AND NOT attisdropped) THEN
        RAISE EXCEPTION 'Migration 20261209_dpay_payments requires 20261208_plutu_payments';
    END IF;
END
$$;

ALTER TABLE public.payment_attempts
    DROP CONSTRAINT IF EXISTS payment_attempts_provider_check;
ALTER TABLE public.payment_attempts
    ADD CONSTRAINT payment_attempts_provider_check
        CHECK (provider IN ('simulator', 'plutu', 'dpay'));

INSERT INTO public.schema_migrations (version, name)
VALUES ('20261209_dpay_payments', 'dpay_payments')
ON CONFLICT (version) DO NOTHING;

COMMIT;
