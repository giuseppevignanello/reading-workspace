# Offline synchronization and native sharing

## User behavior

The mobile app opens anonymously and saves/reads/processes content locally. See [free local reading](local-first.md), [subscriptions](subscriptions.md) and [migration](local-cloud-migration.md) for the current mode boundary. Premium synchronization starts only after a verified entitlement and complete migration acknowledgement. An outbox exposes failures and conflicts. Shared URLs are persisted in secure storage before local processing and are transferred to a durable local capture. New local edits use resumable UUID snapshot batches; the legacy operation outbox still reuses UUID operation IDs.

## Contracts and implementation

`LocalStore`, `WorkspaceRepository`, Workmanager, receive_sharing_intent, Android SEND filter, iOS ShareExtension target. Anonymous/account-bound SQLite records, stable UUID identities, FTS, original files, mode/entitlement metadata and cursor, resumable snapshots, and legacy outbox. See the synchronization decision and API for paging/conflict rules.

Detailed payloads and errors: [API reference](../api.md). Shared decisions: [architecture](../architecture.md).

## Validation

SQLite mobile tests cover local durability, atomic rollback, Unicode FTS, temporary-ID mapping, retained conflicts, and stable retry IDs, interrupted pagination watermarks, and cache deletion. Backend idempotency and tombstone tests.

## Limitations and future changes

OS background runs are best effort, never a guaranteed interval. iOS provisioning/app-group registration and native device tests remain required. There is no web offline service worker. Originals are downloaded while entitled for offline reading after expiry; an interrupted initial sync may leave some files uncached. Device storage relies on platform encryption. Signing out preserves the account cache and opens a separate anonymous database.

When extending this feature, preserve ownership, source provenance, and durable retry/conflict behavior; update this document and the relevant tests with the new contract.


## Device reading resume

Mobile saves its automatic extracted-reader checkpoint locally in SQLite metadata, keyed by stable document UUID, separately from synchronized `reading_progress`. It works in anonymous, subscribed and expired-subscription local reading without a transport request, entitlement change, dirty snapshot or outbox operation. Full migration acknowledgement preserves UUID identity so the same checkpoint remains accessible after integer document IDs change. It is device/account-database specific and is not part of cross-device progress or exported source/annotation contracts. See [reading](reading.md) for restore priority, lifecycle flush and limitations; real SQLite reopen and acknowledged-migration regressions cover durability and identity retention.
