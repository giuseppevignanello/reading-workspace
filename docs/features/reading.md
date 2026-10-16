# Readers and progress

## User behavior

Free mobile stores and processes this feature locally without an account or backend call. Cloud/web access requires an active subscription; see [local-first](local-first.md), [subscriptions](subscriptions.md) and [migration](local-cloud-migration.md). Local export includes originals and annotations; cancellation never deletes device content.

Read extracted passages with distinct title, section heading and subheading sizes, comfortable paragraph spacing, quotations, source links, adjustable size, and light/paper/dark web themes. Heading sizes follow the text-size setting on both platforms. Native reading uses a centered, bounded reading column with responsive margins and source/author metadata when available. Web headings preserve the source hierarchy beneath the document title, and list passages have visible bullets.

PDF uses browser native PDF viewing on web and pdfrx on mobile, preserving original page typography and figures. Web gives PDFs a wider preview with a fit-width hint and a full-window original link; browser support for the hint varies. Mobile previews use 80% of the viewport height and offer a full-screen PDF route using the already loaded original bytes. A separate “Extracted text” introduction explains formatting limitations; extracted page passages show page labels when present. Web preserves extracted line breaks and whitespace. Bookmark a passage or mark complete; progress synchronizes.

## Contracts and implementation

`Reader` in web App, Flutter `SourceReader`, `reading_progress`; platform-independent passage/page IDs and normalized progress. Optimistic version conflicts prevent a device silently replacing newer progress.

These presentation changes do not modify APIs, original files, extraction, stored text, content hashes, passage IDs, or Unicode selection offsets. Existing annotations and bookmarks retain their locators. PDF headings are shown faithfully in the original viewer; plain page-text extraction does not contain reliable title/subtitle semantics, so the reader does not guess or rewrite them. Native heading text is exposed as an accessibility header; web uses h1 for the document title and h2–h6 for source headings.

Detailed payloads and errors: [API reference](../api.md). Shared decisions: [architecture](../architecture.md).

## Validation

Progress-version API test; source-reader browser verification; Flutter analyzer; local cache/Unicode tests. Web reader regression covers heading hierarchy, PDF original link/fit-width hint, page labels, and exact passage text/locators; existing highlight and note tests cover Unicode selection and source references. The mobile reader widget regression checks distinct heading sizes, text-size adjustment, narrow-screen layout, exact Unicode text, and no backend transport. For this change, the web build/lint and 11 web tests passed; Flutter analysis and all 25 mobile tests passed. Native PDF rendering and the full-screen viewer still require manual device verification.

## Limitations and future changes

Native PDF visual rendering, device resume, sharing, and OS scheduling need platform testing. Progress bookmarks remain explicit passage actions; mobile automatically saves a separate device resume checkpoint as described below. Original PDF coordinate annotations and original-viewer resume remain future improvements. EPUB passages are supported; OCR is not available. Extracted PDF text may lose multi-column order and typography; mobile prose reflow is described below. Text-size/theme controls affect the extracted reader, not the embedded original PDF. Browser PDF support and native layout still need device acceptance testing.

When extending this feature, preserve ownership, source provenance, and durable retry/conflict behavior; update this document and the relevant tests with the new contract.

## Note position navigation — 2026-10-16

A compact position slider follows the current extracted passage while scrolling. Numbered note checkpoints jump back to annotated passages without opening the editor or changing annotations. The floating note button then offers the existing notes and a new note at that location. This navigation is separate from the saved bookmark/complete progress contract: moving the slider does not send synchronized progress writes or overwrite an explicit bookmark. Mobile now records a separate device resume checkpoint. Source notebooks remain available from Documents and from the editor.

Positions derive from existing passage IDs in `metadata_json.source_reference.locator_json`; no schema, API, migration or source-text changes are introduced. Multiple notes in one passage share a checkpoint. Legacy notes without a locator remain in the notebook. PDF checkpoints navigate extracted text, not coordinates/pages in the native original viewer. Flutter uses an indexed, lazy reading list so distant checkpoints can be reached without laying out the whole document; see the mobile scrolling update below. Web position controls use keyboard-accessible range/buttons; the drawer supports Escape and reduced-motion preferences. Flutter uses the native end drawer and safe-area/keyboard insets.

Validation includes web checkpoint and source-note regression tests, Flutter reader widget tests, analyzer/build/lint, and existing domain/authorization suites. Real Android/iOS gesture and keyboard acceptance is still required.

Reader/source-notebook note bodies now render the [supported note formatting](annotations.md). This affects note bodies only; stored extracted passages and source quotations remain literal and retain their exact annotation offsets; the mobile display reflow below maps selections back to that stored text.

The note FAB now starts a blank new note after a saved note; unfinished buffers belong to their own anchor. Source notebooks omit quotations and provide per-note Go to passage actions. Explicit note targets override the saved bookmark when opening the reader; navigation remains independent from synchronized progress; mobile device resume is described below. Visual note editors and new-document destinations are described in [annotations](annotations.md).


## Mobile text scrolling — 2026-10-16

