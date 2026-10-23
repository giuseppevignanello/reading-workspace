# Cloud synchronization and independent mobile

## User behavior

The cloud service synchronizes owned subscribed workspaces through versioned HTTP endpoints. Mobile currently remains standalone; it neither uploads nor downloads cloud data, and old scheduled deliveries cannot re-enable it. Its originals, local changes and pending/recovery snapshots stay on device. Native share-target capture still saves sources locally.

## API/data contracts and implementation

`GET /sync?since&until&page` returns documents/notes/highlights/reading_progress/collections/tags, plus cursor/page/last_page. The first cursor becomes `until` for all subsequent pages. Documents page ten rows, other entities fifty; commit a cursor only after every page applies. Include tombstones with `deleted_at`; stable UUIDs, source hashes and note attachment keys remain unchanged.

`POST /sync` accepts up to fifty UUID operations with type/payload; owner-scoped operation IDs return their original results on retry. Supported capture/notes/highlights/progress/archive/document/collection/tag operations retain their documented contracts. Cloud versions reject conflicting updates with `current`; never overwrite a client draft automatically. Full UUID snapshots use the [migration contract](local-cloud-migration.md).

Implementation: Python `workspace/app.py`/`domain.py`, persistent operation ledger, owner locking, subscription checks and PostgreSQL tenant RLS. No worker imports Flutter code or reads a mobile database.

## Validation and limitations

Python tests cover operation idempotency, versions, ownership, subscription denial, tombstones, complete-snapshot rollback and original integrity. Mobile tests separately verify zero backend transport from old active sessions, local operations and background paths. No cross-device/native acceptance is claimed. The web has no offline service worker. Conflict merge UI, unlimited streaming exports and future mobile network integration remain deferred.
