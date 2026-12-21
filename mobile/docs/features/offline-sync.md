# Premium synchronization

Free mobile opens immediately in anonymous SQLite mode. Premium users explicitly connect an existing web account. Sync starts after entitlement verification and activation follows [complete snapshot acknowledgement](local-cloud-migration.md). **Sync now** reconciles changes while the app is in the foreground. Foreground resume also attempts sync during a connected session. Tokens stay in memory, so a cold launch opens locally and requires explicit Premium sign-in again. Disconnecting or losing entitlement retains local data and stops transfers. There is no background delivery.

Mobile synchronizes sources, notes, highlights, collections, tags and reading progress through `/api/v1`. The current mobile reading checkpoint is included when syncing. **Save cloud position** on web publishes a bookmark for mobile; unsaved browser scroll is local to that browser. Originals up to 100 MiB can be uploaded by mobile; browser uploads keep their separate 20 MiB limit. Web originals are downloaded on demand to the mobile file cache. Original files already cached remain available locally.

Existing originals larger than an Android SQLite cursor window are read in 512 KiB slices when preparing the snapshot and uploading it. Their bytes, sizes and hashes retain the same contract. This applies to files saved before the update and requires no database migration. The full original is still held in memory during upload.

The device retains its record IDs and stable UUIDs. The versioned snapshot push uses SHA-256 receipts and rejects stale dirty records. Pull uses `GET /sync?after_id&since&until`. It applies all returned pages plus the cursor in one SQLite transaction. One local workspace is bound to the first activated account and origin, avoiding accidental uploads to another account. Additional accounts require a separate workspace.

Concurrent edits that conflict are retained locally and reported for review. There is no automatic conflict merge. Existing limits include 20,000 snapshot entries and bounded extracted text. A very large first transfer can require multiple foreground attempts under rate limits. Tests exercise explicit entitlement checks, interrupted upload recovery, exact originals, Unicode locators, local IDs and remote note edits. Signed-device upgrades and commercial store acceptance remain separate checks.

## iOS Workmanager compile compatibility — 2026-11-13

The retained native Workmanager registration passes its 900-second interval as
`NSNumber(value: 15 * 60)`, matching the plugin's `NSNumber?` parameter. Passing
the arithmetic expression directly produces an `Int` and fails Swift compilation.
Startup still cancels retained tasks and the Dart background callback remains a
no-op. No sync, network behavior, API/data contract, identifier or stored content
changes. Validation and signed-build limitations are recorded in
[testing](../testing.md#ios-workmanager-compile-compatibility--2026-11-13).
