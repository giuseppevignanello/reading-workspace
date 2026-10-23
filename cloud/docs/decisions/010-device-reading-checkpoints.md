# 010 — Automatic device reading checkpoints

Date: 2026-10-16

The extracted reader tracked the visible passage but only persisted an explicit Resume here bookmark. Reopening after normal reading therefore returned to the beginning or an older bookmark. Add automatic device resume while preserving explicit versioned progress/completion and keeping scroll handling free of network work.

Store `{passage_id,fraction}` in SQLite metadata keyed by stable document UUID. That identity remains stable through acknowledged migration even when integer document IDs change. Keep this device preference separate from reading_progress, dirty snapshots and the legacy operation outbox. Anonymous local mode requires no account or transport; subscribed/expired reading can use the same device checkpoint without mutating cloud progress or completion status.

Throttle local writes to 600 ms while scrolling, serialize them, and flush on lifecycle inactivity/reader disposal. Retain failed latest positions for retry and surface an error in the reader. Never restore a failed older write over a newer queued checkpoint. Restore explicit note targets first, then a valid device checkpoint, then the existing manual/synced bookmark. Disable automatic capture until initial restoration finishes. For long passages store the fraction clipped above the viewport, jump to the indexed passage, lay it out, then scroll by that fraction of its current height.

This adds no schema or API fields and changes no source bytes, text, content hash or annotation locator. Existing bookmark/complete operations keep their synchronization/version behavior. Device checkpoints are not cloud-synchronized or exported as reading_progress. Relative height is approximate after layout changes. Original PDF viewer coordinates are outside scope. Sudden termination can lose the last unsaved interval; native lifecycle acceptance remains a release check.

Widget tests cover restore and lifecycle behavior; file-backed SQLite reopen and acknowledged migration tests cover durability and stable identity. Controller tests cover coalescing, write ordering and failure retry.
