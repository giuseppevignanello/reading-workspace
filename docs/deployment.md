# Deployment, backup, and operations

For a personal Android installation without hosting a backend, follow [the APK and phone installation guide](android-installazione.md).

The approved tier boundary is [free local mobile](features/local-first.md) versus [subscribed cloud/web](features/subscriptions.md). Accounts alone do not grant cloud access. [Migration](features/local-cloud-migration.md) documents UUID snapshots, exact files/passages, atomic acknowledgement, conflicts and limits. The [tier decision](decisions/003-local-free-cloud-subscription.md) supersedes earlier account-required/cache-only assumptions.


## Runtime topology

Deploy the React build behind HTTPS with `/api` and `/sanctum` on the same origin routed to Laravel. Use PHP-FPM behind a production web server, not `artisan serve`. Run extraction workers separately with `queue:work --tries=3 --timeout=60`; supervise/restart them after deployments. Use PostgreSQL, private object storage, and shared session/cache/queue storage for horizontally scaled API nodes. Laravel migrations are committed; migration jobs use a separate role.

Production configuration must set `APP_ENV=production`, `APP_DEBUG=false`, a secret `APP_KEY`, `SESSION_SECURE_COOKIE=true`, appropriate session domain and Sanctum first-party domains, narrowly scoped CORS origin, and PostgreSQL runtime credentials with no superuser/BYPASSRLS privileges. Configure trusted proxies only for known ingress addresses; ingress must strip untrusted forwarded headers. Restrict direct API/database/storage exposure.

## Deploy sequence

1. Build/install locked dependencies; run all automated checks and native platform gates.
2. Back up database, encrypted files, and keys; validate the last restore drill.
3. Apply migrations with the migration role; ensure default grants for the runtime role and sequences.
4. Deploy API/web/workers; clear/cache Laravel configuration as appropriate and restart workers.
5. Verify `/up`, authenticated library/capture, tenant isolation, extraction queue, and provider disabled/enabled states.
6. Observe queue depth, generic failure codes, API latency/statuses, storage usage, and monthly AI usage without logging content.

Queue fetching must also run behind network egress rules that deny internal/private/metadata networks. Application URL validation is mandatory defense in depth, not a substitute for network isolation. Keep resource limits on PHP workers and uploads; PDF parsing requires process/container memory/time limits before public launch.

## Encryption and keys

Enable encrypted PostgreSQL volumes/backups and object storage with managed encryption keys. Keep Laravel `APP_KEY` in a secrets manager separated from stored ciphertext; uploaded-file encryption depends on it. Back up keys separately with restricted access. Rotating/removing an encryption key without re-encrypting files makes them unreadable. Do not log tokens, original URLs with secrets, extracted texts, prompts, or provider response bodies.

SQLite caches rely on Android/iOS file/device protection; do not claim end-to-end encryption. Set app-group signing and platform data protection during native release review.

## Backup and recovery

Take encrypted PostgreSQL backups and private-object-store snapshots/versioned backups on a documented schedule. Back up the storage key references together with encrypted files. Run periodic restore drills into an isolated environment using the appropriate encryption keys, then verify capture, file download, annotations, search, and RLS under runtime credentials. Define your own measured RPO/RTO rather than claiming untested values.

For the local Docker service, `docker compose exec -T postgres pg_dump -U reading_migrator -d reading_workspace` produces a database dump; keep any output in an encrypted restricted destination. Never commit dumps or `.env` files. Production should use managed backup tooling and access auditing.

## Retention and deletion

P0 keeps document/note/highlight/collection/tag tombstones for synchronization. Account deletion physically removes active relational content and file objects; encrypted backups expire under the operator's published retention window. Adopt a documented log/backup/metric retention policy before launch. Object versioning and backup recovery must not inadvertently re-expose deleted accounts. Large exports should become queued/streamed rather than raising synchronous memory limits indefinitely.

Billing is disabled; pricing remains a product hypothesis. Enabling paid subscriptions requires a separately configured provider, verified webhook signatures, idempotent entitlement changes, refunds/cancellation behavior, and release documentation. No payment account or price is fabricated.

## Subscription retention operations

`php artisan subscriptions:purge` is a dry run. Configure notices, backup expiry and recovery, review eligibility, then opt in to `--execute` only under the documented 90-day inactive-content policy. No destructive scheduler is enabled by source installation. The command rechecks entitlements under owner locks, removes private originals/staging directories and cloud records, and retains accounts/subscription history. Never delete device SQLite files as part of cloud cancellation. Re-subscription restarts the lifecycle.

Stripe webhook/customer portal and RevenueCat store setup are release gates; see [billing setup](features/subscriptions.md). The queue must restart after changes; entitlement checks run before extraction. Expired queued sources can be retried after renewal. Provider failures do not grant access.
