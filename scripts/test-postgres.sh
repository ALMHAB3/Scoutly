#!/usr/bin/env bash
# Full suite against a new disposable local database, never the configured Supabase database.
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ -x "$PWD/.local/toolchains/jdk/bin/java" ]]; then
  export JAVA_HOME="$PWD/.local/toolchains/jdk"
  export PATH="$JAVA_HOME/bin:$PATH"
elif [[ -n "${JAVA_HOME:-}" ]]; then
  export PATH="$JAVA_HOME/bin:$PATH"
fi
unset DATABASE_URL SUPABASE_DB_URL SUPABASE_DB_USER SUPABASE_DB_PASSWORD \
  DB_URL DB_USERNAME DB_PASSWORD \
  MYPAY_CLIENT_ID MYPAY_SECRET_ID MYPAY_BASE_URL PUBLIC_API_URL \
  PGHOST PGHOSTADDR PGPORT PGUSER PGPASSWORD PGDATABASE PGSERVICE PGSERVICEFILE PGSSLMODE
cluster="$(mktemp -d /tmp/scoutly-postgres-tests.XXXXXX)"
port="$(python3 -c 'import socket; s=socket.socket(); s.bind(("127.0.0.1",0)); print(s.getsockname()[1]); s.close()')"
cleanup() {
  pg_ctl -D "$cluster/data" -m fast stop > /dev/null 2>&1 || true
  rm -rf "$cluster"
}
trap cleanup EXIT
initdb -D "$cluster/data" -U scoutly_test -A trust --no-locale -E UTF8 > "$cluster/init.log"
pg_ctl -D "$cluster/data" -o "-p $port -h 127.0.0.1 -k $cluster" -l "$cluster/server.log" start
createdb -h 127.0.0.1 -p "$port" -U scoutly_test scoutly_test
psql -X -v ON_ERROR_STOP=1 -h 127.0.0.1 -p "$port" -U scoutly_test -d scoutly_test \
  -f backend/src/main/resources/schema.sql > "$cluster/schema.log"
psql -X -v ON_ERROR_STOP=1 -h 127.0.0.1 -p "$port" -U scoutly_test -d scoutly_test <<'SQL'
DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'anon') THEN
        CREATE ROLE anon NOLOGIN;
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'authenticated') THEN
        CREATE ROLE authenticated NOLOGIN;
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'postgres') THEN
        CREATE ROLE postgres NOLOGIN;
    END IF;
END
$$;
CREATE SCHEMA IF NOT EXISTS auth;
CREATE OR REPLACE FUNCTION auth.uid()
RETURNS UUID
LANGUAGE sql
STABLE
AS $$ SELECT NULL::UUID $$;
CREATE OR REPLACE FUNCTION public.current_app_user_id()
RETURNS BIGINT
LANGUAGE sql
STABLE
AS $$ SELECT NULL::BIGINT $$;
GRANT USAGE ON SCHEMA auth TO anon, authenticated;
SQL
psql -X -v ON_ERROR_STOP=1 -h 127.0.0.1 -p "$port" -U scoutly_test -d scoutly_test <<'SQL'
DROP TABLE IF EXISTS public.user_push_tokens;
DROP TABLE IF EXISTS public.user_notifications;
DROP TABLE IF EXISTS public.landmark_merge_candidates;
DROP TABLE IF EXISTS public.landmark_place_aliases;
DROP TABLE IF EXISTS public.landmark_search_areas;
DROP TABLE IF EXISTS public.landmark_places;
DROP TABLE IF EXISTS public.hotel_destinations;
DROP TABLE IF EXISTS public.legacy_attraction_partner_reviews;
SQL
psql -X -v ON_ERROR_STOP=1 -h 127.0.0.1 -p "$port" -U scoutly_test -d scoutly_test \
  -f backend/src/main/resources/migrations/20261101_schema_migrations.sql \
  > "$cluster/schema-migrations.log"
psql -X -v ON_ERROR_STOP=1 -h 127.0.0.1 -p "$port" -U scoutly_test -d scoutly_test \
  -f backend/src/main/resources/migrations/20261101_global_airport_directory.sql \
  > "$cluster/airport-migration.log"
