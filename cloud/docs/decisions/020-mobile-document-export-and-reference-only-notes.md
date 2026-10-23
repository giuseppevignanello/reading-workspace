# 020 — Local document exports and reference-only notes

Date: 2026-10-22

Keep source notes and explicit highlights independent. A note retains its source quotation/locator and gutter marker but no longer colors the text; this supersedes the range-coloring behavior in decision 015 without migrating any record. Whole-passage fallback references remain valid without painting an entire page.

Export is a read-only projection of the active mobile workspace, separate from lossless ZIP recovery. Every source/note/writing document gets PDF, Word-compatible RTF under a clearly labelled DOC option, TXT and MD output. Separate numbered references from authored content and notes. Include explicit highlight-only records for source exports when references are enabled. Resolve shared notes through their current identity with historical fallback; preserve every original, note and locator during success, failure or cancellation.

Use the Dart PDF library and an OFL font bundled with the application so export needs no account, backend, model, telemetry or runtime download. DOC is explicitly RTF compatibility output, not a claim of binary Word/DOCX support. Native save destinations, Word readers and PDF glyph coverage remain acceptance/format limitations. No cloud authorization or migration change is involved.
