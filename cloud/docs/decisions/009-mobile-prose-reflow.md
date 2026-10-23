# 009 — Reflow mobile prose without rewriting source locators

Date: 2026-10-16

PDF page extraction and hard-wrapped TXT retain physical line endings, which the selectable mobile reader previously displayed literally. Discretionary soft hyphens can also appear as unwanted glyphs. Repair the reading presentation for existing as well as newly imported sources, without re-extracting or changing original passage text/hashes.

Use a transient ReaderText view for each built passage. Reflow PDF/TXT prose line endings, preserve blank-line paragraph boundaries and literal pre/code line endings, remove soft hyphens, and join letter-to-letter hyphenated physical divisions. Preserve normal in-line hyphens and dashes. Do not guess replacement glyphs or rewrite unknown characters.

Maintain source code-point start/end mappings for each displayed UTF-16 code unit. A selection maps to the original span from the first selected retained character through the last, retaining removed characters inside that span. Use the original quotation for all annotation creation and matching; copying uses display text. Existing source data, API contracts, authorization, export/migration snapshots and stored annotations remain unchanged. The original PDF viewer remains unchanged, and web can adopt an equivalent mapped view separately.

Prose inference from page text cannot perfectly recover paragraphs or distinguish line-end compound hyphens. Explicit passage boundaries and unknown glyphs remain authoritative. Tests cover display rules, Unicode mapping and saving raw provenance from a displayed selection without transport. Native/device visual acceptance and diagnosis of PDF font mapping issues require the affected original and device checks.


Refinement — PDFium division markers (2026-10-16): the installed native pdfrx_engine adapter reads FPDFText_GetUnicode. PDFium marks generated line-division hyphens with Unicode U+0002 and can omit the original newline. Explicit PDF-prose rendering therefore drops that known control marker and rejoins the continuation without requiring a surviving visible hyphen/newline. This does not generalize to deleting unknown font/replacement glyphs or literal brackets, and remains display-only with source offset mapping. Regression coverage includes the user's reported `Etiopi[]ans` appearance, represented with PDFium's U+0002 marker, and preserves original source text.
