# 026 — Complete local backups and isolated restore

Date: 2026-10-28

The app exposes local storage and backup actions only. Remove the obsolete pending synchronization screen while keeping legacy storage compatibility code and its transport guards, so upgrades retain previous originals, annotations, operations and recovery snapshots.

Use a versioned ZIP containing all durable workspace tables, original bytes with SHA-256 hashes, installation preferences and pending shared links. Capture tables/files in one transaction. Keep a readable entity projection and support the old v1 export as a partial legacy restore.

Restore into a fresh UUID-named database rather than merging integer IDs or replacing an existing database. This preserves all original IDs, relationships, Unicode locators and stable UUIDs while keeping the previous workspace available. Validate before activation, restore transactionally, rebuild derived search, force local mode, then change the existing active-database pointer. Retain previous paths for reopening through Settings.

Tradeoffs: archives are readable, processing is in memory, and compressed/declared expanded size is limited to 256 MiB. Each workspace is exported separately. Older exports lack some recovery data and UUIDs. Interrupted activation may leave an orphan imported database; never delete the previous workspace to clean it up. Native provider acceptance remains a device test.

See [local backup](../features/local-backup.md) for contracts, validation and limitations.
