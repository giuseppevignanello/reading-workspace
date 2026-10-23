# Cloud subscriptions

## User behavior

An account alone grants no cloud access. Web requires active paid/trial/promotional access. Expiry blocks library/search/sync/migration/AI; retained data and originals can still be exported. Renewal cancellation preserves access through the verified period end. Mobile is independent/standalone and exposes no billing, login, upgrade or migration action.

## API/data contracts and implementation

`GET /subscription` and auth user responses return active/provider/kind/status/ends_at/cancel_at_period_end/retention_ends_at/manage_url/checkout_available. Active means an active/trialing status, start reached, end in the future. Content routes return 402 `subscription_required` without an entitlement; unauthenticated requests return 401. Extraction workers recheck entitlement.

`POST /billing/checkout` requires UUID `request_id`; Python's official Stripe client selects customer/price server-side with owner-scoped idempotency. Checkout return URLs do not activate access. `POST /billing/portal` uses the authenticated user's customer only. `POST /billing/stripe/webhook` verifies the raw-body signature, retrieves current subscription state under owner lock, checks customer/metadata/price, and applies verified periods/revocation. Reordered deliveries reread authoritative state.

`POST /billing/webhook` is an optional trusted normalized adapter, not a user entitlement grant: HMAC-SHA256 of `<timestamp>.<raw-body>`, five-minute tolerance, secret at least 32 characters. Fields: user_id/provider/external_id/kind/status/starts_at/ends_at/cancel_at_period_end/event_version. Versions must increase; older/repeated versions do not overwrite current state. Provider IDs cannot move between users.

`POST /subscription/cancel` supports development manual subscriptions only; external renewals use the provider. Development `python -m workspace.cli grant EMAIL --days 30` is limited to local/testing. No production manual grants or signup auto-grant exists. Native billing refresh/webhooks are unavailable pending a future mobile API integration.

Configuration: STRIPE_SECRET, STRIPE_WEBHOOK_SECRET, STRIPE_PRICE_ID, WEB_URL, optional BILLING_WEBHOOK_SECRET. Never supply server keys to the web build. Provider setup requires operator-owned products/prices, checkout/portal and webhook configuration; no real charge or store purchase was executed here.

## Retention

Cloud recovery lasts 90 days after effective expiry. `python -m workspace.cli purge` is dry-run; `--execute` explicitly removes eligible inactive cloud content/private files while preserving account/subscription history. Owner locks and entitlement rechecks exclude active and within-retention users. Automatic destructive scheduling remains disabled until notice/backup/recovery procedures are reviewed. Device data is never involved. Source soft deletion retains encrypted originals for recovery until account/retention deletion.

## Validation and limitations

Python tests cover signature denial, monotonic events, no signup grant, expiration/worker denial, account-deletion renewal safeguards, owner isolation and recovery without entitlement. Stripe tests use mocked official-client calls; live provider, refund, portal and webhook delivery acceptance remains operational work. Production PostgreSQL RLS must be tested with restricted credentials separately from SQLite regressions. Native subscriptions are deferred.
