# 004 — Source notebooks and writing drafts

Date: 2026-10-15

The copy-only entry behavior below is superseded by [decision 011](011-shared-note-attachments.md): notes now have shared UUID identities and explicit independent duplication. Historical snapshots and authored text remain preserved.

The requested workflow starts notes at source passages, automatically collects them by source, and reuses them while writing an article. New standalone note creation and Inbox navigation are removed from both clients; existing data remains accessible.

A source notebook is a derived view of notes with the same `document_id`. It is not a second mutable copy of those notes. Writing drafts reuse the notes record with `metadata_json.kind = draft`, a title and editable body. This avoids changing document extraction/file semantics and the stable migration entity set. Empty drafts are valid.

A passage note stores a verified quotation and source reference snapshot. Adding it to a draft copies readable text and preserves another reference snapshot outside that text. Snapshots contain source hash, passage locator, quotation, title and URL; they do not embed platform-specific numeric relationships. Draft edits therefore cannot erase provenance accidentally, and UUID migration can preserve the same snapshots unchanged. This is a copy operation, not a live dependency on source-note text.

Mobile highlight removal retains an inactive record in metadata because snapshot migration must preserve linked annotations and communicate removal to cloud clients. Read/search surfaces exclude inactive highlights; sync/export retain them. Existing web deletion remains supported. Selection toggling removes every exact duplicate and leaves overlaps independent.

Keep legacy note API/replay compatibility and existing standalone content. Do not fabricate passage metadata for older annotations. Keep active-subscription/ownership checks and version conflicts for cloud writes, anonymous local operation and full migration acknowledgement. Plain text editing is the current scope; rich text and bibliography management remain future work.
