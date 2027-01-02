# Scoutly Java

This is a copy of the Scoutly Flutter app with the same assets and visual UI, paired with a Java Spring Boot backend in `backend/`.

## Java toolchain

Use JDK 25 or newer to run the backend and Android Gradle build. The Android app continues to compile Java and Kotlin to Java 17 bytecode; its Gradle wrapper is pinned to 9.1.0 for Java 25 runtime support.

## Run the backend

Configure `DB_URL`, `DB_USERNAME`, `DB_PASSWORD`, and `SERPAPI_KEY` as described in [backend/README.md](backend/README.md), then run `mvn spring-boot:run` from `backend/`.

## Backend tests

Run the backend suite with `bash scripts/test-backend.sh`. It first checks the Flutter/Spring endpoint contract, then runs the mock-based Java tests. PostgreSQL migration and HTTP integration tests are skipped in this mode because the script unsets database settings and does not start a database.

To run the full suite, including those PostgreSQL tests, use `bash scripts/test-postgres.sh`. It creates a fresh temporary PostgreSQL cluster bound only to `127.0.0.1`, loads the base schema, drops the seven feature tables to simulate an older database, and applies the migration chain before running all backend tests. It then stops and removes the cluster. The script clears database connection environment variables and does not connect to Supabase or use application database credentials. PostgreSQL server tools (`initdb`, `pg_ctl`, `createdb`, and `psql`), Maven, and JDK 25 or newer are required. `MAVEN_JAVA_VERSION` can override the compiler release when the installed JDK supports it.

The full PostgreSQL suite also runs in GitHub Actions on pushes and pull requests via `.github/workflows/backend-postgres.yml`.

## Supabase migration order

**Back up the Supabase database before any manual SQL change.** No migrations were applied to production as part of this work. `schema.sql` is only for a new/temporary database; never use it to reset an existing Supabase database.

For an existing database, first run the read-only schema/policy inspection query in `docs/DATABASE_VERIFICATION.md` and compare its output with the migration files. Then apply only missing work as a database owner, in this order:

