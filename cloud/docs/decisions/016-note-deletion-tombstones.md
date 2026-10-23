# 016 — Discoverable note deletion with durable snapshot tombstones

Date: 2026-10-19

Expose an explicit trash/Delete note action at normal mobile note entry points and in web editors. Use a shared confirmation that states the effect on the canonical note and historical writing-document copies. A failed deletion retains the editor buffer; successful deletion clears only that note's edit buffer and refreshes lists, reader checkpoints and annotation symbols. Keep independent highlights and source originals unchanged.

Mobile uses the existing full UUID snapshot reconciliation mechanism for mutations. Physically dropping a local note would omit the cloud deletion from the snapshot and allow the note to return during a later pull. Retain the complete note as a versioned `deleted_at` tombstone, excluding it from normal SQLite reads/search but including it in raw migration records. This preserves identity and provenance through full acknowledgement without introducing a new legacy outbox operation or schema.

Import note tombstones as FastAPI soft deletions. Resolve owned deleted identities as well as live ones, retain cloud-version conflict checks for deleting a live note, acknowledge repeat deletions, return cloud tombstones for unchanged stale device records and reject edited attempts to restore deleted notes. Existing authentication, subscription and tenant ownership checks still apply. Cloud sync remains disabled until every snapshot record is acknowledged.

Historical document snapshots remain historical after canonical deletion, consistent with decision 011. Deletion does not silently modify authored document prose or delete originals. There is no restore/undo UI or claim of immediate physical data erasure; existing migration conflict recovery limitations remain documented.
