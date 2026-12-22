-- Driver and route details for taxi rides.
--
-- A booked taxi ride only held its pickup and drop-off text, time, price and
-- vehicle type. The ride screen now shows the assigned driver (name, phone,
-- photo), the car (plate, colour) and a map of the route, so the table gains
-- those columns. All are optional: the app hides whatever is missing.
--
-- Partners can read their rides but not update them (row security). They set
-- the driver through zentrip_assign_transfer_driver, which changes only the
-- driver columns of a ride on one of their own listings.
BEGIN;

DO $$
BEGIN
    IF to_regprocedure('public.zentrip_rls_role()') IS NULL
       OR to_regprocedure('public.zentrip_rls_partner_id()') IS NULL
       OR to_regclass('public.transfers') IS NULL THEN
        RAISE EXCEPTION 'Migration 20261222_transfer_driver_details requires 20261101_role_access_rls';
    END IF;
END
$$;

ALTER TABLE public.transfers
    ADD COLUMN IF NOT EXISTS driver_name VARCHAR(120) NULL,
    ADD COLUMN IF NOT EXISTS driver_phone VARCHAR(32) NULL,
    ADD COLUMN IF NOT EXISTS driver_photo_url VARCHAR(2048) NULL,
    ADD COLUMN IF NOT EXISTS vehicle_plate VARCHAR(20) NULL,
    ADD COLUMN IF NOT EXISTS vehicle_color VARCHAR(40) NULL,
    ADD COLUMN IF NOT EXISTS driver_assigned_at TIMESTAMPTZ NULL,
    ADD COLUMN IF NOT EXISTS pickup_lat DOUBLE PRECISION NULL,
    ADD COLUMN IF NOT EXISTS pickup_lng DOUBLE PRECISION NULL,
    ADD COLUMN IF NOT EXISTS dropoff_lat DOUBLE PRECISION NULL,
    ADD COLUMN IF NOT EXISTS dropoff_lng DOUBLE PRECISION NULL;

DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_constraint
                   WHERE conname = 'transfers_route_points_valid') THEN
        ALTER TABLE public.transfers ADD CONSTRAINT transfers_route_points_valid CHECK (
            (pickup_lat IS NULL OR pickup_lat BETWEEN -90 AND 90)
            AND (dropoff_lat IS NULL OR dropoff_lat BETWEEN -90 AND 90)
            AND (pickup_lng IS NULL OR pickup_lng BETWEEN -180 AND 180)
            AND (dropoff_lng IS NULL OR dropoff_lng BETWEEN -180 AND 180));
    END IF;
END
$$;

-- Sets or clears the driver of a ride on one of the calling partner's
-- listings. Returns FALSE when the ride is not theirs or is already over.
CREATE OR REPLACE FUNCTION public.zentrip_assign_transfer_driver(
    p_transfer_id BIGINT,
    p_driver_name TEXT,
    p_driver_phone TEXT,
    p_driver_photo_url TEXT,
    p_vehicle_plate TEXT,
    p_vehicle_color TEXT)
RETURNS BOOLEAN
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    changed INTEGER;
BEGIN
    IF public.zentrip_rls_role() <> 'partner'
       OR public.zentrip_rls_partner_id() IS NULL THEN
        RETURN FALSE;
    END IF;
    IF length(coalesce(p_driver_name, '')) > 120
       OR length(coalesce(p_driver_phone, '')) > 32
       OR length(coalesce(p_driver_photo_url, '')) > 2048
       OR length(coalesce(p_vehicle_plate, '')) > 20
       OR length(coalesce(p_vehicle_color, '')) > 40 THEN
        RAISE EXCEPTION 'driver details are too long';
    END IF;

    UPDATE public.transfers x
    SET driver_name = NULLIF(btrim(p_driver_name), ''),
        driver_phone = NULLIF(btrim(p_driver_phone), ''),
        driver_photo_url = NULLIF(btrim(p_driver_photo_url), ''),
        vehicle_plate = NULLIF(btrim(p_vehicle_plate), ''),
        vehicle_color = NULLIF(btrim(p_vehicle_color), ''),
        driver_assigned_at = CASE
            WHEN NULLIF(btrim(p_driver_name), '') IS NULL THEN NULL
            ELSE NOW() END,
        updated_at = NOW()
    WHERE x.id = p_transfer_id
      AND x.partner_id = public.zentrip_rls_partner_id()
      AND LOWER(x.status) NOT IN ('cancelled', 'canceled', 'completed')
      AND EXISTS (
          SELECT 1 FROM public.partner_listings l
          WHERE l.id = x.partner_listing_id
            AND l.partner_id = x.partner_id);
    GET DIAGNOSTICS changed = ROW_COUNT;
    RETURN changed > 0;
END
$$;

REVOKE ALL ON FUNCTION public.zentrip_assign_transfer_driver(
    BIGINT, TEXT, TEXT, TEXT, TEXT, TEXT) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.zentrip_assign_transfer_driver(
    BIGINT, TEXT, TEXT, TEXT, TEXT, TEXT) TO zentrip_api_runtime;

INSERT INTO public.schema_migrations (version, name)
VALUES ('20261222_transfer_driver_details', 'transfer_driver_details')
ON CONFLICT (version) DO NOTHING;

COMMIT;
