# Premium cloud synchronization

## User behavior

The cloud service synchronizes owned subscribed workspaces through versioned HTTP endpoints. Premium mobile clients can explicitly sign in, upload their local workspace and pull cloud changes. Free and cold-start mobile sessions remain local. Previously scheduled mobile deliveries never enable sync.

The web workspace shares cloud-saved notes, highlights and progress records with connected Premium clients. The reader's **Save cloud position** publishes the current passage and fraction. **Go to cloud position** opens that bookmark even when the browser has a different local checkpoint. Automatic scroll checkpoints stay in each browser until published. Opening the Premium landing from mobile does not transfer local data.

## API/data contracts and implementation

`GET /sync?since&until&page` returns documents/notes/highlights/reading_progress/collections/tags, plus cursor/page/last_page. The first cursor becomes `until` for all subsequent pages. Documents page ten rows, other entities fifty; commit a cursor only after every page applies. Include tombstones with `deleted_at`; stable UUIDs, source hashes and note attachment keys remain unchanged.

The mobile adapter selects the additive keyset response with `after_id=0`. It returns the same entity arrays in global ID order across at most ten entities per request, plus `cursor` and `next_after_id` (null on the final page). Pass the first `cursor` as `until` on later pages and resume from `next_after_id`. Subsequent reconciliations use the last durably applied cursor as `since`. The keyset avoids offset shifts when earlier entities change mid-pull. A missing related record stops atomic local application and leaves the prior cursor for retry.

`POST /sync` accepts up to fifty UUID operations with type/payload; owner-scoped operation IDs return their original results on retry. Supported capture/notes/highlights/progress/archive/document/collection/tag operations retain their documented contracts. Cloud versions reject conflicting updates with `current`; never overwrite a client draft automatically. Full UUID snapshots use the [migration contract](local-cloud-migration.md).

Implementation: Python `workspace/app.py`/`domain.py`, persistent operation ledger, owner locking, subscription checks and PostgreSQL tenant RLS. No worker imports Flutter code or reads a mobile database.

## Validation and limitations

Python tests cover operation idempotency, versions, ownership, subscription denial, keyset paging under edits, tombstones, complete-snapshot rollback and original integrity. Mobile tests verify zero transport from old sessions, upload interruption, local IDs and applying web changes. Cross-device acceptance on physical hardware is part of the rollout. The web has no offline service worker, and competing changes require review.