if psql -X -v ON_ERROR_STOP=1 -h 127.0.0.1 -p "$port" -U scoutly_test -d scoutly_test \
  -f backend/src/main/resources/migrations/20261102_landmark_catalog.sql \
  > "$cluster/missing-dependency.log" 2>&1; then
  echo "Landmark migration unexpectedly succeeded without the runtime role." >&2
  exit 1
fi
grep -Fq "requires 20261101_role_access_rls" "$cluster/missing-dependency.log"
psql -X -v ON_ERROR_STOP=1 -h 127.0.0.1 -p "$port" -U scoutly_test -d scoutly_test \
  -f backend/src/main/resources/migrations/20261101_role_access_rls.sql \
  > "$cluster/role-migration.log"
psql -X -v ON_ERROR_STOP=1 -h 127.0.0.1 -p "$port" -U scoutly_test -d scoutly_test <<'SQL'
GRANT zentrip_api_runtime TO scoutly_test;
SQL
psql -X -v ON_ERROR_STOP=1 -h 127.0.0.1 -p "$port" -U scoutly_test -d scoutly_test \
  -f backend/src/main/resources/migrations/20261102_landmark_catalog.sql \
  > "$cluster/landmark-migration.log"
psql -X -v ON_ERROR_STOP=1 -h 127.0.0.1 -p "$port" -U scoutly_test -d scoutly_test \
  -f backend/src/main/resources/migrations/20261102_landmark_catalog.sql \
  > "$cluster/landmark-idempotency.log"
psql -X -v ON_ERROR_STOP=1 -h 127.0.0.1 -p "$port" -U scoutly_test -d scoutly_test \
  -f backend/src/main/resources/migrations/20261103_hotel_destination_catalog.sql \
  > "$cluster/hotel-destination-migration.log"
psql -X -v ON_ERROR_STOP=1 -h 127.0.0.1 -p "$port" -U scoutly_test -d scoutly_test \
  -f backend/src/main/resources/migrations/20261103_hotel_destination_catalog.sql \
  > "$cluster/hotel-destination-idempotency.log"
psql -X -v ON_ERROR_STOP=1 -h 127.0.0.1 -p "$port" -U scoutly_test -d scoutly_test \
  -f backend/src/main/resources/migrations/20261104_core_data_rls.sql \
  > "$cluster/core-rls-migration.log"
psql -X -v ON_ERROR_STOP=1 -h 127.0.0.1 -p "$port" -U scoutly_test -d scoutly_test \
  -f backend/src/main/resources/migrations/20261104_core_data_rls.sql \
  > "$cluster/core-rls-idempotency.log"
psql -X -v ON_ERROR_STOP=1 -h 127.0.0.1 -p "$port" -U scoutly_test -d scoutly_test \
  -f backend/src/main/resources/migrations/20261104_payment_attempts.sql \
  > "$cluster/payment-attempts-migration.log"
psql -X -v ON_ERROR_STOP=1 -h 127.0.0.1 -p "$port" -U scoutly_test -d scoutly_test \
  -f backend/src/main/resources/migrations/20261104_payment_attempts.sql \
  > "$cluster/payment-attempts-idempotency.log"
psql -X -v ON_ERROR_STOP=1 -h 127.0.0.1 -p "$port" -U scoutly_test -d scoutly_test \
  -f backend/src/main/resources/migrations/20261105_user_push_tokens.sql \
  > "$cluster/user-push-tokens-migration.log"
psql -X -v ON_ERROR_STOP=1 -h 127.0.0.1 -p "$port" -U scoutly_test -d scoutly_test \
  -f backend/src/main/resources/migrations/20261105_user_push_tokens.sql \
  > "$cluster/user-push-tokens-idempotency.log"
psql -X -v ON_ERROR_STOP=1 -h 127.0.0.1 -p "$port" -U scoutly_test -d scoutly_test \
  -f backend/src/main/resources/migrations/20261107_user_notifications.sql \
  > "$cluster/user-notifications-migration.log"
psql -X -v ON_ERROR_STOP=1 -h 127.0.0.1 -p "$port" -U scoutly_test -d scoutly_test \
  -f backend/src/main/resources/migrations/20261107_user_notifications.sql \
  > "$cluster/user-notifications-idempotency.log"
psql -X -v ON_ERROR_STOP=1 -h 127.0.0.1 -p "$port" -U scoutly_test -d scoutly_test \
  -f backend/src/main/resources/migrations/20261107_offer_flight_link.sql \
  > "$cluster/offer-flight-link-migration.log"