1. `backend/src/main/resources/migrations/20261101_schema_migrations.sql` — create the private migration ledger.
2. `backend/src/main/resources/migrations/20261101_global_airport_directory.sql` — run only if the airport columns/indexes are absent.
3. `backend/src/main/resources/migrations/20261101_role_access_rls.sql` — one-time baseline. Do **not** replay it against an existing policy set. If the runtime role/helpers already exist, compare policy definitions and skip this file; record its version in `schema_migrations` only after confirming the intended baseline is present.
4. `backend/src/main/resources/migrations/20261102_landmark_catalog.sql`
5. `backend/src/main/resources/migrations/20261103_hotel_destination_catalog.sql`
6. `backend/src/main/resources/migrations/20261104_core_data_rls.sql`
7. `backend/src/main/resources/migrations/20261104_payment_attempts.sql`
8. `backend/src/main/resources/migrations/20261105_user_push_tokens.sql`
9. `backend/src/main/resources/migrations/20261107_user_notifications.sql` — creates the authenticated notification inbox; apply before enabling booking notifications.
10. `backend/src/main/resources/migrations/20261107_offer_flight_link.sql` — adds the existing partner-flight association to travel offers.
11. `backend/src/main/resources/migrations/20261115_user_saved_data.sql` — stores favorites, flight price alerts, and app settings (notification toggles, language, currency, theme) per account instead of only on the device.
12. `backend/src/main/resources/migrations/20261122_app_settings.sql` — admin-managed settings such as the USD → LYD reference rate.
13. `backend/src/main/resources/migrations/20261130_visa_applications.sql` — Libyan visa applications; apply before releasing the Visa screen.
14. `backend/src/main/resources/migrations/20261201_ai_chat_message_payload.sql` — adds `ai_chat_messages.payload` so Scoutly AI package cards are kept with the chat history. The chat works without it (text only is stored).
15. `backend/src/main/resources/migrations/20261213_flight_seat_occupancy.sql` — flight-wide seat occupancy and expired-hold cleanup as database functions, so every customer sees seats held by others. **Apply before deploying the backend that uses it**: the seat map and seat reservation call these functions.
16. `backend/src/main/resources/migrations/20261218_landmark_search_area_purge.sql` — optional: lets the backend remove landmark search-area cache rows 30 days after they expire (every 6 hours, as `zentrip_api_runtime`). Without it the backend skips the purge. Not included in the first shortcut script below.
17. `backend/src/main/resources/migrations/20261218_shared_rate_limits.sql` — optional: keeps the sign-up, seat-hold, reset-code and reset-guess limits in the database (hashed keys only), so they survive restarts and are shared across instances. Without it the backend uses its in-memory limits. Not included in the first shortcut script below.
18. `backend/src/main/resources/migrations/20261222_transfer_driver_details.sql` — driver, car and route columns for taxi rides, and the function partners use to assign a driver. Without it the ride screen shows "a driver will be assigned" and no route map, and assigning a driver answers `TAXI_DRIVER_DETAILS_UNAVAILABLE`. Not included in the first shortcut script below.
19. `backend/src/main/resources/migrations/20261223_refresh_tokens.sql` — refresh tokens for app sessions and the function that rotates them. With it, sign-in from an app version that supports renewal gives a 1-hour access token and a 60-day refresh token; without it, sign-in keeps giving a 30-day access token. Not included in the first shortcut script below.
20. `backend/src/main/resources/migrations/20261224_usernames.sql` — the optional user name shown in the profile. Without it everything else in the profile still saves, and choosing a user name answers `USERNAME_UNAVAILABLE`. Not included in the first shortcut script below.
21. `backend/src/main/resources/migrations/20261226_announcements.sql` — the announcement board on the home screen. Without it the home screen shows no board and the admin tab answers `ANNOUNCEMENTS_NOT_INSTALLED`. Not included in the first shortcut script below.
22. `backend/src/main/resources/migrations/20261227_uploaded_images.sql` — account photos and partners' hotel and car photos. Without it they are still written to `backend/uploads`, which a new deployment can erase. After it is applied, start the server again: it copies the files it finds there, and their links stay the same.
23. `backend/src/main/resources/migrations/20261228_admin_requests.sql` — trip and passport requests the administrator approves or rejects, discounts on offers, and announcements that open one offer. Requires step 21 (`20261226_announcements.sql`). Without it those screens answer `ADMIN_REQUESTS_NOT_INSTALLED` and the rest keeps working. Not included in the first shortcut script below.
24. `backend/src/main/resources/migrations/20261229_passport_encryption.sql` — stores passports of passport requests encrypted. Requires step 23. Without it the passport screens answer `ADMIN_REQUESTS_NOT_INSTALLED`. **Set `PASSPORT_RSA_PRIVATE_KEY` before deploying the backend that uses it**: without the key, flight seats cannot be booked. See `docs/PASSPORT_ENCRYPTION.md`. Not included in the first shortcut script below.
25. `backend/src/main/resources/migrations/20261229_visa_passport_encryption.sql` — stores the passport of visa applications encrypted. Requires step 13. **Apply before deploying the backend that uses it**: without it the visa screens report that the migration is required. Not included in the first shortcut script below.
26. `backend/src/main/resources/migrations/20261212_visa_ministry_workflow.sql` — sending a visa application to the Ministry and attaching its approval document. Requires step 13. **Apply steps 25–28 before deploying the backend that uses them**: without them the visa screens report which migrations are required.
27. `backend/src/main/resources/migrations/20261215_visa_types.sql` — visa types, the referral reference and stays of up to a year. Requires step 13.
28. `backend/src/main/resources/migrations/20261215_visa_residence.sql` — the applicant's country of residence. Requires step 13.
29. `backend/src/main/resources/migrations/20261227_offer_booking_requests.sql` — the table of the former request form for travel programs. The app no longer writes to it; step 33 moves its requests.
30. `backend/src/main/resources/migrations/20261228_user_passport_profiles.sql` — the encrypted passport a customer keeps in the profile and uses to fill in bookings. Without steps 30 and 31 it answers `PASSPORT_STORAGE_UNAVAILABLE`.
31. `backend/src/main/resources/migrations/20261229_passport_profile_keys.sql` — lets those passports move to a new key. Requires step 30.
32. `backend/src/main/resources/migrations/20261229_visa_document_encryption.sql` — keeps the Ministry's approval documents encrypted in the database. Requires step 26. **Apply before deploying the backend that uses it**, like steps 25–28.
33. `backend/src/main/resources/migrations/20261230_offer_requests_to_admin.sql` — copies the requests of step 29 to the administrator's trip requests, once. Requires step 23. Only needed when customers already sent such requests; nothing is deleted.
34. `backend/src/main/resources/migrations/20261231_trip_request_payments.sql` — lets customers pay for a trip request after its approval. Requires step 23 and `20261210_mypay_payments.sql`. Without it the button is not shown and the administrator arranges the payment.

To see what is missing, paste `backend/scripts/production_preflight.sql` into SQL Editor: it changes nothing and names the file for every row that says `MISSING`.

