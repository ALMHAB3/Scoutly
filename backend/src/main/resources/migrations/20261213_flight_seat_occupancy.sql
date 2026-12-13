-- Seat occupancy that every customer can see.
--
-- flight_seat_holds is protected by row-level security: a customer reads and
-- deletes only their own holds. The seat map, the "seat already taken" check,
-- the free-seat count and the cleanup of expired holds were plain queries on
-- that table, so each customer saw only their own seats. Other customers'
-- seats looked free (the insert then failed on the primary key), and expired
-- holds of other customers were never cleaned up, which kept seats blocked.
--
-- These functions answer the flight-wide questions without exposing who holds
-- a seat: they return seat numbers and states only.
BEGIN;

DO $$
BEGIN
    IF to_regprocedure('public.zentrip_rls_role()') IS NULL
       OR to_regclass('public.flight_seat_holds') IS NULL THEN
        RAISE EXCEPTION 'Migration 20261213_flight_seat_occupancy requires 20261101_role_access_rls';
    END IF;
END
$$;

-- Confirmed seats and live (unexpired) reservations of one flight.
CREATE OR REPLACE FUNCTION public.zentrip_flight_seat_occupancy(p_listing_id BIGINT)
RETURNS TABLE (seat_number TEXT, status TEXT)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
    IF public.zentrip_rls_role() NOT IN ('customer', 'partner', 'admin') THEN
        RETURN;
    END IF;
    -- A partner may only look at its own flights.
    IF public.zentrip_rls_role() = 'partner' AND NOT EXISTS (
        SELECT 1 FROM public.partner_listings l
        WHERE l.id = p_listing_id
          AND l.partner_id = public.zentrip_rls_partner_id()) THEN
        RETURN;
    END IF;

    RETURN QUERY
    SELECT h.seat_number::TEXT, h.status::TEXT
    FROM public.flight_seat_holds h
    WHERE h.flight_listing_id = p_listing_id
      AND (h.status = 'confirmed'
           OR (h.status = 'reserved' AND h.expires_at > NOW()))
    ORDER BY h.seat_number;
END
$$;

REVOKE ALL ON FUNCTION public.zentrip_flight_seat_occupancy(BIGINT)
    FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.zentrip_flight_seat_occupancy(BIGINT)
    TO zentrip_api_runtime;

-- Removes expired reservations of one flight, whoever made them, so that
-- abandoned seats become free again. Returns how many were removed.
CREATE OR REPLACE FUNCTION public.zentrip_release_expired_seat_holds(p_listing_id BIGINT)
RETURNS INTEGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    removed INTEGER;
BEGIN
    IF public.zentrip_rls_role() NOT IN ('customer', 'admin')
       OR (public.zentrip_rls_role() = 'customer'
           AND public.zentrip_rls_user_id() IS NULL) THEN
        RETURN 0;
    END IF;

    DELETE FROM public.flight_seat_holds h
    WHERE h.flight_listing_id = p_listing_id
      AND h.status = 'reserved'
      AND h.expires_at <= NOW();
    GET DIAGNOSTICS removed = ROW_COUNT;
    RETURN removed;
END
$$;

REVOKE ALL ON FUNCTION public.zentrip_release_expired_seat_holds(BIGINT)
    FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.zentrip_release_expired_seat_holds(BIGINT)
    TO zentrip_api_runtime;

INSERT INTO public.schema_migrations (version, name)
VALUES ('20261213_flight_seat_occupancy', 'flight_seat_occupancy')
ON CONFLICT (version) DO NOTHING;

COMMIT;
