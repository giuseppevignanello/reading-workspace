# Architecture

The approved tier boundary is [free local mobile](features/local-first.md) versus [subscribed cloud/web](features/subscriptions.md). Accounts alone do not grant cloud access. [Migration](features/local-cloud-migration.md) documents UUID snapshots, exact files/passages, atomic acknowledgement, conflicts and limits. The [tier decision](decisions/003-local-free-cloud-subscription.md) supersedes earlier account-required/cache-only assumptions.


```mermaid
flowchart LR
 Web[React web / session cookie] --> API[Laravel API]
 Mobile[Flutter / secure token] --> API
 Mobile --> Local[Per-user SQLite / FTS / outbox]
 API --> DB[PostgreSQL / RLS / FTS]
 API --> Queue[Durable job queue]
 Queue --> Worker[Tenant-scoped extraction worker]
 Worker --> Fetch[DNS-validated / IP-pinned HTTP fetch]
 Worker --> DB
 API --> Storage[Private encrypted file storage]
 API --> AI[Configured AI provider / consent / policy gate]
```

HTTP controllers validate inputs and check ownership. Tenant middleware opens a transaction and sets PostgreSQL `app.user_id` locally; RLS applies to content and relationship tables. Workers set their own tenant context. Runtime credentials cannot bypass RLS; migrations use a separate identity. RLS is defense in depth, not a replacement for endpoint authorization or protection from a database superuser.

Imported HTML is never sent to a browser renderer. FiveFilters Readability extracts readable content, then DOM parsing produces safe text passages with HTTP(S) source links. React and Flutter render text. The fetcher resolves every redirect destination and pins the connection IP, disables proxy inheritance and scripts, and limits protocols, ports, time, redirects, and response size.

PDF/TXT originals are encrypted with Laravel's application key on a private storage disk. PostgreSQL searchable fields remain readable to authorized application queries; infrastructure volume/backup encryption is required. AI is a bounded, conventional retrieval baseline with exact-quote citation validation, optional provider configuration, explicit consent, and monthly request limits.

## Scaling boundaries

API instances are stateless with shared session/cache/queue storage. Scale queue workers independently. Keep PostgreSQL indexes and RLS tenant context, use private object storage for files, and move database-backed queues/cache to supported external backends when load warrants it. Avoid a privileged application role. The metering connection commits AI attempts independently of failed requests so retries cannot evade quotas.

Library requests paginate 50 source metadata records; readers load content on demand; mobile sync uses 10 documents / 50 other records per entity per page and advances its cursor only after all pages apply. Notes/highlights list endpoints and JSON export are initial unpaginated implementations; they need pagination/streaming or queued export before very large libraries. Do not advertise unlimited storage or AI.

Mobile caches are separated by user ID; access tokens live in platform secure storage. SQLite relies on platform device/file encryption rather than custom end-to-end encryption. Background scheduling is controlled by Android/iOS and is best effort. The native share extension has no broad browser-history or file permissions.

Paid billing, browser extensions, multi-source AI, semantic retrieval, collaboration, EPUB imports, OCR, and advanced PDF coordinates are outside this implementation. Preserve adapters and contracts when adding them; do not imply an unsupported format is readable.

## Tier and migration components

Free device path: UI → WorkspaceRepository → LocalStore/LocalContent. The backend client is disabled; article fetches contact only the original site. Files are stored/read locally and the store billing SDK is not configured. No infrastructure or external AI tokens are consumed by these operations.

Explicit subscription path: web Stripe Checkout or native RevenueCat → verified BillingController → SubscriptionAccess. Premium middleware gates cloud data/search/sync/migration/AI; extraction jobs also verify access. Accounts and entitlements are independent.

Upgrade path: stable local UUID identities → immutable manifest/record/file hashes → owner-scoped staging → atomic WorkspaceMigration import → complete acknowledgement → atomic SQLite ID/file/relation mapping → synced mode. Cloud versions prevent overwrites; leases disable transport at expiry. The bounded P0 uploader is designed for safe retries; larger streaming imports and automated conflict merging require further implementation before broad-scale acceptance.