psql -X -v ON_ERROR_STOP=1 -h 127.0.0.1 -p "$port" -U scoutly_test -d scoutly_test \
  -f backend/src/main/resources/migrations/20261107_offer_flight_link.sql \
  > "$cluster/offer-flight-link-idempotency.log"
psql -X -v ON_ERROR_STOP=1 -h 127.0.0.1 -p "$port" -U scoutly_test -d scoutly_test \
  -f backend/src/main/resources/migrations/20261115_user_saved_data.sql \
  > "$cluster/user-saved-data-migration.log"
psql -X -v ON_ERROR_STOP=1 -h 127.0.0.1 -p "$port" -U scoutly_test -d scoutly_test \
  -f backend/src/main/resources/migrations/20261115_user_saved_data.sql \
  > "$cluster/user-saved-data-idempotency.log"
psql -X -v ON_ERROR_STOP=1 -h 127.0.0.1 -p "$port" -U scoutly_test -d scoutly_test \
  -f backend/src/main/resources/migrations/20261122_app_settings.sql \
  > "$cluster/app-settings-migration.log"
psql -X -v ON_ERROR_STOP=1 -h 127.0.0.1 -p "$port" -U scoutly_test -d scoutly_test \
  -f backend/src/main/resources/migrations/20261122_app_settings.sql \
  > "$cluster/app-settings-idempotency.log"
psql -X -v ON_ERROR_STOP=1 -h 127.0.0.1 -p "$port" -U scoutly_test -d scoutly_test \
  -f backend/src/main/resources/migrations/20261124_offer_itinerary.sql \
  > "$cluster/offer-itinerary-migration.log"
psql -X -v ON_ERROR_STOP=1 -h 127.0.0.1 -p "$port" -U scoutly_test -d scoutly_test \
  -f backend/src/main/resources/migrations/20261124_offer_itinerary.sql \
  > "$cluster/offer-itinerary-idempotency.log"
psql -X -v ON_ERROR_STOP=1 -h 127.0.0.1 -p "$port" -U scoutly_test -d scoutly_test \
  -f backend/src/main/resources/migrations/20261130_visa_applications.sql \
  > "$cluster/visa-applications-migration.log"
psql -X -v ON_ERROR_STOP=1 -h 127.0.0.1 -p "$port" -U scoutly_test -d scoutly_test \
  -f backend/src/main/resources/migrations/20261130_visa_applications.sql \
  > "$cluster/visa-applications-idempotency.log"
psql -X -v ON_ERROR_STOP=1 -h 127.0.0.1 -p "$port" -U scoutly_test -d scoutly_test \
  -f backend/src/main/resources/migrations/20261201_ai_chat_message_payload.sql \
  > "$cluster/ai-chat-payload-migration.log"
psql -X -v ON_ERROR_STOP=1 -h 127.0.0.1 -p "$port" -U scoutly_test -d scoutly_test \
  -f backend/src/main/resources/migrations/20261201_ai_chat_message_payload.sql \
  > "$cluster/ai-chat-payload-idempotency.log"
psql -X -v ON_ERROR_STOP=1 -h 127.0.0.1 -p "$port" -U scoutly_test -d scoutly_test \
  -f backend/src/main/resources/migrations/20261208_plutu_payments.sql \
  > "$cluster/plutu-payments-migration.log"
psql -X -v ON_ERROR_STOP=1 -h 127.0.0.1 -p "$port" -U scoutly_test -d scoutly_test \
  -f backend/src/main/resources/migrations/20261208_plutu_payments.sql \
  > "$cluster/plutu-payments-idempotency.log"
psql -X -v ON_ERROR_STOP=1 -h 127.0.0.1 -p "$port" -U scoutly_test -d scoutly_test \
  -f backend/src/main/resources/migrations/20261210_mypay_payments.sql \
  > "$cluster/mypay-payments-migration.log"
psql -X -v ON_ERROR_STOP=1 -h 127.0.0.1 -p "$port" -U scoutly_test -d scoutly_test \
  -f backend/src/main/resources/migrations/20261210_mypay_payments.sql \
  > "$cluster/mypay-payments-idempotency.log"
psql -X -v ON_ERROR_STOP=1 -h 127.0.0.1 -p "$port" -U scoutly_test -d scoutly_test \
  -f backend/src/main/resources/migrations/20261212_visa_ministry_workflow.sql \
  > "$cluster/visa-ministry-workflow-migration.log"
