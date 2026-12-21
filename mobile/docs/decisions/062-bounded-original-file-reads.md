# Decision 062 — Bounded reads of SQLite originals

Keep the existing `files(document_id, bytes)` storage. Android can store a larger
original than it can return in one CursorWindow row. Read its length and fetch
slices of up to 512 KiB with `substr` in the same transaction. The local reader,
export, migration snapshot and upload share this read path. It works with
existing files and keeps their IDs, contents, checksums and data format.

Use the caller's transaction for snapshots and ZIP export to keep originals
consistent with their records. These operations still assemble each full
original in memory. Regression tests cover the backup round trip and Premium
activation with an original over 3 MiB. Signed upgrade acceptance requires the
existing app's signing identity and physical-device verification.