`backend/src/main/resources/migrations/20261124_offer_itinerary.sql` — the day plan of an offer — has no step number and is in neither shortcut below: apply it after step 12. Without it an offer cannot be saved with a day plan.

Shortcut: `backend/scripts/supabase_sync_to_project.sql` contains steps 1–15 (and the payment migrations) plus a guarded cleanup, in this order, and is safe to rerun. Paste it into SQL Editor after taking a backup; its last result must show `OK` on every row.

Shortcut for steps 23–34: `backend/scripts/supabase_steps_23_to_34.sql` applies them together or not at all, stops with the names of the earlier steps it needs when they are missing, and is safe to rerun. Take a backup first; its last result must show `OK` on every row.

The feature migrations are transactional and safe to rerun after a successful commit. Do not mark an older migration as applied merely because a similarly named table exists; verify its columns, policies, grants, and helper functions first. The backend does not run production migrations automatically. After applying, confirm `zentrip_api_runtime` is `NOLOGIN` and `NOBYPASSRLS`, the database login can `SET ROLE zentrip_api_runtime`, and the visit tables deny direct `anon`/`authenticated` access while runtime API calls still work. If `SUPABASE_DB_USER` is not `postgres`, verify it can assume the runtime role.

Supabase SQL Editor cannot read files from this repository. After the backup and inspection steps, open one migration file at a time, paste its complete contents into SQL Editor, and run it only if the checklist above says it is safe and missing. Keep the file's transaction intact. Do not replay the one-time role baseline against an existing policy set; reconcile unexpected policies before applying `20261104_core_data_rls.sql`. After each successful migration, verify its row in `public.schema_migrations` and rerun the read-only metadata/permission checks. The exact read-only queries and the locally verified expected state are in `docs/DATABASE_VERIFICATION.md`.

`payment_attempts` records only the success/failure of the in-app **simulator** and links it to one booking, flight trip, or transfer. It stores no card number, security code, or expiry and is not proof of a real charge.

## CORS origins

Cross-origin browser access is disabled unless `CORS_ALLOWED_ORIGINS` is set. Set it to a comma-separated list of exact origins, including scheme and port when applicable (for example, `https://app.example.com,https://admin.example.com`). Do not use `*`, wildcard patterns, paths, or a trailing slash. Same-origin app preview/API requests and native Flutter requests do not need a CORS origin entry.

## Push-token storage

`POST` and `DELETE /api/users/fcm-token` require an authenticated session and operate only on the current user's device token. The `user_push_tokens` table is protected by RLS and migration `20261105_user_push_tokens.sql`. Push delivery remains disabled in Flutter until Firebase client configuration and backend Firebase Admin credentials are installed; registering a token alone does not send notifications.

Booking and flight confirmations are also written to `user_notifications` in the same database transaction as the successful booking. The authenticated notification endpoints return only the current user's records and support per-item and bulk read state. Apply `20261107_user_notifications.sql` before releasing the booking endpoints that write these events. The administrator's decisions on visas, passports and trip requests are written there too, and so is what the customer cancels. When a customer's inbox is read, a flight that leaves within three days is reminded of once (`notif_trip` in the settings turns it off), and an offer an administrator added in the last week is told once (`notif_promo`). A tap on a notification opens the page it is about; the server names the page from `event_key`, because `target_type` holds only trips and bookings. An administrator has no inbox: the dashboard counts the waiting requests every minute and says when one arrives. The app reads the inbox every minute while it is on the screen, when the customer comes back to it, and after a pull on the home page. These persisted inbox notifications work without FCM; operating-system push alerts still require Firebase configuration on both client and backend.

Travel offers must link to an active partner flight listing. Admins choose the existing flight in Catalog → Offers; the API derives its airline and base fare from that listing rather than accepting duplicate flight data. The customer then uses the normal fare, passenger, seat, and simulated-payment flow. Confirmation saves the flight trip and linked package booking in the existing `trips` and `bookings` tables in one transaction. Apply `20261107_offer_flight_link.sql` before using the new offer editor or package checkout.

## Run Flutter

From this project root, run:

```powershell
flutter pub get
flutter run -d chrome --dart-define=SCOUTLY_API_URL=http://127.0.0.1:8080/api
```

The copied app targets the Java API in `backend/`. Android emulators use `http://10.0.2.2:8080/api`; desktop and web builds use `http://127.0.0.1:8080/api`. VS Code's Run and Debug menu includes Chrome and Windows configurations pinned to the local API URL. For a physical phone, run Flutter with `--dart-define=SCOUTLY_API_URL=http://<computer-LAN-IP>:8080/api` and allow port 8080 through the computer's firewall.# scoutly

