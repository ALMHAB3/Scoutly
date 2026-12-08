# Real payments with Plutu

Scoutly takes real payments through [Plutu](https://plutu.ly), the Libyan
payment gateway. The integration follows Plutu's API documentation
(<https://docs.plutu.ly/api-documentation/introduction>) and the official SDK
(<https://github.com/getplutu/plutu-php>).

Without Plutu credentials the backend keeps the **payment simulator** (the
"simulate successful / failed payment" screen). As soon as `PLUTU_API_KEY` and
`PLUTU_ACCESS_TOKEN` are set, the simulator is switched off for everyone.

## 1. Before going live

1. **Apply the migration** `backend/src/main/resources/migrations/20261208_plutu_payments.sql`
   to the database. It is also at the end of `backend/scripts/supabase_sync_to_project.sql`.
   Take a backup first. Without it, real checkouts fail because the ledger
   cannot store a `pending` payment.
2. **Set the dinar rate** in the admin panel (Admin → USD → LYD rate). Prices
   in the app are in US dollars; Plutu charges Libyan dinars, so the server
   converts each payment with this rate.
3. **Activate the services** you want on your Plutu merchant account (Sadad,
   Edfaali, local bank cards, MPGS Visa/Mastercard).

## 2. Backend environment variables

| Variable | Required | What it is |
|---|---|---|
| `PLUTU_API_KEY` | yes | Plutu API key (sent as `X-API-KEY`). |
| `PLUTU_ACCESS_TOKEN` | yes | Plutu access token (sent as `Authorization: Bearer`). |
| `PLUTU_SECRET_KEY` | for cards | Signs the hosted card page's return. |
| `PUBLIC_API_URL` | for cards | Public **https** URL of this API, ending in `/api`, e.g. `https://api.example.ly/api`. Plutu sends the customer back to `{PUBLIC_API_URL}/payments/plutu/return`. Only for the hidden card pages. |
| `PAYMENT_METHODS` | no | Which boxes to show, e.g. `sadad,edfaali`. Empty = `sadad,edfaali,yusr_pay,masrafi_pay`. |
| `PLUTU_BASE_URL` | no | Defaults to `https://api.plutus.ly/api/v1`. |

Keep the keys in the hosting provider's secret settings, never in the repository.

## 3. What the customer sees

The checkout shows four payment boxes:

| Box | Gateway | Status |
|---|---|---|
| Sadad / سداد (`sadad`) | Plutu `sadadapi` | Works once the Plutu keys are set. Libyana number (091/093) and the account holder's birth year, then a 6-digit SMS code. |
| Edfaali / ادفع لي (`edfaali`) | Plutu `edfali` | Works once the Plutu keys are set. Almadar number (091–096), then a 4-digit SMS code. |
| Yusr Pay / يسر باي (`yusr_pay`) | not Plutu | Shown as "not activated yet". Plutu does not list Yusr Pay; it is offered by other gateways (e.g. MyPay, DPAY). It needs that gateway's API to be integrated. |
| Masrafi Pay / مصرفي باي (`masrafi_pay`) | not Plutu | Same as Yusr Pay. |

Without any payment keys, all four boxes run the payment simulator so the
app can be tried end to end.

Plutu's hosted card pages (`card` = Visa/Mastercard, `tadawul` = Libyan bank
cards) are still supported but hidden; list them in `PAYMENT_METHODS` to show
them (they also need `PLUTU_SECRET_KEY` and `PUBLIC_API_URL`). On phones the
hosted page opens inside the app; on the web it opens in a new tab and the
app waits for the server to record the result.

## 4. How a payment is trusted

- `POST /api/payments/checkout` converts the amount to LYD **on the server**
  and creates a `pending` row in `payment_attempts`.
- Wallets: `POST /api/payments/confirm/{session}` sends the SMS code to Plutu.
  Only Plutu's success marks the payment `success`. A wrong code can be retried.
- Cards: `GET /api/payments/plutu/return` accepts the result only if Plutu's
  HMAC-SHA256 signature (made with `PLUTU_SECRET_KEY`) is valid and the charged
  amount covers the payment. Replays change nothing.
- Every booking (flight, hotel, car, taxi, attraction, AI package) checks that
  the linked payment covers the price the server books it at. With Plutu on, a priced
  booking without a real payment is refused (`402 PAYMENT_REQUIRED`), and
  simulated payments are refused.
- Card numbers and wallet codes never pass through Scoutly's servers or the
  database: the card form is Plutu's, and the SMS code is forwarded to Plutu
  and not stored.

## 5. Testing

Plutu gives test credentials for its sandbox. Its SDK examples use the OTP
`111111` (Sadad) and `1111` (Edfaali). Make a small test payment with each
method before opening the app to customers.

The automated tests use a fake Plutu server that follows the SDK contract
(`PlutuClientTest`, and the `plutu*` tests in `PostgresMigrationIntegrationTest`).

## 6. Other keys the app needs in production

| Variable | Used for |
|---|---|
| `GEMINI_API_KEY` | Scoutly AI chat and travel packages. |
| `GOOGLE_PLACES_API_KEY`, `GEOAPIFY_API_KEY`, `OPENTRIPMAP_API_KEY` | Attractions, ratings, hotel destination and airport search. |
| `MAIL_ENABLED=true`, `SMTP_HOST`, `SMTP_PORT`, `SMTP_USERNAME`, `SMTP_PASSWORD`, `MAIL_FROM` | Password-reset emails. |
| `PASSWORD_RESET_HMAC_SECRET` | Signs password-reset codes. |
| `CORS_ALLOWED_ORIGINS` | The web app's exact origin. |
| `DB_URL`, `DB_USERNAME`, `DB_PASSWORD` | The production database. |
