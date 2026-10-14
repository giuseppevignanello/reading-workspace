# Testing and verification

The approved tier boundary is [free local mobile](features/local-first.md) versus [subscribed cloud/web](features/subscriptions.md). Accounts alone do not grant cloud access. [Migration](features/local-cloud-migration.md) documents UUID snapshots, exact files/passages, atomic acknowledgement, conflicts and limits. The [tier decision](decisions/003-local-free-cloud-subscription.md) supersedes earlier account-required/cache-only assumptions.


## Automated commands

```sh
(cd backend && php artisan test)
(cd apps/web && npm run build && npm run lint && npm test)
(cd apps/mobile && flutter analyze && flutter test)
php scripts/verify-postgres.php
```

The PHPUnit suite uses in-memory SQLite and mocked remote extraction/provider calls. It covers account/token creation, authorization, durable queues, duplicates, failed extraction, retries, locators, conflicts, idempotency, tombstones, collection ownership, encrypted uploads, search isolation, AI consent/citations/usage, export, and account deletion. `SecurityTest` tests unsafe protocols/IPs, untrusted imported content, and fabricated quotes.

`verify-postgres.php` uses the configured restricted runtime identity and rolls back temporary fixtures. It checks non-superuser/non-BYPASSRLS credentials, missing context, tenant read/write isolation, and the actual PostgreSQL FTS expression. SQLite tests alone do not verify RLS or PostgreSQL SQL syntax.

Web Vitest tests cover a failed sign-in, immediate queued capture, Unicode highlight offsets, suppression of stale highlight ranges, and removal of private reader/annotation state when changing accounts. TypeScript/Vite build and lint validate the frontend. Browser verification uses the local demonstration source, never the user's private content.

Flutter tests use SQLite FFI with real FTS and a fake HTTP client. They prove atomic staging, offline durability, Unicode local search, remapping dependent operations, retained conflicts, and stable operation IDs. They do not prove native plugin behavior, OS background execution, platform encryption, or PDF visual rendering.

## Manual release scenarios

Run on Android and iOS: cold/warm share from browsers; sharing before login and across a process restart; capture offline and reconnect; annotate a downloaded source offline; view/download PDF; resume a saved passage across web/mobile; conflict a note/progress on two devices; resolve without losing either draft; expire/revoke a token; export/delete account; confirm cached content cannot leak to a different signed-in user.

Run on web desktop/tablet/phone: navigation collapse, capture dialog, queued/failed/partial reader states, text selection/highlight, note edit conflict, collection/tag assignment, search retention across polling, pagination, consent, and AI disabled/error/citation behavior. Use a controlled provider fixture before credentialed integration.

Security release review must include DNS rebinding and redirected private hosts under controlled network tests, upload/PDF parser resource exhaustion, queue retry/worker termination, stored XSS attempts, and isolated account access. Run dependency audits and provider/infrastructure checks before launch. Existing unit checks are evidence, not a complete penetration test.

## Current recorded evidence

See [status](status.md) for the final counts. Browser screenshots: [desktop reader](screenshots/web-reader-desktop.jpg), [mobile reader](screenshots/web-reader-mobile.jpg). These display only a local original welcome fixture and demonstration annotations.

## Local-first pivot coverage

`SubscriptionMigrationTest` exercises account-versus-subscription denial, paid/trial/promo expiry and renewal cancellation, migration manifests/files/relationships, exact source preservation, idempotency, tenant boundaries, conflict and full rollback. `BillingProviderTest` exercises fixed server price/customer, signed Stripe events, current-state verification, RevenueCat subscriber identity/expiry/revocation and blocking account deletion while external renewal remains active. PHP EPUB checks cover spine order, script removal and invalid archives.

`local_first_test.dart` proves anonymous/expired zero backend calls, local TXT/EPUB/article processing, original-file ZIP export, stable identities and account entitlement denial. Migration tests cover stable restart snapshots, atomic relation/file mapping, incomplete/empty acknowledgements, concurrent local edits and retained progress versions. Legacy outbox tests explicitly arrange old outbox operations; new local edits use snapshot reconciliation.

Web tests include unpaid login without content requests. Provider/native SDK calls are not exercised by these tests. See [status](status.md) for final counts and [release checklist](release-checklist.md) for real device/billing acceptance. `verify-postgres.php` additionally tests subscription/migration tables under actual FORCE RLS.

Final migration race checks also cover newly added rows and changed original bytes after upload, and reject two local UUIDs mapping to the same cloud record.
