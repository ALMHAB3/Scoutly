# Real payments with MyPay

Scoutly takes real payments in Libyan dinars through [MyPay](https://mypay.ly).
The integration follows MyPay's documentation (<https://docs.mypay.ly/>) and the
way MyPay's own integrations call its API: the Odoo provider
(<https://github.com/BlueTech-ly/mypay-odoo>) and the WooCommerce plugin
(<https://wordpress.org/plugins/libyan-payments-for-mypay/>).

Without MyPay keys the backend keeps the **payment simulator** (the
"simulate successful / failed payment" screen). As soon as `MYPAY_CLIENT_ID`
and `MYPAY_SECRET_ID` are set, the simulator is switched off for everyone.

## 1. Before going live

1. **Apply the migrations** `20261208_plutu_payments.sql` (the payment ledger
   columns) and `20261210_mypay_payments.sql` from
   `backend/src/main/resources/migrations/`, in that order. They are also at
   the end of `backend/scripts/supabase_sync_to_project.sql`. Take a backup
   first. Without them, real checkouts fail because the ledger cannot store
   a `pending` MyPay payment.
2. **Set the dinar rate** in the admin panel (Admin → USD → LYD rate). Prices
   in the app are in US dollars; MyPay charges Libyan dinars, so the server
   converts each payment with this rate.
3. **Activate the wallets** you want on your MyPay merchant account (Sadad,
   Edfaali, Yusr Pay, Masrafi Pay), and Native Checkout for paying inside
   the phone app.

## 2. Backend environment variables

| Variable | Required | What it is |
|---|---|---|
| `MYPAY_CLIENT_ID`, `MYPAY_SECRET_ID` | yes | From MyPay's merchant dashboard. |
| `PUBLIC_API_URL` | yes | Public **https** URL of this API, ending in `/api`, e.g. `https://api.example.ly/api`. MyPay sends the customer back to `{PUBLIC_API_URL}/payments/mypay/return`. Without it the boxes stay "not activated yet". |
| `MYPAY_BASE_URL` | no | Defaults to `https://mypay.ly/pay/api/v1`. Sandbox: `https://mypay.ly/pay/sandbox/api/v1`. |
| `PAYMENT_METHODS` | no | Which boxes to show, e.g. `sadad,edfaali`. Empty = `sadad,edfaali,yusr_pay,masrafi_pay`. Also known: `tadawul` (bank card), `sahary_pay`, `mobicash`; name them only once MyPay has activated them. |

Keep the keys in the hosting provider's secret settings, never in the repository.

## 3. What the customer sees

The checkout shows four boxes, and up to three more named in `PAYMENT_METHODS`:

| Box | MyPay wallet |
|---|---|
| Sadad / سداد (`sadad`) | `sadad` |
| Edfaali / ادفع لي (`edfaali`) | `edfali` |
| Yusr Pay / يسر باي (`yusr_pay`) | `yasr-pay` |
| Masrafi Pay / مصرفي باي (`masrafi_pay`) | `masrafi-pay` |
| Sahara Pay / صحاري باي (`sahary_pay`) | `sahary-pay` |
| MobiCash / موبي كاش (`mobicash`) | `mobicash` |
| Libyan bank card / بطاقة مصرفية محلية (`tadawul`) | `moamalat` |

Each box shows the logo `assets/images/payment/<id>.png` (176×176, on white).

On Android and iOS the customer pays inside the app, on the screens of MyPay's
package `libyan_payments_for_mypay`. The app sends `native: true` with the
checkout; the server opens a session (`POST /checkout/sessions`) and gives the
app only its id and token, never the Client ID or Secret ID. MyPay wants the
same access token that created the payment. The package sends
what the customer types straight to MyPay (card details to Moamalat); nothing
of it passes through Scoutly's server.

When MyPay does not open a session, and in app versions without the package,
the same payment opens MyPay's page inside the app. On the web the page opens
in a new tab and the app waits for the result.

## 4. How a payment is trusted

- `POST /api/payments/checkout` converts the amount to LYD **on the server**,
  creates a `pending` row in `payment_attempts`, and creates the MyPay payment
  (one-time access token, then `payment/create`).
- The result comes only from MyPay's `payment/status`, asked by the server
  with the Client ID and Secret ID, when the customer returns and whenever the
  app checks the payment (`GET /api/payments/verify/{session}`). So a closed
  browser still gets its result, and no webhook is needed.
- What the package's screens report is never proof. When they say paid but
  MyPay's status is still pending, the app books nothing and does not charge
  the same purchase again until the status is known.
- Only `success` with the full amount in LYD counts. A payment MyPay first
  reports as cancelled and then as paid (within 6 hours) is recorded as paid.
- Every booking (flight, hotel, car, taxi, attraction, AI package) checks that
  the linked payment covers the price the server books it at. With MyPay on, a
  priced booking without a real payment is refused (`402 PAYMENT_REQUIRED`),
  and simulated payments are refused.

## 5. Testing

Set `MYPAY_BASE_URL=https://mypay.ly/pay/sandbox/api/v1` with your sandbox
Client ID / Secret ID and use the test data in MyPay's docs. Make a small
payment with each box, on Android and on iOS, before opening the app to
customers.

The automated tests use a fake MyPay server (`MyPayClientTest`, and
`myPayHostedPageIsSettledOnlyByMyPaysStatusEnquiry` in
`PostgresMigrationIntegrationTest`).

## 6. Other keys the app needs in production

| Variable | Used for |
|---|---|
| `GEMINI_API_KEY` | Scoutly AI chat and travel packages. |
| `GOOGLE_PLACES_API_KEY`, `GEOAPIFY_API_KEY`, `OPENTRIPMAP_API_KEY` | Attractions, ratings, hotel destination and airport search. |
| `MAIL_ENABLED=true`, `SMTP_HOST`, `SMTP_PORT`, `SMTP_USERNAME`, `SMTP_PASSWORD`, `MAIL_FROM` | Sign-up and password-reset codes; without them nobody can sign up (`backend/README.md`). |
| `PASSWORD_RESET_HMAC_SECRET` | Signs those codes. |
| `CORS_ALLOWED_ORIGINS` | The web app's exact origin. |
| `DB_URL`, `DB_USERNAME`, `DB_PASSWORD` | The production database. |
