-- The customer pays for a trip request once an administrator approved it.
BEGIN;

DO $$
BEGIN
    IF to_regclass('public.schema_migrations') IS NULL
       OR to_regclass('public.trip_requests') IS NULL
       OR NOT EXISTS (SELECT 1 FROM public.schema_migrations
                      WHERE version = '20261210_mypay_payments') THEN
        RAISE EXCEPTION 'Migration 20261231_trip_request_payments requires 20261210_mypay_payments and 20261228_admin_requests';
    END IF;
END
$$;

-- The request a payment is for: known from the start of the checkout, so that
-- a payment is found again when the app was closed before it could say so.
ALTER TABLE public.payment_attempts
    ADD COLUMN IF NOT EXISTS trip_request_id BIGINT NULL
        REFERENCES public.trip_requests(id) ON DELETE SET NULL;
CREATE INDEX IF NOT EXISTS payment_attempts_trip_request_index
    ON public.payment_attempts (trip_request_id) WHERE trip_request_id IS NOT NULL;
-- One payment pays for one thing.
ALTER TABLE public.payment_attempts
    DROP CONSTRAINT IF EXISTS payment_attempts_single_booking_link;
ALTER TABLE public.payment_attempts
    ADD CONSTRAINT payment_attempts_single_booking_link
        CHECK (num_nonnulls(booking_id, trip_id, transfer_id, trip_request_id) <= 1);

-- The payment that settled the request, and what the customer was charged.
ALTER TABLE public.trip_requests
    ADD COLUMN IF NOT EXISTS payment_attempt_id BIGINT NULL UNIQUE
        REFERENCES public.payment_attempts(id) ON DELETE SET NULL,
    ADD COLUMN IF NOT EXISTS paid_at TIMESTAMPTZ NULL,
    ADD COLUMN IF NOT EXISTS paid_amount NUMERIC(12, 2) NULL,
    ADD COLUMN IF NOT EXISTS paid_currency VARCHAR(3) NULL;
ALTER TABLE public.trip_requests
    DROP CONSTRAINT IF EXISTS trip_requests_paid_when_approved;
ALTER TABLE public.trip_requests
    ADD CONSTRAINT trip_requests_paid_when_approved
        CHECK (paid_at IS NULL OR (status = 'approved'
            AND paid_amount IS NOT NULL AND paid_currency IS NOT NULL));

-- The only change customers can make: an approved request becomes paid, with
-- their own successful payment for it.
DROP POLICY IF EXISTS trip_requests_owner_pay ON public.trip_requests;
CREATE POLICY trip_requests_owner_pay
    ON public.trip_requests FOR UPDATE TO zentrip_api_runtime
    USING (user_id = public.zentrip_rls_user_id()
           AND status = 'approved' AND paid_at IS NULL)
    WITH CHECK (user_id = public.zentrip_rls_user_id()
                AND status = 'approved' AND paid_at IS NOT NULL
                AND EXISTS (SELECT 1 FROM public.payment_attempts p
                            WHERE p.id = payment_attempt_id
                              AND p.trip_request_id = trip_requests.id
                              AND p.user_id = public.zentrip_rls_user_id()
                              AND p.status = 'success'));

INSERT INTO public.schema_migrations (version, name)
VALUES ('20261231_trip_request_payments', 'trip_request_payments')
ON CONFLICT (version) DO NOTHING;

COMMIT;