## Release the Android app

See [docs/ANDROID_RELEASE.md](docs/ANDROID_RELEASE.md) for the signing key and the store bundle.

## Admin dashboard

The Flutter app includes a responsive, Arabic/English admin dashboard with live customer, reservation, and booked-value summaries. Admin endpoints verify the account role on every request; customer accounts remain the default.

To grant the first admin role, create the intended account, then start the backend with `APP_ADMIN_EMAIL` set to that existing account's exact email. The backend promotes only that account at startup. Alternatively, a database administrator can promote an existing account directly with `UPDATE users SET role = 'admin' WHERE email = 'admin@example.com';`. Never expose admin promotion through a public endpoint.# scoutly

A new Flutter project.

## Getting Started

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Learn Flutter](https://docs.flutter.dev/get-started/learn-flutter)
- [Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Flutter learning resources](https://docs.flutter.dev/reference/learning-resources)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.

## Worldwide landmark catalog

Landmark discovery uses OpenTripMap as the only tourism POI provider. Keep
`OPENTRIPMAP_API_KEY` in Replit Secrets; the backend reads it and the Flutter app
never receives it. OpenTripMap does not document Arabic responses, so Arabic
searches use supported English place text. When a city query is Arabic, Geoapify
is used only as a country-aware geocoder before OpenTripMap fetches the POIs; it
is not a tourism data source. If OpenTripMap cannot resolve another city and a
country is supplied, the same geocoding fallback is used. Keep provider
attribution and follow OpenTripMap/OSM licensing terms.

The catalog migration is additive and leaves the existing `tourist_monuments`
table unchanged. Back up the target database, ensure
`20261101_role_access_rls.sql` has run, then apply
`backend/src/main/resources/migrations/20261102_landmark_catalog.sql` in Supabase.
Without the migration, live OpenTripMap search still works, but persistent
30-day caching and global alias search are unavailable.

Exact provider/Wikidata identities and places under 50 m apart are canonicalized.
Places 50–300 m apart remain separate and are queued for review unless the
duplicate verifier is configured. The importer never deletes places or rewrites
legacy tables. The current environment has no Anthropic credential, so ambiguous
places stay in the review queue. To enable automated checks, add `ANTHROPIC_API_KEY`
to backend Secrets and, if needed, set `ANTHROPIC_MODEL`. Verifier failures remain
in the review queue. Never put either value in Flutter or a client `.env` file.

The duplicate audit is read-only and requires a verified backup file:

```sh
bash scripts/audit-landmark-duplicates.sh --dry-run --backup /path/to/backup.dump
```

It reports up to 500 nearby or shared-Wikidata candidates from the new catalog.
It has no apply mode. Legacy curated monuments have no coordinates in their
current schema and are excluded.

Map searches request only visible bounds, debounce map movement in Flutter, and
return clusters at low zoom. Search responses and aliases are cached in the
database for 30 days; the app does not download the entire world.

`LandmarkAreaService` answers a new landmark search first and saves it in the
background, because saving takes several database requests for each landmark.
After a start it also searches the Libyan cities that are not saved yet, one
after the other (turn off with `SCOUTLY_FEATURED_LANDMARKS_WARM_UP=false`). An
expired area still answers at once while it is renewed. A result with missing
landmarks or photos is not saved; the missing ones are asked for again after 40
seconds, 2 minutes and 10 minutes. When at most three landmarks are still
unreadable after that, the result is kept for one day only.

The categories of a known area ("historical", "museum", ...) are picked from its
landmarks, without asking the provider for each category. A search reads the 80
best-known landmarks; where the provider knows more, the category is answered
from those at once and searched completely in the background.

## Hotel destination autocomplete

The Libyan cities (`LibyanPlaces.java`, and the same list in
`lib/models/libyan_cities.dart`) are suggested from the first letter; the app
shows them without waiting for the server. The server adds what the optional
`hotel_destinations` catalog has: install
`backend/src/main/resources/migrations/20261103_hotel_destination_catalog.sql`
in the Supabase database after `20261101_role_access_rls.sql`. Only for three or
more letters that match neither is the Geoapify geocoder asked, which knows
whole names only. A hotel search finds the hotels of a city under each spelling
of its name ("Sebha", "Sabha", "سبها").
The car search offers the same cities in the same way, without the server, and
car companies can list cars in all of them. Hotels, flights and transfers are
listed in the cities with an airport.

Flights and hotels come only from Scoutly's local (Libyan) partner listings;
there is no external flight or hotel provider. Hotel checkout uses the existing
simulated partner-payment flow.
