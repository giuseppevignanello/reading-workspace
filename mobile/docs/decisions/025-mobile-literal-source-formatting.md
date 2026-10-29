# 025 — Preserve source whitespace in the mobile reader

Date: 2026-10-28

The reader must retain a source's line breaks, repeated spaces and indentation. Automatic prose reflow from ADR 009 loses intentional structure in poems, lists and formatted text, and TXT extraction previously trimmed paragraph edges and discarded blank-line separators.

Use literal `ReaderText` views in both reader modes. Retain the existing suppression of PDFium U+0002 control markers, but preserve all adjacent line endings and spaces. Keep the source-code-point to display-UTF-16 mapping for notes, highlights, speech and search; retained characters and whitespace map back to exact source quotations. Preserve the surviving edges when explicit repeated-margin omission is enabled. Page fragments cover the display text contiguously, without trimming trailing newlines. Legacy reflow remains an explicit helper capability, unused by the reader.

For new TXT imports, keep blank-line separators with the preceding paragraph and retain all edge whitespace; concatenation reproduces the decoded original. Store that exact decoded string in `extracted_text`; keep the established passage-based content hash. Preserve explicit HTML/EPUB line breaks and preformatted blocks while respecting ordinary HTML whitespace collapsing. Do not re-extract existing sources: doing so would invalidate durable paragraph IDs, hashes and annotation offsets. Existing originals, UUIDs, annotations and recovery data remain unchanged. No schema, API, transport or subscription changes.

The reader still wraps to the viewport and applies its typography and passage spacing. Extracted text cannot reproduce original CSS, PDF coordinates or whitespace discarded by prior imports. PDF fidelity remains available in the original viewer. Tests cover whitespace through import/SQLite/original download and annotation creation, both reader modes, Unicode locators, search, and contiguous pagination; native-device layout and gestures require separate acceptance.
