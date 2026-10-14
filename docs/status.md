# Implementation status

Last updated: 2026-10-14. Scope: approved P0 and local-free/cloud-subscription pivot. Source implementation is verified below; native releases and live billing/AI acceptance remain pending.

## Implemented

- Anonymous free mobile workspace: SQLite/FTS, on-device article parsing, PDF/EPUB/TXT import and originals, local readers/progress, highlights/notes, collections/tags/search and ZIP export. Backend transport defaults off; no local AI, backend telemetry or cloud synchronization.
- Premium-only authenticated web and cloud endpoints. Separate paid/trial/promotional subscription entitlements, expiry gates, cancellation-at-period-end, immediate device local-only mode, and 90-day inactive cloud recovery retention with opt-in purge.
- Stripe hosted web checkout and customer portal; official signed subscription webhooks. RevenueCat Flutter purchase/restore/management and server-authoritative subscriber verification. No account-created entitlement or checkout-return activation.
- Resumable local-to-cloud UUID snapshots, exact record/file hashes, source/annotation/metadata preservation, ownership/version checks, atomic server import and SQLite acknowledgement. Empty upgrades, interruption and concurrent edits preserve data. Original files are cached while premium for local reading after expiry.
- Laravel/PostgreSQL RLS, queues/private encrypted originals, source capture/extraction including bounded EPUB, readers/annotations/organization/search/versioned synchronization. Premium consented single/multi-document Q&A/summaries with original-source citations and usage limits. Existing legacy outbox remains supported.
- Updated design, feature, architecture, API, provider, migration, retention and release documentation. Laravel Boost tooling installed as required by backend guidance.

## Verification evidence

- Backend: **54 tests / 257 assertions passed**; Pint applied.
- PostgreSQL: migrations applied; restricted runtime role verified for owner access, cross-tenant read/write denial, missing-context denial, full-text search and all new subscription/migration tables. Fixtures rolled back.
- Mobile: **22 real SQLite tests passed**; Flutter analyzer clean. Tests cover anonymous zero backend calls, local extraction/export, EPUB order, expiry, identities, interrupted/incomplete/empty migrations, original file remapping, progress versions, concurrent edits/new records, and changed originals.
- Web: **6 behavior tests passed**, TypeScript/Vite build and lint clean. Unpaid account test confirms no library loading. Existing account-change/selection tests retained.
- Browser: local demo login reaches the subscription gate without entitlement; explicit development trial unlocks the workspace and the multi-source AI selector. No real payment/provider answer was executed. [Subscription screen](screenshots/web-subscription-gate.png). Earlier reader screenshots document the prior P0 layout, not native acceptance.

Total automated tests: **82 passed** (54 backend, 22 mobile, 6 web).

## Remaining acceptance and limits

Android SDK and full Xcode are absent. Signed native builds, PDF engine/device rendering, share extension provisioning, process-kill/background execution and RevenueCat store sandbox purchase/restore remain unverified. Free runtime transport is tested at the repository boundary; native network instrumentation remains a release gate.

Live Stripe/RevenueCat keys, recurring products/prices, webhooks, portal/store setup and subscription disclosures must be configured. Billing was tested against mocked provider responses and verified signatures. AI remains disabled until a provider and approved policy are configured; no remote AI keys/answers are supplied.

Snapshot migration is bounded to 20,000 records, 20 MiB per original and documented text/JSON limits. Unlimited streaming migration, dedicated snapshot conflict merge UI, automatic merging of two local caches, local ZIP restore UI and orphan-file cleanup automation are not included. Conflicts/errors retain both versions and local exports remain available.

Renewal cancellation preserves access until expiry; retention does not delete device files. Automatic cloud purge scheduling is disabled until notices, backup expiry and recovery are ready. Encryption/access audits and production operations remain deployment acceptance work. SQLite relies on device/platform encryption, not SQLCipher. Server processing is not end-to-end encrypted.

OCR, advanced PDF coordinates, featured images, web offline support, password reset/email verification, richer conversation history and P1/P2 improvements remain future scope. Expired mobile tokens require explicit sign-in again; cached content and drafts remain local.
