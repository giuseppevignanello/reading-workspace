# Local workspace migration and reconciliation

## User behavior

Choose Upgrade, log in/register and activate or restore a subscription. The app verifies server access before uploading anything. It retains the entire local database and original files during upload. Reading/export remain available; normal editing is paused while a migration is pending. Settings → Upgrade/resume retries the saved snapshot. Settings → Use local mode restores local editing if migration cannot continue.

The app activates synced mode only after complete server acknowledgement and one atomic SQLite mapping transaction. Interruptions, mismatched hashes, missing files, expired subscriptions or version conflicts preserve local content. A conflict exposes the current cloud version and retains the upload snapshot; it never silently overwrites either draft. The dedicated conflict-merge UI for snapshot migrations is not yet implemented. Export the local version before resolving a cloud conflict; the legacy operation outbox retains its existing review UI.

Cancellation leaves cached data usable locally. Local edits can be reconciled when a subscription becomes active again. The workspace is bound to the first cloud account; a different account cannot upload that workspace. Sign-out retains the account cache and creates a separate anonymous database. Returning to an account can reopen its stored cache when the current anonymous workspace is empty. If both have content, export the current workspace and sign out before reopening the older account cache; automatic merging of two local databases is not implemented.

## Contracts

Stable workspace UUID and per-record UUIDs are independent of SQLite/server integer IDs. An immutable persisted migration snapshot contains a UUID batch ID, original local JSON, exact upload JSON, payload SHA-256 and optional original-file SHA-256/size. Relationships are expressed through local UUIDs. The server stores full record snapshots for unknown metadata preservation and does not re-extract text. Draft kind, source-reference snapshots and inactive-highlight metadata are preserved directly in annotation `metadata_json`, not just within `local_snapshot`; empty draft bodies survive normalization. References use hashes/locators rather than nested integer IDs. Source passages/hashes and original binaries survive migration; stale annotations are preserved with `metadata_json.locator_stale`.

1. `POST /migrations`: `{id, workspace_id, manifest:[{entity,local_id,payload_hash,file_hash?,file_size?}]}`. Entity is documents/notes/highlights/reading_progress/collections/tags. Returns received record/file hashes and status. Same batch must use the same manifest.
2. `POST /migrations/{id}/records`: `{records:[{entity,local_id,payload_json}]}`; hash checks use exact UTF-8 bytes, without cross-language JSON canonicalization. Client chunks 25 records; API accepts at most 50.
3. `POST /migrations/{id}/files/{localId}`: original bytes as multipart `file`, verified against manifest. Encrypted at rest using the existing server storage scheme.
4. `POST /migrations/{id}/complete`: validates every record and required file; imports all entities/relationships in one tenant transaction; returns `{status, workspace_id, mappings, records}`. Empty workspaces are valid. Missing relations or conflicts roll back the entire import. Repeated completion returns the prior acknowledgement.
5. Client checks every mapping, checks the complete local record set and original bytes have not changed since snapshot creation, atomically applies authoritative records/IDs/relations/file keys and preserves stable UUIDs. Clears the snapshot only after acknowledgement and sets mode to synced.

`GET /migrations/{id}` retrieves status. Every route requires owner authentication and active subscription. Limits: 20,000 manifest records, 20 MiB per original, 4 million characters per uploaded JSON record, 2 million extracted-text characters per document. Beyond these bounds the snapshot remains local; chunked large-library orchestration is future work.

Existing owned cloud records carry remote_id/cloud_version. Changed local records require that cloud_version still matches. Unchanged cloud records use current server data rather than overwriting remote edits. Name collisions preserve separate groups with a UUID suffix; original names remain in metadata. A later batch prunes completed staging rows from the same workspace; referenced original files remain in private storage. Operational orphan-file cleanup must retain any referenced binaries and should be validated before automation.

## Validation and limitations

Backend tests include empty drafts and source-reference snapshot preservation. Backend tests cover subscription/owner isolation, exact files/passages, notes/highlights/progress relationships, incomplete imports, atomic rollback, idempotent completion, hash rejection and version conflicts. SQLite tests cover stable identities, retries with the same batch, relationship remapping, empty upgrades, incomplete acknowledgements and concurrent local edits. Native process-kill/device/large-library acceptance remains required. Migration has a bounded snapshot implementation; it is not a streaming, unlimited-library uploader.


## Shared note attachments

Non-draft `metadata_json.note_key` and draft `metadata_json.references[].note_key` use UUIDs independent of integer note/document mappings. Both remain unchanged in snapshot payloads and acknowledged records; key format/identity collisions are validated on cloud import. A duplicate has a distinct canonical key. Current clients resolve attached bodies from canonical notes, keeping `note_body`, original quotations, legacy raw draft text and source locators as recoverable snapshots. No source or annotation is deleted for this upgrade. Old clients require an update to render live attachments; ambiguous unkeyed legacy snapshots remain historical rather than being incorrectly reassigned. Shared edits do not bypass existing cloud versions, conflicts, ownership, entitlement, preservation or full-acknowledgement requirements.

## Deleted-note reconciliation — 2026-10-19

Mobile note deletions remain complete records with `deleted_at`, stable UUID, body, source provenance and incremented local version in the immutable migration snapshot. They are hidden from the normal SQLite note lists/search. The server validates `notes.deleted_at` as a nullable timestamp and imports it as a soft deletion, returning its mapping and authoritative tombstone with every other acknowledged record. The client retains that hidden tombstone after atomic acknowledgement; originals and historical attachment snapshots remain intact.

Owned deleted identities can be resolved in later batches, including by `remote_id`. Deleting a live cloud note still requires its original `cloud_version`, so a concurrent remote edit produces the existing migration conflict. Repeating a deletion acknowledges the same tombstone. An unchanged stale live snapshot receives the cloud deletion; a locally edited live snapshot cannot resurrect it and receives a conflict. No new endpoint or legacy outbox operation is added; authentication, active subscription, tenant isolation and complete acknowledgement rules remain in force. Automated mobile/backend regressions cover these cases. Native-device/cross-device deployment acceptance remains outstanding.
