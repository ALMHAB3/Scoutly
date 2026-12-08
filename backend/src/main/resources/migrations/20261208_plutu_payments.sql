-- Real payments through the Plutu gateway (https://plutu.ly).
--
-- The payment ledger so far only held simulated outcomes. A Plutu payment
-- starts as 'pending' when the customer is sent an OTP or the hosted card
-- page, and becomes 'success' or 'failed' only from Plutu's answer (an OTP
-- confirmation, or a return/callback signed with the merchant secret key).
--
-- Plutu redirects the customer's browser back without the app's API token,
-- so those requests carry no user id. They may read and settle exactly one
-- attempt: the one whose random session id the server put in
-- app.payment_session after checking Plutu's HMAC signature.
BEGIN;

DO $$
BEGIN
    IF to_regclass('public.payment_attempts') IS NULL
       OR to_regprocedure('public.zentrip_rls_user_id()') IS NULL THEN
        RAISE EXCEPTION 'Migration 20261208_plutu_payments requires 20261104_payment_attempts';
    END IF;
END
$$;

ALTER TABLE public.payment_attempts
    DROP CONSTRAINT IF EXISTS payment_attempts_status_check,
    DROP CONSTRAINT IF EXISTS payment_attempts_is_simulation_check,
    DROP CONSTRAINT IF EXISTS payment_attempts_provider_check,
    DROP CONSTRAINT IF EXISTS payment_attempts_simulation_matches_provider,
    DROP CONSTRAINT IF EXISTS payment_attempts_linked_only_when_paid;

ALTER TABLE public.payment_attempts
    ADD COLUMN IF NOT EXISTS provider VARCHAR(20) NOT NULL DEFAULT 'simulator',
    ADD COLUMN IF NOT EXISTS payment_method VARCHAR(30) NULL,
    ADD COLUMN IF NOT EXISTS gateway VARCHAR(30) NULL,
    ADD COLUMN IF NOT EXISTS process_id VARCHAR(64) NULL,
    ADD COLUMN IF NOT EXISTS transaction_id VARCHAR(64) NULL,
    ADD COLUMN IF NOT EXISTS failure_code VARCHAR(64) NULL,
    ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW();

ALTER TABLE public.payment_attempts
    ADD CONSTRAINT payment_attempts_status_check
        CHECK (status IN ('pending', 'success', 'failed')),
    ADD CONSTRAINT payment_attempts_provider_check
        CHECK (provider IN ('simulator', 'plutu')),
    ADD CONSTRAINT payment_attempts_simulation_matches_provider
        CHECK (is_simulation = (provider = 'simulator')),
    ADD CONSTRAINT payment_attempts_linked_only_when_paid
        CHECK (status = 'success'
               OR num_nonnulls(booking_id, trip_id, transfer_id) = 0);

CREATE UNIQUE INDEX IF NOT EXISTS payment_attempts_plutu_transaction_unique
    ON public.payment_attempts (transaction_id)
    WHERE transaction_id IS NOT NULL;

CREATE OR REPLACE FUNCTION public.zentrip_rls_payment_session()
RETURNS TEXT
LANGUAGE sql
STABLE
AS $$
    SELECT NULLIF(current_setting('app.payment_session', true), '')
$$;

REVOKE ALL ON FUNCTION public.zentrip_rls_payment_session() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.zentrip_rls_payment_session()
    TO zentrip_api_runtime;

DROP POLICY IF EXISTS zentrip_payment_attempts_signed_session_read
    ON public.payment_attempts;
CREATE POLICY zentrip_payment_attempts_signed_session_read
    ON public.payment_attempts FOR SELECT TO zentrip_api_runtime
    USING (provider = 'plutu'
           AND session_id = public.zentrip_rls_payment_session());

DROP POLICY IF EXISTS zentrip_payment_attempts_signed_session_settle
    ON public.payment_attempts;
CREATE POLICY zentrip_payment_attempts_signed_session_settle
    ON public.payment_attempts FOR UPDATE TO zentrip_api_runtime
    USING (provider = 'plutu'
           AND status = 'pending'
           AND session_id = public.zentrip_rls_payment_session())
    WITH CHECK (provider = 'plutu'
                AND session_id = public.zentrip_rls_payment_session()
                AND num_nonnulls(booking_id, trip_id, transfer_id) = 0);

INSERT INTO public.schema_migrations (version, name)
VALUES ('20261208_plutu_payments', 'plutu_payments')
ON CONFLICT (version) DO NOTHING;

COMMIT;
