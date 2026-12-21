# Snapshot reconciliation and previous cloud data transfer

## User behavior

The cloud service provides full-snapshot migration and sync endpoints. Mobile starts synchronization after the user explicitly connects an active Premium account. The app preserves original files, annotations, identities, outbox and legacy interrupted snapshots locally. Opening the Premium landing or activating a web account in the browser starts no migration.

## API/data contracts

`POST /migrations` accepts UUID `id`, UUID `workspace_id`, and manifest entries with entity/local UUID/payload SHA-256 and optional original SHA-256/size. Supported entities: documents, notes, highlights, reading_progress, collections, tags. At most 20,000 entries; duplicate identities rejected. Restarting a batch requires the identical manifest.

`POST /migrations/{id}/records` stages 1–50 exact `payload_json` UTF-8 strings, checking hashes before persistence and preserving unknown metadata in `local_snapshot`. Maximum four million characters per record and two million extracted document characters. Relationships use UUIDs. Empty drafts, formatted bodies, stable canonical `note_key`, quotations/locators, tombstones and source representations survive.

`POST /migrations/{id}/files/{localId}` verifies multipart bytes/hash/size against the document manifest; at most 100 MiB. Direct browser uploads remain bounded to 20 MiB. `GET /migrations/{id}` reports receipt hashes. `POST /migrations/{id}/complete` verifies every record/original and imports all relationships atomically. Missing content, foreign IDs, duplicate canonical note identities or version conflicts roll back. An unchanged local record receives current cloud state; edited stale records return 409 with `current`. Deleted cloud content cannot be resurrected by an edited live snapshot. Source cascades retain independent drafts/references. Repeating completion returns its original acknowledgement, including mappings and authoritative records.

Every endpoint requires owner authentication and active subscription. The mobile client validates the full mapping and authoritative record set, applies the mapping transactionally alongside the unchanged local IDs, and enables sync after complete acknowledgement and pull. It retains SQLite and its original files. No automatic conflict merge exists.

## Explicit previous-server transfer

`python -m workspace.cli import-legacy --originals /ABSOLUTE/PRIVATE/STORAGE` defaults to dry-run. Supply `LEGACY_DATABASE_URL` and `LEGACY_STORAGE_KEY` in the operator environment, plus target `DATABASE_URL`/`STORAGE_KEY`. The source connection is read-only. The importer validates and decrypts every original before any target writes. Execution with `--execute` requires an empty target and copies users, subscription periods, all domain records/tombstones, relationships and AI history atomically. Every source database/file remains unchanged. New cloud IDs have explicit mappings; sessions are reissued. Unknown domain metadata is retained. Previous staging records and original binaries are stored as encrypted recovery archives and exposed through owner export; previous in-progress protocol batches need a fresh future client snapshot, not automatic replay.

New tables use an independent `rw_*` schema. Alembic does not alter/drop previous tables. Back up/rehearse before cutover; keep previous databases/storage/keys until acceptance. A failed execution may leave unreferenced encrypted objects, which must not be swept until backup and reference review.

## Implementation, validation and limitations

`workspace/migration.py`, `legacy.py`, `storage.py`, `app.py`; local mobile remains separately tested. Python regressions cover incomplete files, mismatched hashes, exact original bytes, Unicode passages, shared-note keys, empty drafts, relationship rollback, owner/subscription checks, repeat completion, version conflicts and tombstones. The importer test checks dry-run, exact decrypted originals, preserved source files/database and occupied-target rejection. Large production imports, native devices and credentialed deployment cutover remain separate acceptance work. No destructive conversion or source-volume deletion is automated.

The previous-data importer expects a consistent relational database and a local snapshot of its private original-storage tree. Remote object storage must first be exported to that tree under the same keys. It never downloads/deletes remote objects automatically. Keep the original encryption key; wrong/missing keys or unreadable files stop before target database writes.
