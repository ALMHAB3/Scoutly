# Real payments: Plutu, DPAY and MyPay

Scoutly takes real payments in Libyan dinars through three Libyan gateways.
Any one of them is enough; add the keys of the gateways you have contracts with.

| Gateway | Sources the integration follows |
|---|---|
| [Plutu](https://plutu.ly) | API docs <https://docs.plutu.ly/api-documentation/introduction>, SDK <https://github.com/getplutu/plutu-php> |
| [DPAY](https://dpay.ly) | API docs <https://dpay.ly/docs/api>, SDK <https://github.com/ditsly/dpay-php> |
| [MyPay](https://mypay.ly) | Docs <https://docs.mypay.ly/>, MyPay's Odoo provider <https://github.com/BlueTech-ly/mypay-odoo>, WooCommerce plugin <https://wordpress.org/plugins/libyan-payments-for-mypay/> |

Without any gateway keys the backend keeps the **payment simulator** (the
"simulate successful / failed payment" screen). As soon as the keys of any
gateway are set, the simulator is switched off for everyone.

## 1. Before going live

1. **Apply the migrations** in `backend/src/main/resources/migrations/`:
   `20261208_plutu_payments.sql`, `20261209_dpay_payments.sql` and
   `20261210_mypay_payments.sql`, in that order. They are also at the end of
   `backend/scripts/supabase_sync_to_project.sql`. Take a backup first.
   Without them, real checkouts fail because the ledger cannot store a
   `pending` payment of that gateway.
2. **Set the dinar rate** in the admin panel (Admin → USD → LYD rate). Prices
   in the app are in US dollars; the gateways charge Libyan dinars, so the
   server converts each payment with this rate.
3. **Activate the services** you want on your merchant accounts.

## 2. Backend environment variables

| Variable | Gateway | What it is |
|---|---|---|
| `PLUTU_API_KEY`, `PLUTU_ACCESS_TOKEN` | Plutu | API key (`X-API-KEY`) and access token (`Authorization: Bearer`). |
| `PLUTU_SECRET_KEY` | Plutu cards | Signs the hosted card page's return. |
| `DPAY_API_TOKEN` | DPAY | Integration token from DPAY's dashboard. A `sb_tk_…` token uses DPAY's sandbox. |
| `MYPAY_CLIENT_ID`, `MYPAY_SECRET_ID` | MyPay | Client ID and Secret ID from MyPay's merchant dashboard. |
| `MYPAY_BASE_URL` | MyPay | Defaults to `https://mypay.ly/pay/api/v1`. Sandbox: `https://mypay.ly/pay/sandbox/api/v1`. |
| `PUBLIC_API_URL` | MyPay, Plutu cards | Public **https** URL of this API, ending in `/api`, e.g. `https://api.example.ly/api`. Hosted pages send the customer back to `{PUBLIC_API_URL}/payments/mypay/return` or `/payments/plutu/return`. |
| `PAYMENT_METHODS` | all | Which boxes to show, e.g. `sadad,edfaali`. Empty = `sadad,edfaali,yusr_pay,masrafi_pay`. |
| `PLUTU_BASE_URL`, `DPAY_BASE_URL` | | Default to the gateways' production URLs. |

Keep the keys in the hosting provider's secret settings, never in the repository.

## 3. Which gateway takes each box

The checkout shows four boxes. Each one uses the first gateway that is configured:

| Box | 1st choice (code in the app) | Otherwise (MyPay's page) |
|---|---|---|
| Sadad / سداد (`sadad`) | Plutu `sadadapi`: Libyana number (091/093) and birth year, then a 6-digit SMS code | MyPay `sadad` |
| Edfaali / ادفع لي (`edfaali`) | Plutu `edfali`: Almadar number (091–096), then a 4-digit SMS code | MyPay `edfali` |
| Yusr Pay / يسر باي (`yusr_pay`) | DPAY `yousrpay`: National Commercial Bank card number, then the bank's SMS code | MyPay `yasr-pay` |
| Masrafi Pay / مصرفي باي (`masrafi_pay`) | DPAY `masrefypay`: Jumhouria Bank card number, then the bank's SMS code | MyPay `masrafi-pay` |

So **MyPay alone makes all four boxes work**: the app opens MyPay's page on
the chosen wallet (inside the app on phones, in a new tab on the web), the
customer pays there, and returns to the app. A box whose gateway has no keys
is shown as "not activated yet".

DPAY bank cards: 7, 9 or 10 digits; a 9-digit card starts with the bank's
prefix (33 National Commercial Bank, 11 Jumhouria). DPAY adds its fee: the
app shows the amount the bank will debit (amount + fee).

Plutu's hosted card pages (`card` = Visa/Mastercard, `tadawul` = Libyan bank
cards) are still supported but hidden; list them in `PAYMENT_METHODS` to show
them (they also need `PLUTU_SECRET_KEY` and `PUBLIC_API_URL`).

## 4. How a payment is trusted

- `POST /api/payments/checkout` converts the amount to LYD **on the server**
  and creates a `pending` row in `payment_attempts`.
- Plutu / DPAY codes: `POST /api/payments/confirm/{session}` sends the SMS
  code to the gateway. Only the gateway's success marks the payment
  `success`; for DPAY the paid amount must cover the payment. A wrong code
  can be retried; DPAY locks a session after too many wrong codes.
- MyPay: the server asks MyPay (`payment/status`, with the Client ID and
  Secret ID) when the customer returns and whenever the app checks the
  payment (`GET /api/payments/verify/{session}`), so a closed browser still
  gets its result. Only `success` with the full amount in LYD counts. A
  payment MyPay first reports as cancelled and then as paid (within 6 hours)
  is recorded as paid. No webhook is needed.
- Plutu cards: the return is accepted only with Plutu's valid HMAC-SHA256
  signature and an amount that covers the payment. Replays change nothing.
- Every booking (flight, hotel, car, taxi, attraction, AI package) checks that
  the linked payment covers the price the server books it at. With real
  payments on, a priced booking without a real payment is refused
  (`402 PAYMENT_REQUIRED`), and simulated payments are refused.
- Wallet codes are forwarded to the gateway and never stored. DPAY's bank
  card number goes to DPAY and is not stored. Card details on hosted pages
  never reach Scoutly.

## 5. Testing

- Plutu sandbox: the SDK examples use the OTP `111111` (Sadad) and `1111` (Edfaali).
- DPAY sandbox (`sb_tk_…` token): OTP `111111` succeeds, `000000` fails.
- MyPay sandbox: set `MYPAY_BASE_URL=https://mypay.ly/pay/sandbox/api/v1`
  with your sandbox Client ID / Secret ID, and use the test data in MyPay's
  docs (<https://docs.mypay.ly/>).

Make a small payment with each box before opening the app to customers.

The automated tests use fake gateway servers that follow each contract:
`PlutuClientTest`, `DPayClientTest`, `MyPayClientTest`, and the `plutu*`,
`dpay*` and `myPay*` tests in `PostgresMigrationIntegrationTest`.

## 6. Other keys the app needs in production

| Variable | Used for |
|---|---|
| `GEMINI_API_KEY` | Scoutly AI chat and travel packages. |
| `GOOGLE_PLACES_API_KEY`, `GEOAPIFY_API_KEY`, `OPENTRIPMAP_API_KEY` | Attractions, ratings, hotel destination and airport search. |
| `MAIL_ENABLED=true`, `SMTP_HOST`, `SMTP_PORT`, `SMTP_USERNAME`, `SMTP_PASSWORD`, `MAIL_FROM` | Password-reset emails. |
| `PASSWORD_RESET_HMAC_SECRET` | Signs password-reset codes. |
| `CORS_ALLOWED_ORIGINS` | The web app's exact origin. |
| `DB_URL`, `DB_USERNAME`, `DB_PASSWORD` | The production database. |
