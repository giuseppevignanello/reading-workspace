# Local Free and Cloud subscription architecture

Status: approved product direction, source implementation and automated validation complete; native/live-provider acceptance pending. Supersedes the account-required P0 assumptions in earlier documents. Decision date: 2026-10-14.

## Tier boundaries

Mobile opens an anonymous, SQLite-backed workspace without authentication. Free operations process content/files on-device, never call FastAPI, never submit telemetry, never schedule cloud sync, and never invoke AI. Fetching an article contacts only its original website and does not incur service infrastructure/API costs. Previously imported sources remain readable offline. PDF, EPUB, TXT, source-linked highlights/notes, collections/tags, and local export are included forever.

Web always requires login plus an active cloud entitlement. Account creation alone grants no library, extraction, migration, synchronization, or AI access. Entitlements represent an active paid subscription, a time-bounded trial, or an explicitly granted promotional subscription. Prices/trial availability remain configurable; clients cannot grant their own subscriptions. Account management and export/deletion remain accessible without premium library access.

## Local-to-cloud migration

Upgrade explicitly opts into account/cloud communication. Migration starts only after server entitlement verification. Persist a stable workspace UUID and record IDs, a resumable migration ID, and acknowledgement mappings. Preserve original binaries, source passages/text/hashes, metadata, capture dates, progress, standalone/source-linked notes, highlights and their locators, collections/tags and relations. Do not re-extract a source during migration: that can invalidate annotations. Repeated imports must be idempotent; existing cloud records must not be silently overwritten.

Keep the local database and binaries throughout migration. Activate synced mode only after the server verifies the complete manifest and the client applies all ID mappings atomically. Interrupted uploads, process restarts, partial failures, and subscription expiry must leave a recoverable local workspace. Subscription expiry disables cloud calls/AI and returns to local mode; local mutations remain useful and are eligible for later migration/reconciliation.

## Cancellation and retention

Canceling auto-renewal preserves access until the verified entitlement end date. Then mobile returns to local mode; web library access stops. Local content is never deleted due to cancellation. An explicit local-only action can stop this device's cloud operations immediately without changing the billing contract.

Adopt **90 days of inactive cloud-content retention after entitlement expiry** for recovery/export/reactivation, with no background processing or AI during that window. This is a product choice balancing recovery with bounded infrastructure costs, not a universal market standard. Export/account deletion are exceptions to premium gating and require an explicit user request; free-mode background activity does not call them. At retention expiry, the operator runs a guarded purge of inactive cloud content, retaining the account and minimal subscription history. Local files remain untouched. Backups expire under the deployment backup-retention policy.

Billing uses Stripe hosted checkout on web and RevenueCat on native mobile, selected after the user requested the easiest common integration. See [provider setup](../features/subscriptions.md). No client SDK is configured during anonymous startup.

Market references reviewed on 2026-10-14:
- Evernote preserves content and lets users export after cancellation; cancellation takes effect at the billing-cycle end: https://help.evernote.com/hc/en-us/articles/115005949208-How-to-cancel-your-Evernote-subscription
- Notion downgrades features rather than treating cancellation as immediate content deletion: https://www.notion.com/help/plan-downgrade

The purge must default to dry-run and refuse to delete content for any currently entitled account. Production scheduling, advance customer notices, and backup retention must be configured before enabling automatic deletion.
