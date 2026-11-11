# 041 — Local extracted-text alignment

Date: 2026-11-03

Extend the shared `ReaderAppearance` model/panel with four explicit alignments,
persisted as additive workspace metadata `reader_alignment` (`left`, `center`,
`right`, `justify`). Use left for missing/unknown values, preserving the existing
LTR presentation. Save through the existing serialized persistence and rollback
flow; local backups already retain metadata, so no database migration is needed.

Carry the same Flutter TextAlign into selectable text, reconstructed annotated
spans and all corresponding text painters. Give passage text the available width
excluding the annotation gutter so short right/center-aligned passages align
within the reader. Include alignment in page/guided layout signatures to remap
the existing approximate checkpoint and pause guided playback on layout changes.
Keep original PDF pages and centered one-word speed reading unchanged.

Alignment is display-only. Preserve source text, Unicode code-point locators,
UUIDs, originals, notes, progress and synchronization boundaries. Add no network
calls or dependencies. Tests verify persistence/defaults, source preservation,
all choices/modes, rich link spans, shared controls/preview, narrow-screen failed
saves and existing navigation/annotation behavior. Device typography and selection
remain manual acceptance checks.
