# Synchronization and conflict policy

Status: implemented P0 baseline.

Canonical IDs are positive integer server IDs. Mobile-only records use negative temporary IDs. UUID operation IDs are scoped to the user and provide retry idempotency. The mobile client maps temporary IDs after acknowledgement and rewrites dependent note/highlight/progress/organization operations.

A local mutation and its outbox entry commit in one SQLite transaction. The server applies each sync request transactionally and saves its result. Repeating an acknowledged operation ID returns the saved result. Mobile sends operations in order and keeps failed requests and draft payloads.

Notes, highlights, source metadata, and reading progress require an expected `version`. Concurrent edits receive HTTP 409 and the current server record; pending text remains available. Mobile shows both versions and requires an explicit choice before applying the draft over the latest server record. Reading progress uses the same version policy, not automatic highest-progress or last-clock-wins. Clients do not trust device timestamps to resolve edits.

Pull synchronization uses server `updated_at` watermarks, a fixed upper bound during pagination, inclusive second boundaries, and idempotent upserts. The watermark is committed only after every page is applied. Documents, notes, highlights, collections, and tags have deletion tombstones. Pending local records are not replaced by incoming snapshots.

A device dormant beyond any future tombstone-retention window must perform a full cache refresh. P0 retains tombstones rather than silently purging them. Account deletion revokes access and physically deletes active records/files, so offline clients cannot synchronize that account afterward.

Before increasing scale, add monotonic change-log cursors, streaming/pagination for annotations, cache quotas, and a tested tombstone-retention/reset protocol. Keep the no-content-loss tests when changing this mechanism.

## Local-first update (2026-10-14)

New mobile edits stay local and use UUID snapshot reconciliation when subscribed; anonymous use creates no cloud outbox or background transport. The legacy outbox contract above remains supported for existing pending operations. See [local-cloud migration](../features/local-cloud-migration.md) for immutable snapshots, acknowledged versions, atomic mapping and preserved conflicts. Snapshot completion never clears unacknowledged local content. A dedicated snapshot conflict merge UI is future work.
