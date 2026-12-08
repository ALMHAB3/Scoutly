-- Real payments through MyPay (https://mypay.ly): the customer pays on
-- MyPay's hosted page (Sadad, Edfaali, Yusr Pay, Masrafi Pay). process_id
-- keeps MyPay's payment token; the outcome comes only from MyPay's status
-- enquiry, made by the server.
--
-- MyPay sends the browser back without the app's API token. That request
-- may read and settle exactly the one attempt whose random session id the
-- server put in app.payment_session (Plutu's return no longer exists). The
-- provider list keeps 'plutu' so earlier ledger rows stay valid.
BEGIN;

DO $$
BEGIN
    IF to_regprocedure('public.zentrip_rls_payment_session()') IS NULL
       OR NOT EXISTS (SELECT 1 FROM pg_attribute
                      WHERE attrelid = to_regclass('public.payment_attempts')
                        AND attname = 'provider' AND NOT attisdropped) THEN
        RAISE EXCEPTION 'Migration 20261210_mypay_payments requires 20261208_plutu_payments';
    END IF;
END
$$;

ALTER TABLE public.payment_attempts
    DROP CONSTRAINT IF EXISTS payment_attempts_provider_check;
ALTER TABLE public.payment_attempts
    ADD CONSTRAINT payment_attempts_provider_check
        CHECK (provider IN ('simulator', 'plutu', 'mypay'));

DROP POLICY IF EXISTS zentrip_payment_attempts_signed_session_read
    ON public.payment_attempts;
CREATE POLICY zentrip_payment_attempts_signed_session_read
    ON public.payment_attempts FOR SELECT TO zentrip_api_runtime
    USING (provider = 'mypay'
           AND session_id = public.zentrip_rls_payment_session());

DROP POLICY IF EXISTS zentrip_payment_attempts_signed_session_settle
    ON public.payment_attempts;
CREATE POLICY zentrip_payment_attempts_signed_session_settle
    ON public.payment_attempts FOR UPDATE TO zentrip_api_runtime
    USING (provider = 'mypay'
           AND status = 'pending'
           AND session_id = public.zentrip_rls_payment_session())
    WITH CHECK (provider = 'mypay'
                AND session_id = public.zentrip_rls_payment_session()
                AND num_nonnulls(booking_id, trip_id, transfer_id) = 0);

INSERT INTO public.schema_migrations (version, name)
VALUES ('20261210_mypay_payments', 'mypay_payments')
ON CONFLICT (version) DO NOTHING;

COMMIT;
