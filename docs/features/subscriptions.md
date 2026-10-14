# Cloud subscriptions and billing

## User behavior

An account and a subscription are separate. Registration never grants cloud access. Web login without an active entitlement shows subscription/management/export actions and does not load or poll library endpoints. Mobile remains locally usable without subscribing. Premium enables cloud storage/sync, backend extraction and consented AI, including questions/summaries across up to ten sources.

Paid, trial and promotional subscriptions use the same time-bounded access check. Renewal cancellation keeps access through the verified period end. At expiry mobile returns to local mode; web library access stops. Cached sources, originals and local annotations remain. An explicit “Use local mode” stops this device’s cloud calls immediately without canceling billing.

Stripe hosted Checkout is the web purchase flow; Stripe’s customer portal manages renewals. RevenueCat integrates Apple/Google store subscriptions in Flutter. Store purchase/restore is followed by authenticated server verification; client purchase success or checkout return URLs alone never grant access. Failed/pending verification leaves content local.

## Data and API

`subscriptions` stores owner, provider/external ID, paid/trial/promotional kind, status, start/end, cancellation flag and event version. PostgreSQL forces tenant RLS. Active requires `active`/`trialing`, start reached and end still future. `GET /subscription` and auth responses include an entitlement. Premium library/sync/migration/AI endpoints return HTTP 402 `subscription_required` when inactive. Account/profile/export/deletion, checkout and recovery stay authenticated but ungated.

- `POST /billing/checkout`: UUID `request_id`; server selects price and customer, supports promotion codes. Idempotency key belongs to the authenticated user. Does not activate access.
- `POST /billing/portal`: authenticated user’s Stripe customer only; returns hosted URL.
- `POST /billing/mobile/refresh`: reads the authenticated RevenueCat subscriber from the server API and returns verified access.
- `POST /billing/stripe/webhook`: official Stripe SDK checks the raw body/signature. Subscription events retrieve current Stripe state under an owner lock, check customer/user metadata and the configured price. Deleted subscriptions revoke access.
- `POST /billing/revenuecat/webhook`: secret Authorization header, then authoritative subscriber lookup. Requires app user ID `reading-user-<backend-id>`. Missing/expired/refunded entitlements revoke access.
- `POST /billing/webhook`: optional provider-neutral normalized signed adapter contract; not an end-user grant endpoint. HMAC-SHA256 of `<timestamp>.<raw-body>` with a five-minute tolerance; monotonically increasing `event_version`. Fields: user_id/provider/external_id/kind/status/starts_at/ends_at/cancel_at_period_end/event_version.
- `POST /subscription/cancel`: manual development subscriptions only. Live subscriptions use their provider’s management flow; the backend does not claim cancellation until verified.

The mobile expiry lease is stored locally; expiry disables backend transport even offline. The server rechecks every premium request and the extraction worker checks entitlement before processing. Development grants use `php artisan subscriptions:grant email --days=30 --kind=trial`, only in local/testing environments. No signup auto-grant or production manual grant exists.

## Retention

Cloud content is recoverable/exportable for **90 days after effective expiry**. Local data is never purged by this policy. `subscriptions:purge` defaults to dry-run; `--execute` deletes eligible inactive cloud content/files and retains the account/subscription history. Active accounts and accounts inside retention are skipped. Re-subscription resets the retention lifecycle. Automatic scheduling is intentionally absent until notice delivery, backup retention and operational recovery are configured. Do not schedule destructive purges before those are ready.

## Provider setup

Server secrets in `backend/.env`: STRIPE_SECRET, STRIPE_WEBHOOK_SECRET, STRIPE_PRICE_ID, BILLING_WEB_URL, REVENUECAT_SECRET_API_KEY (API v1 subscriber-read permission), REVENUECAT_WEBHOOK_SECRET (at least 32 random characters), REVENUECAT_ENTITLEMENT=premium. Defaults leave live billing disabled. `STRIPE_TRIAL_DAYS=0`; operator-controlled trials can be enabled, at most 30 days, for accounts without subscription history. No specific price or automatic free month is imposed.

Stripe: configure a recurring Price and hosted customer portal. Send `customer.subscription.created`, `.updated`, `.deleted` to `/api/v1/billing/stripe/webhook`. Use the signing secret for that endpoint. The REST API version comes from the installed official PHP SDK. Only the configured Price grants access. Checkout success/cancel URLs use the operator’s fixed web URL, never a client-supplied redirect.

RevenueCat: connect App Store/Play Console products; attach them to the `premium` entitlement and current Offering. Configure the Authorization header as `Bearer <REVENUECAT_WEBHOOK_SECRET>` and the webhook `/api/v1/billing/revenuecat/webhook`. Configure restore behavior to keep purchases with their original app user ID; automatic transfers between accounts are not supported. Purchases must occur after app login with the backend user ID. Promotional grants must be time-limited; lifetime purchases are outside this subscription model.

Build mobile with public SDK keys only: `--dart-define=REVENUECAT_IOS_PUBLIC_KEY=...` and `--dart-define=REVENUECAT_ANDROID_PUBLIC_KEY=...`. Never put server keys into mobile/web builds. Free startup does not configure the SDK. The user sees store product prices and confirms through the native store. Add the app-store-required subscription disclosures/links and provision store sandbox products before native acceptance.

## Validation and limitations

Provider requests are mocked. Tests exercise signature failures, server-selected prices, owner/customer isolation, trials, cancellation, expiry and revocation. No real charge, credentialed provider webhook delivery or native store purchase was executed. Provider keys, products, portal configuration and native provisioning are required for live billing. Account deletion requires verified renewal cancellation for active/past-due external subscriptions; cancel through the provider first. Deletion does not pretend to cancel an external billing contract. Production notice delivery and automatic retention scheduling remain operational acceptance work.

References: [Stripe subscriptions](https://docs.stripe.com/billing/subscriptions/build-subscriptions), [Stripe signature verification](https://docs.stripe.com/events/manage-webhook-endpoints), [RevenueCat Flutter](https://www.revenuecat.com/docs/getting-started/installation/flutter), [RevenueCat webhooks](https://www.revenuecat.com/docs/integrations/webhooks/event-types-and-fields).