psql -X -v ON_ERROR_STOP=1 -h 127.0.0.1 -p "$port" -U scoutly_test -d scoutly_test \
  -f backend/src/main/resources/migrations/20261212_visa_ministry_workflow.sql \
  > "$cluster/visa-ministry-workflow-idempotency.log"
psql -X -v ON_ERROR_STOP=1 -h 127.0.0.1 -p "$port" -U scoutly_test -d scoutly_test \
  -f backend/src/main/resources/migrations/20261215_visa_types.sql \
  > "$cluster/visa-types-migration.log"
psql -X -v ON_ERROR_STOP=1 -h 127.0.0.1 -p "$port" -U scoutly_test -d scoutly_test \
  -f backend/src/main/resources/migrations/20261215_visa_residence.sql \
  > "$cluster/visa-residence-migration.log"
psql -X -v ON_ERROR_STOP=1 -h 127.0.0.1 -p "$port" -U scoutly_test -d scoutly_test \
  -f backend/src/main/resources/migrations/20261213_flight_seat_occupancy.sql \
  > "$cluster/flight-seat-occupancy-migration.log"
psql -X -v ON_ERROR_STOP=1 -h 127.0.0.1 -p "$port" -U scoutly_test -d scoutly_test \
  -f backend/src/main/resources/migrations/20261213_flight_seat_occupancy.sql \
  > "$cluster/flight-seat-occupancy-idempotency.log"
psql -X -v ON_ERROR_STOP=1 -h 127.0.0.1 -p "$port" -U scoutly_test -d scoutly_test \
  -f backend/src/main/resources/migrations/20261218_landmark_search_area_purge.sql \
  > "$cluster/landmark-search-area-purge-migration.log"
psql -X -v ON_ERROR_STOP=1 -h 127.0.0.1 -p "$port" -U scoutly_test -d scoutly_test \
  -f backend/src/main/resources/migrations/20261218_landmark_search_area_purge.sql \
  > "$cluster/landmark-search-area-purge-idempotency.log"
psql -X -v ON_ERROR_STOP=1 -h 127.0.0.1 -p "$port" -U scoutly_test -d scoutly_test \
  -f backend/src/main/resources/migrations/20261218_shared_rate_limits.sql \
  > "$cluster/shared-rate-limits-migration.log"
psql -X -v ON_ERROR_STOP=1 -h 127.0.0.1 -p "$port" -U scoutly_test -d scoutly_test \
  -f backend/src/main/resources/migrations/20261218_shared_rate_limits.sql \
  > "$cluster/shared-rate-limits-idempotency.log"
psql -X -v ON_ERROR_STOP=1 -h 127.0.0.1 -p "$port" -U scoutly_test -d scoutly_test \
  -f backend/src/main/resources/migrations/20261222_transfer_driver_details.sql \
  > "$cluster/transfer-driver-details-migration.log"
psql -X -v ON_ERROR_STOP=1 -h 127.0.0.1 -p "$port" -U scoutly_test -d scoutly_test \
  -f backend/src/main/resources/migrations/20261222_transfer_driver_details.sql \
  > "$cluster/transfer-driver-details-idempotency.log"
psql -X -v ON_ERROR_STOP=1 -h 127.0.0.1 -p "$port" -U scoutly_test -d scoutly_test \
  -f backend/src/main/resources/migrations/20261223_refresh_tokens.sql \
  > "$cluster/refresh-tokens-migration.log"
psql -X -v ON_ERROR_STOP=1 -h 127.0.0.1 -p "$port" -U scoutly_test -d scoutly_test \
  -f backend/src/main/resources/migrations/20261223_refresh_tokens.sql \
  > "$cluster/refresh-tokens-idempotency.log"
# Exercise the username migration from the schema.sql baseline, where the
# column already exists, and verify applying it repeatedly is safe.
psql -X -v ON_ERROR_STOP=1 -h 127.0.0.1 -p "$port" -U scoutly_test -d scoutly_test \
  -c 'ALTER TABLE public.users DROP COLUMN username' > "$cluster/usernames-before.log"
