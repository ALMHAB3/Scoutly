# Passport encryption

Passports are sealed by the backend before they reach the database:

| Data | Where | Who can read it |
|---|---|---|
| Passport requests and their photo | `passport_requests.sealed_details`, `sealed_photo` | the customer (details), administrators |
| Passport in a visa application | `visa_applications.sealed_details` | the customer, administrators |
| Approval document of a visa | `visa_applications.sealed_document` | the customer, administrators |
| Passport kept in the profile, and its photo | `user_passport_profiles` | only the customer |
| Travelers of a booked flight | `trips.details -> 'passengers_sealed'` | `GET /api/admin/trips/{id}/passengers`, `GET /api/partner/trips/{id}/passengers` (the airline's own flights) |

Each value has its own AES-256-GCM key, wrapped with the server's RSA key
(OAEP-SHA256). The account and the field are authenticated, so a value cannot be
moved to another account. Administrator and airline reads are logged as
`Passport access: ...`, without passport data.

This protects a leaked database or backup. It does not protect against someone
who controls the server, because the server holds the key.

**Not sealed:** contact details, dates of travel and decisions, which are not
passport data. Approval documents uploaded by an earlier version are still
files in `uploads/visa-approvals/`: they are no longer public, but they are not
encrypted and a new deployment can erase them.

## First deployment

1. Create the key on your own computer. It must be at least 3072 bits:

   ```bash
   openssl genpkey -algorithm RSA -pkeyopt rsa_keygen_bits:3072 -out passport_private.pem
   ```

2. Keep a protected copy outside Replit. **If the key is lost, the sealed
   passports cannot be recovered.** Never commit it or send it in a chat.
3. Save the file's whole content as the secret `PASSPORT_RSA_PRIVATE_KEY`.
4. Back up the database, then apply from
   `backend/src/main/resources/migrations/`: `20261229_passport_encryption.sql`,
   `20261229_visa_passport_encryption.sql`, `20261228_user_passport_profiles.sql`,
   `20261229_passport_profile_keys.sql` and `20261229_visa_document_encryption.sql`.
5. Deploy the backend.
6. Seal what was stored earlier (below). Older backups still hold it readable.

Without the key the server starts, but adding a passport, applying for a
visa, attaching its approval document and holding flight seats answer `503 PASSPORT_ENCRYPTION_UNAVAILABLE`. Seats are held before the
payment, so nobody pays for a flight that cannot be booked. A key that is set
but invalid stops the server from starting.

## Sealing earlier data

As an administrator, repeat this until `remaining` is 0:

```bash
curl -X POST -H "Authorization: Bearer $ADMIN_TOKEN" "$API_URL/admin/passport-data/reseal"
```

It seals up to 50 trips, passport requests, visa applications, visa documents and
profiles each
per call. If `remaining` stops falling, the server log names the rows no
configured key can open.

Travelers in `passengers_encrypted` and profiles without a `key_id` were sealed
by an earlier version. They stay readable as long as the key they were sealed
with is configured, and resealing converts them.

## Replacing the key

1. Move the old key to `PASSPORT_RSA_PREVIOUS_KEYS` (several PEM blocks may
   follow each other) and set the new one as `PASSPORT_RSA_PRIVATE_KEY`.
2. Restart, then reseal as above until `remaining` is 0.
3. Remove the old key from the secrets, but keep it as long as you keep
   backups made before the change.
