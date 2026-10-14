# Offline synchronization and native sharing

## User behavior

The authenticated mobile app saves links/notes/highlights/progress locally before network work. An outbox exposes failures and conflicts. Shared URLs are persisted in secure storage before login/processing and are transferred to a durable per-user capture. Background/foreground retries reuse UUID operation IDs.

## Contracts and implementation

`LocalStore`, `WorkspaceRepository`, Workmanager, receive_sharing_intent, Android SEND filter, iOS ShareExtension target. Per-user SQLite records, FTS, cached files, metadata cursor, and outbox. See the synchronization decision and API for paging/conflict rules.

Detailed payloads and errors: [API reference](../api.md). Shared decisions: [architecture](../architecture.md).

## Validation

Eight mobile tests cover local durability, atomic rollback, Unicode FTS, temporary-ID mapping, retained conflicts, and stable retry IDs, interrupted pagination watermarks, and cache deletion. Backend idempotency and tombstone tests.

## Limitations and future changes

OS background runs are best effort, never a guaranteed interval. iOS provisioning/app-group registration and native device tests remain required. There is no web offline service worker. Mobile PDF caching depends on platform file/device encryption; cache quotas/secure cache removal on logout need additional product policy.

When extending this feature, preserve ownership, source provenance, and durable retry/conflict behavior; update this document and the relevant tests with the new contract.