# A database that stopped before step 23, for the Supabase file further down.
createdb -h 127.0.0.1 -p "$port" -U scoutly_test -T scoutly_test scoutly_steps
for run in 1 2; do
  psql -X -v ON_ERROR_STOP=1 -h 127.0.0.1 -p "$port" -U scoutly_test -d scoutly_test \
    -f backend/src/main/resources/migrations/20261224_usernames.sql \
    > "$cluster/usernames-migration-$run.log"
  psql -X -v ON_ERROR_STOP=1 -h 127.0.0.1 -p "$port" -U scoutly_test -d scoutly_test \
    -f backend/src/main/resources/migrations/20261226_announcements.sql \
    > "$cluster/announcements-migration-$run.log"
  psql -X -v ON_ERROR_STOP=1 -h 127.0.0.1 -p "$port" -U scoutly_test -d scoutly_test \
    -f backend/src/main/resources/migrations/20261227_uploaded_images.sql \
    > "$cluster/uploaded-images-migration-$run.log"
  psql -X -v ON_ERROR_STOP=1 -h 127.0.0.1 -p "$port" -U scoutly_test -d scoutly_test \
    -f backend/src/main/resources/migrations/20261227_offer_booking_requests.sql \
    > "$cluster/offer-booking-requests-migration-$run.log"
  psql -X -v ON_ERROR_STOP=1 -h 127.0.0.1 -p "$port" -U scoutly_test -d scoutly_test \
    -f backend/src/main/resources/migrations/20261228_user_passport_profiles.sql \
    > "$cluster/user-passport-profiles-migration-$run.log"
  psql -X -v ON_ERROR_STOP=1 -h 127.0.0.1 -p "$port" -U scoutly_test -d scoutly_test \
    -f backend/src/main/resources/migrations/20261228_admin_requests.sql \
    > "$cluster/admin-requests-migration-$run.log"
  psql -X -v ON_ERROR_STOP=1 -h 127.0.0.1 -p "$port" -U scoutly_test -d scoutly_test \
    -f backend/src/main/resources/migrations/20261229_passport_encryption.sql \
    > "$cluster/passport-encryption-migration-$run.log"
  psql -X -v ON_ERROR_STOP=1 -h 127.0.0.1 -p "$port" -U scoutly_test -d scoutly_test \
    -f backend/src/main/resources/migrations/20261229_visa_passport_encryption.sql \
    > "$cluster/visa-passport-encryption-migration-$run.log"
  psql -X -v ON_ERROR_STOP=1 -h 127.0.0.1 -p "$port" -U scoutly_test -d scoutly_test \
    -f backend/src/main/resources/migrations/20261229_passport_profile_keys.sql \
    > "$cluster/passport-profile-keys-migration-$run.log"
  psql -X -v ON_ERROR_STOP=1 -h 127.0.0.1 -p "$port" -U scoutly_test -d scoutly_test \
    -f backend/src/main/resources/migrations/20261229_visa_document_encryption.sql \
    > "$cluster/visa-document-encryption-migration-$run.log"
  psql -X -v ON_ERROR_STOP=1 -h 127.0.0.1 -p "$port" -U scoutly_test -d scoutly_test \
    -f backend/src/main/resources/migrations/20261230_offer_requests_to_admin.sql \
    > "$cluster/offer-requests-to-admin-migration-$run.log"
  psql -X -v ON_ERROR_STOP=1 -h 127.0.0.1 -p "$port" -U scoutly_test -d scoutly_test \
    -f backend/src/main/resources/migrations/20261231_trip_request_payments.sql \
    > "$cluster/trip-request-payments-migration-$run.log"
done
# The file for Supabase SQL Editor holds the same migrations, unchanged and in
# order, and is sent the way the editor sends it: as one request.
python3 - <<'PY'
import re
bundle = open("backend/scripts/supabase_steps_23_to_34.sql").read()
sections = re.split(r"-- -+\n-- Step \d+: (\S+)\n-- -+\n", bundle.split("\nCOMMIT;\n")[0])
assert len(sections) == 25, "Expected 12 migrations in supabase_steps_23_to_34.sql"
for name, copied in zip(sections[1::2], sections[2::2]):
    original = open("backend/src/main/resources/migrations/" + name).read()
    original = re.sub(r"^(BEGIN|COMMIT);\n", "", original, flags=re.M)
    assert copied.strip() == original.strip(), name + " differs in supabase_steps_23_to_34.sql"
