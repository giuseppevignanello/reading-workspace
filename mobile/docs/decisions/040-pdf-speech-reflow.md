# 040 — Reflow PDF text only for local narration

Date: 2026-11-02. Status: accepted.

PDF extraction retains physical lines. Literal visual rendering intentionally
preserves them, but feeding those lines directly to the sentence splitter creates
utterance boundaries in the middle of prose. Normalizing stored passages would
invalidate existing source quotations and locators.

Use the existing `ReaderText` reflow/source mapping only for PDF narration,
selected by `SourceReader.passageDisplay(forSpeech: true)`. Preserve margin
filtering, paragraph breaks, sentence splitting and existing bounded chunks.
Both native and downloaded speech consume this view. Other source types and all
visual reader views retain their formatting. No schema, API or transport change
is necessary; saved PDFs gain the behavior without source updates or migration.

All speech ranges map back to unchanged source Unicode code points for selection,
highlights and saved audio positions. Originals, stable identities and annotations
remain untouched. Reflow joins physical lines and recognized division markers;
it cannot infer column order, verse structure or a genuine compound at a line end.
It does not merge pages, add OCR or guarantee audible device quality.

Validation covers line-separator variants, hyphenation/PDFium markers, hidden
margins, emoji and exact raw quotations, plus literal display versus PDF speech
in scrolling/page modes and unchanged other formats. See audio feature and testing
documents for executed checks and native-device limitations.