The extracted mobile reader builds passages near the viewport instead of creating a selectable text widget for every passage on opening. Normal scrolling tracks the first visible passage; only the position slider and contextual note button listen to position changes. Note checkpoints, the position slider, saved bookmarks, notebook targets and AI citations jump directly to indexed passages, including passages that have never been built. Explicit note targets continue to take precedence over saved bookmarks. Jumps are immediate, avoiding animation through distant content.

Implementation uses `scrollable_positioned_list` 0.3.8 with an introductory item, variable-height passage items and a trailing notes/actions item. Passage indices are cached when document data loads; checkpoint indices are computed outside the position listener. This replaces full-document render-box scans and reader rebuilds during scrolling. See [decision 008](../decisions/008-lazy-mobile-reader.md).

API/data contracts remain unchanged: exact extracted strings, passage IDs, code-point selection offsets, originals, highlights, annotation references and progress versions retain their existing values. Navigation does not save synchronized progress, sync, call AI or issue backend/telemetry requests in anonymous local mode. The later automatic checkpoint update saves device resume metadata only. Explicit Resume here/Mark complete actions retain their existing progress contract.

Validation: widget regressions use 1,500 variable-height passages to assert fewer than 30 mounted selectable passage widgets, stable reader-body widget identity across scroll position changes, distant checkpoint and slider jumps, and zero backend requests. Separate 1,000-passage regressions cover saved bookmark restoration and explicit note-target precedence. Existing reader tests cover Unicode note anchors, editing and heading size changes. Flutter analysis completed with no issues and all 49 mobile tests passed after this update; `git diff --check` also passed. These structural checks do not measure frame times on a phone.

Limitations: one unusually large passage is still laid out as one selectable text item; extraction is not split or rewritten. The trailing source-notes section is built as a group when reached. Original PDF rendering is unchanged. Profile/release testing on Android/iOS devices with representative large documents is still required to verify actual scrolling smoothness, memory, selection gestures and PDF behavior; no FPS or platform acceptance claim is made.


## Mobile prose reflow and discretionary hyphens — 2026-10-16

Mobile extracted PDF and TXT prose now wraps to the reading column, instead of reproducing each physical source line. Single physical line breaks become spaces; blank-line paragraph boundaries remain. Letter-to-letter word divisions using an ASCII hyphen or U+2010 at a physical line ending are joined. U+00AD soft hyphens are hidden in extracted passages for all source types. In-line compound hyphens, nonbreaking hyphens and dashes remain. `pre`/`code` passage types retain their physical line endings. Original PDF viewing is unchanged; existing imports benefit immediately without re-importing.

`ReaderText` supplies a transient display string and maps its UTF-16 selection ranges back to exclusive Unicode code-point ranges in the exact stored passage. New passage notes, selection-based FAB notes, highlight creation and exact-range highlight toggles all use the original quotation and mapped offsets, including any original line ending/soft hyphen within the selection. Standard copy uses the readable display string. No API/schema, extraction, content hash, original file, passage ID, annotation or migration snapshot is rewritten. Web currently retains its existing literal rendering. See [decision 009](../decisions/009-mobile-prose-reflow.md).

Validation covers CRLF/LF, blank lines, Unicode separators, soft and line-ending hyphens, retained compound hyphens/dashes/brackets/replacement glyphs, emoji before/inside selections, ranges crossing removed characters, and exact original quotation/offset mapping. A reader widget test creates a note from a reflowed selection and checks the saved raw quotation and locator, unchanged passage and zero backend calls. Flutter analysis passed with no issues, all 55 mobile tests passed, and `git diff --check` passed. Long-document scrolling regressions remain applicable.

Limitations: PDF text without paragraph metadata cannot distinguish every intended break, table row, poem or list from a physical wrap. Genuine compound words divided at a physical line end can be ambiguous; this heuristic may join them. Separate passages/pages are not merged. Unknown/replacement/private font glyphs and literal `[]` are not guessed or deleted; the affected original is needed to diagnose extractor/font issues. Note provenance is collapsed behind See reference and reveals exact source text only on request; highlight quotation previews retain exact source text. Native PDF glyph rendering and actual device typography/selection remain manual checks.


## Automatic mobile reading checkpoint — 2026-10-16

Reading extracted text now saves an automatic device checkpoint while scrolling. Reopening restores the last visible passage and the relative position within that passage, including long PDF page-text passages. Writes are coalesced every 600 ms during movement and flushed when leaving the reader or when the app becomes inactive/backgrounded. Checkpoint failures display a reader error and retain the latest pending position for retry. Saving does not rebuild the reading body or call any backend, AI or telemetry service.

Restore order is an existing explicit note target, a valid device checkpoint, then the existing synchronized/manual bookmark. Missing passage IDs are skipped; if none remains valid, the text opens at the start. Initial layout/restoration is excluded from automatic saving until restoration completes, preventing an existing checkpoint being overwritten by a transient first-passage layout. Future reading records a new device checkpoint. Explicit Resume here/Mark complete still use the existing versioned progress contract; automatic checkpoints do not overwrite those records or change completion status.