PY
for run in 1 2; do
  psql -X -At -v ON_ERROR_STOP=1 -h 127.0.0.1 -p "$port" -U scoutly_test -d scoutly_test \
    -c "$(cat backend/scripts/supabase_steps_23_to_34.sql)" > "$cluster/steps-23-to-34-$run.log"
  if [[ "$(grep -c '|OK|' "$cluster/steps-23-to-34-$run.log")" -ne 20 ]]; then
    cat "$cluster/steps-23-to-34-$run.log" >&2
    exit 1
  fi
done
# The read-only check for Supabase SQL Editor knows every migration, finds all of
# them here, and still answers on a database that stopped before step 23.
for file in backend/src/main/resources/migrations/2*.sql; do
  grep -Fq "$(basename "$file")" backend/scripts/production_preflight.sql \
    || { echo "production_preflight.sql does not check $(basename "$file")" >&2; exit 1; }
done
for database in scoutly_test scoutly_steps; do
  psql -X -At -v ON_ERROR_STOP=1 -h 127.0.0.1 -p "$port" -U scoutly_test -d "$database" \
    -c "$(cat backend/scripts/production_preflight.sql)" > "$cluster/preflight-$database.log"
done
if grep '|MISSING|' "$cluster/preflight-scoutly_test.log" >&2 \
    || ! grep -Fq '|OK|20261231_trip_request_payments.sql' "$cluster/preflight-scoutly_test.log" \
    || ! grep -Fq '|MISSING|20261228_admin_requests.sql' "$cluster/preflight-scoutly_steps.log"; then
  echo "production_preflight.sql gave a wrong answer" >&2
  exit 1
fi
# The same file on the database that stopped before step 23, where a customer
# sent a request with the former form: it is copied to the administrator once.
steps=(psql -X -At -v ON_ERROR_STOP=1 -h 127.0.0.1 -p "$port" -U scoutly_test -d scoutly_steps)
for name in 20261224_usernames 20261226_announcements 20261227_uploaded_images \
    20261227_offer_booking_requests; do
  "${steps[@]}" -f "backend/src/main/resources/migrations/$name.sql" > "$cluster/steps-$name.log"
done
"${steps[@]}" > "$cluster/steps-old-request.log" <<'SQL'
WITH customer AS (
    INSERT INTO users (name, email, password)
    VALUES ('Old request', 'old-request@scoutly.test', 'unused') RETURNING id
), offer AS (
    INSERT INTO offers (id, title, location, country, destination_code, description, image_url,
        price_per_person, flight_price_per_person, hotel_price_per_night, duration_nights, highlights)
    VALUES ('old-offer', 'Old offer', 'Tunis', 'Tunisia', 'TUN', '', '', 900, 300, 200, 3, '[]')
    RETURNING id
)
INSERT INTO offer_booking_requests (reference, user_id, offer_id, offer_title,
    estimated_price_usd, preferred_travel_date, travelers)
SELECT 'OR-0000ABCD', customer.id, offer.id, 'Old offer', 900, CURRENT_DATE + 30, 2
FROM customer, offer;
SQL
for run in 1 2; do
  "${steps[@]}" -c "$(cat backend/scripts/supabase_steps_23_to_34.sql)" > "$cluster/steps-new-$run.log"
  if [[ "$(grep -c '|OK|' "$cluster/steps-new-$run.log")" -ne 20 \
      || "$("${steps[@]}" -c "SELECT count(*) FROM trip_requests WHERE status = 'pending' AND paid_at IS NULL")" != 1 ]]; then
    cat "$cluster/steps-new-$run.log" >&2
    exit 1
  fi
done
psql -X -v ON_ERROR_STOP=1 -h 127.0.0.1 -p "$port" -U scoutly_test -d scoutly_test <<'SQL'
DO $$
DECLARE
    table_name TEXT;
    role_name TEXT;
