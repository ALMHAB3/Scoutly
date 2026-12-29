# Scoutly on Replit

This repository keeps its existing Flutter frontend and Java Spring Boot backend.

## Run

Use the **Run** button (`Start Scoutly` workflow), or:

```sh
env -u SUPABASE_DB_USER -u DB_USERNAME bash scripts/start-replit.sh
```

Spring Boot serves both the compiled Flutter web app and `/api` on `0.0.0.0:5000`.
Web API requests use the same origin; mobile/desktop API configuration is unchanged.

This Repl's development app uses Replit's managed PostgreSQL when
`SCOUTLY_DATABASE_PROVIDER=replit`; Replit supplies `DATABASE_URL` automatically.
Never set or replace `DATABASE_URL` manually. A fresh import has an empty database
and must be migrated before selecting the Replit provider. Production remains on
Supabase until a separate, approved production cutover. The first run downloads
the pinned toolchains and builds both apps, so it takes longer than subsequent starts.
Optional provider keys are not required to launch the app.
The existing Cairo, Plus Jakarta Sans, and Poppins UI fonts are bundled under
`assets/fonts/ui/` with their licenses. Keep these assets registered so Arabic
text renders in the preview without depending on external font downloads.

## Build after editing

```sh
bash scripts/build-replit.sh
```

Then restart the workflow. The web preview serves a release build, not hot reload.
The build script installs local SDKs if missing, resolves Flutter dependencies,
builds the web app, runs isolated backend unit tests, and packages the Java backend.
The full PostgreSQL integration suite runs separately using the command below.

SDKs are Flutter 3.44.0 and Java 25, stored in ignored `.local/toolchains/`.
Maven and Python are configured in `.replit`. Do not commit SDKs or build outputs.

## Database and safety

`SCOUTLY_DATABASE_PROVIDER` selects `replit` or `supabase` and defaults to
`supabase`. Development uses Replit PostgreSQL only when it is explicitly set to
`replit`; the published app continues using Supabase unless production is separately
configured for a cutover. Keep `SUPABASE_DB_URL` and its credentials in Replit
Secrets for that production connection:

- `SUPABASE_DB_URL`: PostgreSQL URI (optionally containing credentials) or JDBC URL.
- `SUPABASE_DB_PASSWORD`: required if the URL does not contain a password.
- `SUPABASE_DB_USER`: optional; otherwise uses the URL username, then `postgres`.

The Supabase workflow deliberately ignores the separate `SUPABASE_DB_USER` and
`DB_USERNAME` overrides and uses the username embedded in the connection URL.
Keep the exact database username in that URL.

The launcher normalizes connection settings without logging credentials.
Pooler connections must use the pooler's exact username, not always `postgres`.
Port 6543 connections disable server-side prepared statements to avoid
Supabase transaction-pooler session collisions. The backend also defaults
PG JDBC `prepareThreshold` to zero, including when started outside this launcher.

The current development database was migrated from Supabase without changing the
Supabase source. The two hand-created backup tables were intentionally excluded.
The launcher defaults to:

- `DB_SCHEMA_INIT=never`: do not initialize or reset the schema.
- `APP_BOOTSTRAP_ENABLED=false`: do not run startup schema maintenance or role reconciliation.

The Replit development schema includes the current project migrations and a
dedicated non-login, non-bypass runtime role. Do not reset or reinitialize this
populated database. Startup does not apply migrations automatically; review and
apply new schema changes deliberately. Replit Publish does not carry custom roles,
grants, functions, or row-level-security policies to production. Apply and verify
those objects separately before any future production cutover.

The existing bootstrap resets partner access unless all partner accounts are
configured. Enable it only deliberately after reviewing the database and
`APP_PARTNER_ACCOUNTS`. Running the backend outside the Replit launcher retains
its original bootstrap behavior.

## External features

Core app startup does not require optional provider keys. AI chat requires
`GEMINI_API_KEY` from Google AI Studio; map search uses `SERPAPI_KEY`; Google
Places synchronization uses `GOOGLE_PLACES_API_KEY`. Email recovery requires the
SMTP and password-reset settings documented in `backend/README.md`. Missing
configuration must be reported explicitly, not replaced with invented credentials
or simulated success.

Payments in the imported project are mock payments, not real charges.
Account and partner photos are kept in the database (`uploaded_images`, migration `20261227_uploaded_images.sql`) and served at `/uploads/...`. Files already in `backend/uploads` are copied there when the server starts.

### Comparison exchange rates

`GET /api/exchange-rates` fetches Frankfurter v2 daily reference rates using a USD
pivot. No API key is needed. Each quote retains its publication date; successful
responses are cached in memory for six hours, and failed refreshes have a
five-minute retry cooldown. Restarting a server discards its rate cache. A cold
failure returns HTTP 503; a failed refresh can retain the last dated snapshot.

Flight and hotel result screens default to USD and allow another comparison
currency. Rates over four days old are flagged, and rates over seven days old
are not used. Unsupported/expired conversions are shown as unavailable, sort
after comparable prices, and are excluded by price filters. Same-currency
comparisons need no exchange rate. Comparisons retain full precision before
display rounding.

Flight comparisons use the requested cabin's traveler total. Partner outbound
prices are not ranked as round-trip totals. Hotel comparisons and
category thresholds use per-room, per-night prices in the selected currency;
these are not a guarantee of equivalent taxes or fees.

## Checks

```sh
python3 scripts/test_run_replit.py
.local/toolchains/flutter/bin/flutter test
bash scripts/test-backend.sh
bash scripts/test-postgres.sh
```

`test-postgres.sh` creates a temporary loopback-only PostgreSQL database, applies
the schema there, exercises real HTTP-controller/JDBC flows, and removes the
temporary database when finished. It explicitly removes the external database
secrets from its environment. Never point integration tests at Supabase.

Provider secrets configured in Supabase Vault or Edge Functions are not
automatically injected into this Java process. Configure the keys above in this
Replit project's Secrets for the corresponding features to work.

Profile passport storage and encrypted booking passenger records also require
`PASSPORT_RSA_PRIVATE_KEY`: an unencrypted PKCS#8 PEM RSA private key of at least
3072 bits. Store it only in Replit Secrets. Generate one locally with
`openssl genpkey -algorithm RSA -pkeyopt rsa_keygen_bits:3072 -out passport_private.pem`;
keep a protected backup. Losing or replacing the key without decrypting and re-encrypting all
stored records makes that data unrecoverable.

For local preview only, `SCOUTLY_PROVIDER_ENV_FILE` can select an ignored uploaded
environment file. The launcher reads only `GEMINI_API_KEY`, `GEMINI_MODEL`,
`GEMINI_FALLBACK_MODEL`, `GEMINI_READ_TIMEOUT_SECONDS`, `SERPAPI_KEY`, and
`GOOGLE_PLACES_API_KEY`; existing environment variables take
precedence. It does not apply database, admin, partner, or service-role values
from that file. Uploaded `.env` files are excluded from Git and publishing.
Use Replit Secrets rather than this local-file option for publishing.
Leave `SCOUTLY_PROVIDER_ENV_FILE` unset unless that file actually exists in this
workspace; uploaded credential files are not included in a GitHub import.

The launcher disables automatic Google Places startup synchronization to prevent
unrequested API usage and database updates when a provider key is first added.
Explicit hotel listing updates can still request rating synchronization.