Implementation: `ReadingCheckpoint` throttles and serializes writes; `LocalStore.readerPosition/saveReaderPosition` store `{passage_id,fraction}` in SQLite metadata under `reader_position:<document UUID>`. `fraction` is the clamped fraction of the passage above the viewport, recomputed against laid-out item height on restoration. UUID keys survive acknowledged local-to-cloud document integer-ID remapping. Malformed metadata is ignored and numeric fractions are bounded. No database schema, passage text, original file, annotation locator or cloud API contract changes. Device checkpoints stay in the active local/account database and are not uploaded or included in portable cloud progress. The existing synchronized bookmark remains a fallback on another device.

Validation covers automatic scroll save/reopen within a long passage, initial-layout suppression, background and reader-exit flush, explicit-note priority, stale checkpoint fallback, throttling during continuous scrolling, serialized slow writes and failure retry without overwriting newer checkpoints. Real SQLite tests close/reopen a file-backed database and verify checkpoint durability without changes to sources, synchronized progress, dirty state or outbox. The acknowledged file-migration regression verifies the checkpoint remains accessible under the mapped document ID. Flutter analysis passed with no issues, all 60 mobile tests passed, and `git diff --check` passed.

Limitations: extracted-text resume only; embedded/full-screen original PDF page/zoom resume is not included. The relative vertical position may shift after font, viewport or content changes. Sudden process termination can lose the last coalescing interval or an in-flight disk write; OS lifecycle callbacks are best effort. Native-device/release acceptance remains required. Automatic checkpoints do not synchronize across devices.


Reader note drawers now use the compact [See reference](annotations.md) control instead of automatically showing the anchored quotation. This is a presentation change only: selection validation, raw source quotations, code-point offsets, note identity and checkpoint behavior remain unchanged. Revealing a local reference does not trigger transport or mutate content; following Go to passage navigates the existing passage ID. Native reference-dialog/source-navigation widget coverage supplements the existing reader regressions.


## Additional physical word-division encodings — 2026-10-16

The mobile prose display now recognizes ASCII hyphen, U+2010 hyphen, U+2011 nonbreaking hyphen, U+FE63 small hyphen-minus and U+FF0D fullwidth hyphen-minus when used between letters across one physical line break. These division markers and adjacent spacing are omitted, joining the word. U+00AD discretionary soft hyphens remain hidden. CR/LF/CRLF, NEL (U+0085) and Unicode line separator (U+2028) are supported, including nonbreaking, typographic and zero-width spaces around the break and a combining mark before the division. Paragraph boundaries, inline real hyphens, dashes, digits and literal brackets remain distinct; no arbitrary replacement/font glyph is silently deleted.

This extends the existing ReaderText display-to-source mapping; originals, passage strings/hashes, Unicode annotation offsets, bookmarks, API/migration contracts and local/network boundaries remain unchanged. Regression coverage exercises all six division markers across five physical line endings, combining accents, emoji and exact original selection recovery. Paragraph breaks and true punctuation are separately retained. A square/`[]` alone does not identify the underlying character: if it persists outside these recognized patterns, a copied affected word or original document is needed to diagnose it. Flutter analysis passed with no issues, all 67 mobile tests passed, and `git diff --check` passed. This change has not established that the user's remaining square is one of these variants or verified its appearance on a native device.


## PDFium's synthetic division marker — 2026-10-16

PDF prose now ignores the synthetic U+0002 hyphen marker exposed by the installed pdfrx_engine native adapter's `FPDFText_GetUnicode` extraction path. PDFium assigns that Unicode value to its `kHyphen` line-division character, so it can remain inside a word after the physical line break has already been suppressed. Treating only visible hyphens followed by a newline did not cover that path. See [PDFium's implementation](https://pdfium.googlesource.com/pdfium/+/refs/heads/main/core/fpdftext/cpdf_textpage.cpp) and the installed `pdfrx_engine` native adapter. This provides a matching engine mechanism for the reported square in `Etiopi[]ans`; the supplied example was a textual description, not a direct inspection of the original PDF's code points.

`ReaderText(pdf: true, reflow: true)` drops U+0002 and joins its continuation without inserting a space, including optional physical breaks/invisible spacing. The reported phrase reads `has helped convince the world that Etiopians' natural state was starvation`. This is restricted to extracted PDF prose. Literal brackets/squares, replacement glyphs, ordinary compound hyphens, non-PDF content and pre/code passages retain their existing handling. The original PDF viewer is unchanged.

No source file, stored passage, content hash, code-point locator, annotation or migration payload is rewritten. Mapped selections crossing the hidden marker still quote the exact original source substring with its control character. Existing imports benefit immediately in the updated reader; no destructive re-import is needed. Unit regressions cover the reported phrase with U+0002 alone, line breaks and invisible spacing, ordinary visible line-ending hyphens, emoji/range mapping and non-PDF preservation. A PDF-reader widget regression verifies the reported phrase, unchanged stored text and zero backend transport. Flutter analysis passed with no issues, all 70 mobile tests passed, and `git diff --check` passed. Actual device rendering and the original affected PDF remain outside this test evidence.