BEGIN
    IF (SELECT COUNT(*) FROM public.schema_migrations) <> 35 THEN
        RAISE EXCEPTION 'Expected all 35 SQL migrations to be tracked';
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_attribute
                   WHERE attrelid = to_regclass('public.announcements')
                     AND attname = 'offer_id' AND NOT attisdropped) THEN
        RAISE EXCEPTION 'announcements.offer_id is missing';
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_attribute
                   WHERE attrelid = to_regclass('public.ai_chat_messages')
                     AND attname = 'payload' AND NOT attisdropped) THEN
        RAISE EXCEPTION 'ai_chat_messages.payload is missing';
    END IF;
    IF NOT (SELECT relrowsecurity FROM pg_class
            WHERE oid = to_regclass('public.visa_applications')) THEN
        RAISE EXCEPTION 'RLS is not enabled on visa_applications';
    END IF;
    IF NOT (SELECT relrowsecurity FROM pg_class
            WHERE oid = to_regclass('public.announcements'))
       OR has_table_privilege('anon', 'public.announcements', 'SELECT')
       OR has_table_privilege('authenticated', 'public.announcements', 'SELECT')
       OR has_table_privilege('anon', 'public.announcement_images', 'SELECT') THEN
        RAISE EXCEPTION 'announcements must only be reachable through the API role';
    END IF;
    IF NOT (SELECT relrowsecurity FROM pg_class
            WHERE oid = to_regclass('public.uploaded_images'))
       OR has_table_privilege('anon', 'public.uploaded_images', 'SELECT')
       OR has_table_privilege('authenticated', 'public.uploaded_images', 'SELECT') THEN
        RAISE EXCEPTION 'uploaded_images must only be reachable through the API role';
    END IF;
    FOREACH table_name IN ARRAY ARRAY['passport_requests', 'trip_requests'] LOOP
        IF NOT (SELECT relrowsecurity FROM pg_class
                WHERE oid = to_regclass('public.' || table_name))
           OR has_table_privilege('anon', 'public.' || table_name, 'SELECT')
           OR has_table_privilege('authenticated', 'public.' || table_name, 'SELECT') THEN
            RAISE EXCEPTION '% must only be reachable through the API role', table_name;
        END IF;
    END LOOP;
    IF NOT (SELECT relrowsecurity FROM pg_class
            WHERE oid = to_regclass('public.offer_booking_requests'))
       OR has_table_privilege('anon', 'public.offer_booking_requests', 'SELECT')
       OR has_table_privilege('authenticated', 'public.offer_booking_requests', 'SELECT') THEN
        RAISE EXCEPTION 'offer_booking_requests must only be reachable through the API role';
    END IF;
    IF NOT (SELECT relrowsecurity FROM pg_class
            WHERE oid = to_regclass('public.user_passport_profiles'))
       OR has_table_privilege('anon', 'public.user_passport_profiles', 'SELECT')
       OR has_table_privilege('anon', 'public.user_passport_profiles', 'INSERT')
       OR has_table_privilege('authenticated', 'public.user_passport_profiles', 'SELECT')
       OR has_table_privilege('authenticated', 'public.user_passport_profiles', 'INSERT') THEN
        RAISE EXCEPTION 'user_passport_profiles must be owner-scoped and API-only';
    END IF;
    IF EXISTS (
        SELECT 1 FROM information_schema.columns AS columns
        WHERE columns.table_schema = 'public'
          AND columns.table_name = 'user_passport_profiles'
          AND columns.column_name IN (
              'full_name', 'date_of_birth', 'gender', 'nationality',
              'passport_number', 'passport_issuing_country', 'passport_expiry'
          )
    ) THEN
         RAISE EXCEPTION 'Passport identity fields must not be stored as plaintext columns';
    END IF;
    FOREACH role_name IN ARRAY ARRAY['anon', 'authenticated'] LOOP
        IF has_table_privilege(role_name, 'public.visa_applications', 'SELECT')
           OR has_table_privilege(role_name, 'public.visa_applications', 'INSERT') THEN
            RAISE EXCEPTION '% has direct access to visa_applications', role_name;
        END IF;
    END LOOP;
    IF NOT (SELECT relrowsecurity FROM pg_class
            WHERE oid = to_regclass('public.user_notifications')) THEN
        RAISE EXCEPTION 'RLS is not enabled on user_notifications';
    END IF;
    IF (SELECT COUNT(*) FROM pg_attribute
        WHERE attrelid = to_regclass('public.transfers')
          AND attname IN ('driver_name', 'driver_phone', 'driver_photo_url',
                          'vehicle_plate', 'vehicle_color', 'driver_assigned_at',
                          'pickup_lat', 'pickup_lng', 'dropoff_lat', 'dropoff_lng')
          AND NOT attisdropped) <> 10 THEN
        RAISE EXCEPTION 'Taxi driver and route columns are missing';
    END IF;
    IF NOT (SELECT relrowsecurity FROM pg_class
            WHERE oid = to_regclass('public.api_refresh_tokens')) THEN
        RAISE EXCEPTION 'RLS is not enabled on api_refresh_tokens';
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_attribute
                   WHERE attrelid = to_regclass('public.api_tokens')
                     AND attname = 'refresh_family_id' AND NOT attisdropped) THEN
        RAISE EXCEPTION 'api_tokens.refresh_family_id is missing';
    END IF;
    IF NOT has_function_privilege(
        'zentrip_api_runtime',
        'public.zentrip_assign_transfer_driver(bigint,text,text,text,text,text)',
        'EXECUTE')
       OR NOT has_function_privilege(
        'zentrip_api_runtime',
        'public.zentrip_rotate_refresh_token(text,text,text,timestamp with time zone,timestamp with time zone)',
        'EXECUTE') THEN
        RAISE EXCEPTION 'Runtime role cannot execute the new protected functions';
    END IF;
    FOREACH role_name IN ARRAY ARRAY['anon', 'authenticated'] LOOP
        IF has_table_privilege(role_name, 'public.user_notifications', 'SELECT')
           OR has_table_privilege(role_name, 'public.user_notifications', 'INSERT')
           OR has_table_privilege(role_name, 'public.user_notifications', 'UPDATE')
           OR has_table_privilege(role_name, 'public.user_notifications', 'DELETE') THEN
            RAISE EXCEPTION '% has direct access to user_notifications', role_name;
        END IF;
        IF has_table_privilege(role_name, 'public.api_refresh_tokens', 'SELECT')
           OR has_table_privilege(role_name, 'public.api_refresh_tokens', 'INSERT')
           OR has_table_privilege(role_name, 'public.api_refresh_tokens', 'UPDATE')
           OR has_table_privilege(role_name, 'public.api_refresh_tokens', 'DELETE')
           OR has_function_privilege(
               role_name,
               'public.zentrip_assign_transfer_driver(bigint,text,text,text,text,text)',
               'EXECUTE')
           OR has_function_privilege(
               role_name,
               'public.zentrip_rotate_refresh_token(text,text,text,timestamp with time zone,timestamp with time zone)',
               'EXECUTE') THEN
            RAISE EXCEPTION '% has direct access to refresh tokens or protected driver functions',
                role_name;
        END IF;
    END LOOP;
    FOREACH table_name IN ARRAY ARRAY[
        'attraction_visit_counts', 'attraction_visit_dedup'
    ] LOOP
        IF NOT (SELECT relrowsecurity FROM pg_class
                WHERE oid = to_regclass('public.' || table_name)) THEN
            RAISE EXCEPTION 'RLS is not enabled on %', table_name;
        END IF;
        FOREACH role_name IN ARRAY ARRAY['anon', 'authenticated'] LOOP
            IF has_table_privilege(role_name, 'public.' || table_name, 'SELECT')
               OR has_table_privilege(role_name, 'public.' || table_name, 'INSERT')
               OR has_table_privilege(role_name, 'public.' || table_name, 'UPDATE') THEN
                RAISE EXCEPTION '% has direct visit-table access to %',
                    role_name, table_name;
            END IF;
        END LOOP;
    END LOOP;
END
$$;
SQL
export SCOUTLY_POSTGRES_TEST_URL="jdbc:postgresql://127.0.0.1:$port/scoutly_test"
export SCOUTLY_POSTGRES_TEST_USER=scoutly_test
if [[ -z "${MAVEN_JAVA_VERSION:-}" ]]; then
  MAVEN_JAVA_VERSION="$(java -XshowSettings:properties -version 2>&1 \
    | awk -F ' = ' '/java.specification.version/ { print $2; exit }')"
fi
if [[ ! "$MAVEN_JAVA_VERSION" =~ ^[0-9]+$ ]]; then
  echo "Could not determine Maven Java release; set MAVEN_JAVA_VERSION explicitly." >&2
  exit 1
fi
python3 scripts/test_client_contract.py
mvn -B -f backend/pom.xml clean \
  -Djava.version="$MAVEN_JAVA_VERSION" \
  -Dspring.datasource.url="$SCOUTLY_POSTGRES_TEST_URL" \
  -Dspring.datasource.username="$SCOUTLY_POSTGRES_TEST_USER" \
  -Dspring.datasource.password= -Dapp.bootstrap.enabled=false test
