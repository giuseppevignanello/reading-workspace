# 011 — Shared note identity and explicit independent duplicates

Date: 2026-10-16

Supersedes decision 004's copy-only writing-document entries. Source-notebook Edit incorrectly reused the document editor, including a title field. Notes must instead edit only their content, and each note must be shared across all attached documents. A document-specific variation requires a new independent note.

Give every non-draft note an immutable UUID `metadata_json.note_key`. Retain the existing references array, adding that key to each attachment. Render the canonical note body separately from authored document prose. Keep `note_body` and source quotation/hash/locator as recovery/provenance snapshots, not the live content. New attachments no longer insert note/quotation text into draft.body. This avoids replacing arbitrary edited article text or racing updates to every attached document on each source-note edit.

Duplicate creates a new note/key with the same content/provenance. An optional destination/version/reference index atomically replaces only one attachment. Keep source and destination ownership, subscription boundaries, versions and local durability. UUID keys need no nested integer relationship remapping and survive full snapshot acknowledgement.

For existing copies, infer identity only when the stored body/provenance identifies one source note. Adopt before editing/cloning that source. Keep original body and reference snapshots; suppress only exact historical auto-appended blocks in presentation. Preserve the prior raw draft body in legacy_body on explicit authored-text saves. Do not rewrite arbitrary user prose or infer ambiguous identities. Label unresolved/deleted attachments as historical, with their retained snapshot. Old clients must upgrade to render the live graph.

Client tests verify content-only editing, global shared rendering and independent per-document duplication. Domain/API tests verify provenance, stale versions, ownership/subscription denial, migration identity and legacy preservation. Source text, files, locators and migration acknowledgement rules stay unchanged. Cross-device visibility uses existing sync/refresh, not new real-time push behavior.


Refinement — compact references (2026-10-16): keep source quotations on the canonical source note and stop duplicating quoted_text in new destination attachments. Note/body displays and editors show only a See reference control until the user explicitly reveals provenance or follows the source anchor. Preserve all existing quotation snapshots and raw text; do not turn a presentation cleanup into destructive migration. Source titles, safe original URLs, stable note UUIDs and passage locators remain available when a canonical note is missing.
