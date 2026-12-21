# Local workspace backup and restore

## User behavior

Settings offers **Export all local data**, **Import local backup**, and **Open a previous local workspace**. The app shows local storage wording and has no account, subscription, service upgrade or synchronization screen. Pull to refresh still reloads local content.

Export creates a ZIP of the currently open workspace. It includes saved sources and extracted text, original file bytes, notes and writing documents, highlights (including Unicode code-point locators), collections, tags, progress, reading/audio checkpoints, stable UUIDs, deletion markers, recovery snapshots and retained operations. Theme, audio language and pending shared links are included. Other previously used workspaces must be opened and exported separately. Secure credentials, OS permissions, installed speech voices, native transient microphone buffers and unsaved editor text are not portable workspace data.

Import validates the selected ZIP, then asks before opening it as a separate workspace. It does not merge records or overwrite the previous workspace. Settings can reopen any workspace retained by this flow. Cancelling selection/confirmation changes no workspace; malformed archives fail before activation. A failed database restore rolls back its transaction. Previous databases remain at their existing paths. Sharing and article downloads continue to follow the existing source-site-only rules.

## Data contract and implementation

`reading-workspace-local-v2` has `workspace.json` with `tables` (records, identities, metadata and outbox), `files` (filename-to-SHA-256 map), installation `preferences`, and `pending_shares`. Each original remains at `files/<document-id>.bin`; readable entity arrays are provided for inspection. A single SQLite transaction snapshots records and original bytes consistently. UUIDs and numeric relationship IDs are copied without remapping, as each import has its own database. Search indexes are rebuilt using existing deletion visibility rules. Restored mode is always local; retained legacy metadata cannot enable transport.

Export reads existing original BLOBs in bounded SQLite slices so the full original does not have to fit in an Android cursor window. The ZIP round-trip test covers a 3 MiB original. The archive still holds originals in memory and keeps its existing format and size limit.

`LocalBackup` also reads v1 ZIPs. Their files and entity records are restored, but UUID identities, settings, tombstones and recovery data omitted by that older exporter cannot be recovered. New UUIDs are assigned only where the archive has none.

Archives are bounded to 256 MiB compressed and declared expanded size and 100,000 entries. Central-directory preflight rejects duplicate names, oversized entries and symlinks; only workspace.json and integer-named files are allowed. CRC, original SHA-256, table columns, record IDs and file presence are checked. No archive path is extracted to the filesystem. Restore requires an empty destination and uses a transaction; constraint failures roll back all imported rows/files. The new database is selected via the existing secure `active_database` pointer only after successful restore. Previous workspace paths are retained in `local_workspace_history`; no new HTTP contract or database schema is needed.

Android ZIP export uses the existing system document save bridge with application/zip. Other platforms use FilePicker. Picker/storage failures are reported by the existing workspace error UI. Import restores theme/audio choices after activation, while the previous workspace retains its choices for switching back. Pending shares merge without deleting existing queued links.

## Validation and limitations

SQLite regression tests cover exact raw-table/original round trips, UUIDs, code-point locators, checkpoints, deleted-note search exclusion, rollback, occupied-target refusal, old v1 backups, malformed/path-traversal/missing-file/checksum rejection, and forcing restored mode to local. Widget tests cover settings actions and absence of account/service/sync wording; method-channel tests cover intact ZIP save bytes and MIME type. Existing tests continue to check blocked backend transport. On 2026-10-28, all 206 mobile tests passed, Flutter analysis reported no issues, the Android debug APK compiled successfully and diff whitespace checks passed. These checks do not establish native device acceptance.

Exports are readable ZIP files and are not password encrypted. Keep them somewhere appropriate for their contents. Generation and validation run in memory and can take time for large workspaces; larger workspaces are not supported by this format implementation. Backups contain saved state at snapshot time; in-progress extraction completed afterward needs a new export. Multiple old workspaces are kept separately, never automatically combined. A process interruption before activation can leave an unused imported database; existing data remains intact. Device file-picker cancellation/save/reopen behavior and signed Android/iOS acceptance need device verification. This implementation makes no secure-erasure, OS egress or zero-access encryption claim.
