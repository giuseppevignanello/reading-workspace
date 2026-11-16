# Readers and progress

## Native selection and explicit highlight colors — 2026-11-16

Native text selection remains available while the header offers Copy, Highlight,
written note, dictated note and color icons. Selecting/releasing or choosing a
future color saves no highlight: Highlight requires an explicit click. On saved
ranges, a trash icon removes the intersected highlights and the palette changes
their color. The chosen color persists for future highlights across books/reopens.
This supersedes the November 14 shortcut behavior. See [contracts, implementation,
validation and limits](annotations.md#native-selection-explicit-highlights-and-persistent-colors--2026-11-16).


## Selection header shortcuts — 2026-11-14

Selecting extracted text temporarily replaces Export, Listen and Reading settings
with highlighter, written-note and microphone icons. The existing selection menu
remains available. Actions share the existing local annotation flows and exact
Unicode source references; no data/API contract changes. See [behavior,
implementation, validation and platform limits](annotations.md#selection-actions-in-the-reader-header--2026-11-14).


## Note text highlighting — 2026-11-03

Saved note ranges display yellow text backgrounds alongside their existing
tappable gutter icons in extracted scrolling, paged and guided readers. This
supersedes the October 22 reference-only presentation; existing notes gain the
mark without rewriting stored data. See [annotation behavior, contracts,
validation and limits](annotations.md#note-range-highlighting-restored--2026-11-03).

## PDF listening formatting — 2026-11-02

PDF audio now has a separate reflowed view: physical line wraps and line-end
hyphenation are joined for speech while scrolling/page readers retain literal
source formatting. Existing notes, source quotations, code-point bounds and
original files are unchanged. Existing saved PDFs benefit without reimport.
Implementation, validation and heuristic limits: [audio](audio.md#pdf-speech-line-reflow--2026-11-02)
and [decision 040](../decisions/040-pdf-speech-reflow.md).

## Text alignment — 2026-11-03

Behavior: **Text appearance → Text alignment**, shared by workspace Settings and
Reader settings, offers Left, Center, Right and Justified with a live preview.
Labels are localized in English, Italian, Catalan and Spanish. The choice applies
across books and survives workspace reopen. Left remains the default. Saving
uses the existing disabled-controls/error/rollback flow.

Contracts/implementation: additive local SQLite metadata `reader_alignment` accepts
`left|center|right|justify`; absent or unknown values fall back to `left`.
`ReaderAppearance` carries the choice into scrolling, paged and guided extracted
text, rich spans for links/highlights/search, annotation marker measurement,
search navigation and pagination/guided measurement. Text uses the full passage
width minus the existing annotation gutter. Alignment participates in layout
invalidation; guided playback pauses on layout changes. Backups already include
workspace metadata. No schema/API change, new dependency or transport is added;
original bytes, source strings/hashes, stable UUIDs, Unicode code-point locators,
notes and synchronized progress remain unchanged. See [decision 041](../decisions/041-mobile-text-alignment.md).

Validation: SQLite reopen/corrupt-value/preservation checks, all four alignments
reopening in all four modes with inline links and zero backend requests, preview
and live/shared settings, failed-save rollback at 320 pixels with enlarged text,
and existing pagination, guided reading, search and rendering regressions.

Limitations: original PDF pages keep their layout, and one-word speed reading
keeps its centered presentation. Justification follows Flutter paragraph layout,
without added hyphenation; short/last lines may remain unexpanded. Page boundaries
and approximate passage/fraction restoration follow existing reader behavior.
Native Android/iOS visual, selection and accessibility acceptance requires device
checks.

Verification: 50 targeted appearance/pagination/guided/search/rendering tests and
39 appearance/local-first/repository tests passed (appearance tests overlap).
Static analysis of the eight changed Dart source/test files and `git diff --check`
passed. Whole-project analysis reported unrelated errors in the separately changed
`test/audio_startup_test.dart` (SpeechVoice constructor arguments); full-project
analysis is therefore not claimed clean.

## Reader text appearance — 2026-10-28

Behavior: workspace Settings and Reader settings share persistent **Text appearance** controls: Book serif, bundled Noto Sans or Monospace; eight sizes from 14 to 34; and App theme, White, Paper, Sepia, Sage or Night backgrounds. A sample previews each saved choice. Typography, size, palette, reading modes and the settings header have descriptive icons; background chips show their selection, and Reader settings has an explicit close action. Choices apply across books and reopen with the current local workspace. App theme follows the installation's dark-theme switch; a fixed background is independent. Controls scroll on small screens and honor OS text scaling. Failed persistence keeps the saved choice and reports an inline error.

Contracts/implementation: `ReaderAppearance` reads additive SQLite metadata `reader_font`, `reader_background`, `reader_text_size`, validating enum names and allowed finite sizes. Defaults are serif, App theme and 19. `ReaderAppearancePanel` is reused by both settings entry points and updates the active reader after successful writes. Scrolling, page, speed and guided modes use the selected appearance; heading proportions remain. Existing local backups retain these metadata keys. Original PDF pages, source text, annotations, Unicode code-point locators, stable UUIDs, original bytes and synchronized progress are unchanged. There are no API/schema changes, new dependencies, remote fonts or backend/AI/billing/telemetry calls. See [decision 028](../decisions/028-mobile-reader-appearance.md).

Validation: regression tests cover SQLite persistence/reopen, corrupt and non-finite preferences, source preservation and clean sync state, all reading modes, shared controls, live font/background updates, failed-save rollback, 320-pixel screens with enlarged system text and at least 4.5:1 body contrast for every palette. Existing heading, pagination, annotation, source-selection, settings-navigation and authorization/transport regressions remain applicable. Verification: the complete mobile suite passed all 226 tests; `flutter analyze` reported no issues and `git diff --check` passed.

Limitations: serif/monospace use platform-installed faces (Georgia/Courier on Apple and system families elsewhere); metrics and fallback glyphs vary by OS. Noto Sans is bundled for offline use. Typography changes can move page boundaries; passage/fraction restoration remains approximate. Appearance changes affect extracted text rather than original PDF rendering. Real-device Android/iOS typography, font resolution, accessibility, selection and platform acceptance have not been verified by widget tests.


## Guided reading — 2026-10-28

Behavior: Reader settings adds **Guided reading** alongside scrolling, page turning and one-word speed reading. The full current extracted passage stays visible while the active **sentence** or visual **line** is marked in blue, distinct from saved yellow highlights. The reading viewport follows the active range. The reader offers play/pause, previous/next segment, a Sentences/Lines selector and a separate 100–1000 words/minute slider (default 300). Segment duration follows its word count, with a 200 ms minimum. Blank sections are skipped and playback pauses at the end. Opening/reopening always starts paused; backgrounding, manual scrolling/selection, note/search/position navigation, settings/export and listening pause the guide. Starting guided playback closes listening. Typography/viewport changes remeasure lines and pause at approximately the same position.

Contracts/implementation: local metadata adds `reader_mode=guided`, `reader_guided_unit=sentences|lines` and bounded `reader_guided_wpm`. Existing values and the separate speed-reader rate remain valid. `GuidedReader` measures only the current passage using existing reader typography and the annotation gutter, reuses the conservative sentence splitter and retains the existing passage/fraction device checkpoint. `ReaderAnnotations.focusRange` paints a temporary display range in light/dark blue; saved yellow highlights reappear as focus moves. Original files, source text/hashes, UUIDs, passage IDs, Unicode code-point annotation locators, notes/highlights, synchronized progress, APIs and database schema remain unchanged. All behavior is local, with no backend, AI, billing or telemetry. See [decision 029](../decisions/029-mobile-guided-reading.md).

Validation: unit/widget coverage checks Unicode source projection, sentence/decimal boundaries, actual wrapped-line widths and blank lines, blue/yellow overlap and restoration in both themes, word-count timing, passage transitions, completion, background pause, backward stepping, distant-position follow, layout changes, local preferences/checkpoints and unchanged notes/text with zero backend requests. Verification: the complete mobile suite passed all 228 tests, including nine guided-reader regressions; `flutter analyze --no-pub` reported no issues and `git diff --check` passed.

Limitations: extracted-text mode, not the original PDF page view or saved-media layout. Sentence boundaries are heuristic and long sentences may be split into bounded chunks by the existing splitter. Whitespace-based rate estimates are approximate for languages without spaces, and very short ranges use the minimum interval. A long sentence may extend below the viewport; manual scrolling pauses playback. Single exceptionally long passages still need text layout. Position transfer after rewrapping is approximate. Native-device comfort, accessibility, selection, timing and platform acceptance remain manual checks.

## Speed reading — 2026-10-28

Behavior: mobile Reader settings now offers Vertical scrolling, Page turning and Speed reading as mutually exclusive modes. Speed reading presents one word at a time with explicit play/pause, previous/next word and a 100–1000 words/minute slider (default 300). It skips whitespace-only passages and pauses slightly longer after sentence-ending punctuation. At the final word playback stops. Playback starts paused on entry/reopen, pauses in background and on navigation/settings/notes/listening, and does not restart automatically. Position controls, note checkpoints and search can target the current speed reader. Return to scrolling/pages for text selection, saved images, original PDF viewing or range annotation editing.

Contracts/implementation: local metadata `reader_mode` accepts additive `speed`; `reader_speed_wpm` persists the bounded rate. Missing/corrupt values safely default/clamp. `SpeedReader` lazily tokenizes the current passage using display-only whitespace boundaries and shares the existing passage/fraction device checkpoint, approximate mode transfer and explicit note-target precedence. Existing `ReaderText` margin filtering applies. Raw source text, Unicode code-point annotation locators, original files, UUIDs, passage hashes, notes/highlights, synchronized progress and API/schema contracts are unchanged. This introduces no transport, AI, billing or telemetry, and no dependency on the cloud project. See [decision 027](../decisions/027-mobile-speed-reading.md).

Validation: dedicated unit/widget regressions cover Unicode/literal offsets, punctuation timing, blank passages, end-of-document pause, stepping backward, lifecycle pause, persisted mode/rate/checkpoints, switching among modes, reopen and no backend requests. Verification: the complete mobile suite passed all 211 tests; `flutter analyze` reported no issues and `git diff --check` passed.

Limitations: this mode operates on available extracted text, with whitespace-delimited tokens; languages without spaces are not segmented into linguistic words. Display whitespace is represented by token timing rather than page layout; the stored source remains literal. Notes use the current passage context, and existing range annotations remain available in the other modes. Position transfer is approximate after layout changes. Screen-reader usability, long-token display, comfort, native timing/background behavior and Android/iOS acceptance need real-device checks. No claim of better reading comprehension or native acceptance is made.

## Preserve original text formatting — 2026-10-28

Both scrolling and page mode now show stored passage text literally: physical line endings, blank lines, repeated spaces, tabs and indentation remain. Automatic PDF/TXT prose reflow and discretionary-hyphen removal are disabled in the reader. The known PDFium U+0002 control marker remains hidden, without consuming adjacent whitespace or line breaks. Explicit repeated-header/footer hiding remains opt-in; filtering no longer trims the surviving passage margins. Pagination retains every source character in contiguous fragments, including line endings at page boundaries. Text still wraps to the available reading width and uses the chosen reader typography.

New UTF-8 TXT imports keep paragraph-sized lazy items with exact blank-line separators and untrimmed text. Joining their passage strings without added separators reconstructs the decoded file; `extracted_text` is that same decoded text. New HTML/EPUB extraction retains explicit `br` breaks, nonbreaking spaces and literal `pre` blocks; ordinary HTML whitespace follows its normal collapsing semantics. This supersedes the presentation rules in the older prose-reflow sections and [decision 009](../decisions/009-mobile-prose-reflow.md); see [decision 025](../decisions/025-mobile-literal-source-formatting.md).

Contracts: existing records are never re-extracted or rewritten. Passage IDs, hashes, stable UUIDs, originals, existing notes/highlights, Unicode code-point locators and checkpoints retain their values. Display selections and saved quotations use the original source mapping. New TXT passage hashes naturally reflect their newly preserved text; no API or SQLite schema changes. No backend, AI, billing, telemetry or additional source request is introduced.

Validation: regression coverage exercises LF/CRLF/CR TXT imports through SQLite, original-byte download, retained note quotations, literal text in PDF/TXT/EPUB readers in both modes, HTML breaks/preformatted blocks, contiguous multi-page fragments, Unicode selection, search, annotation navigation and long-document checkpoints. Verification: the complete mobile suite passed all 198 tests and `flutter analyze` reported no issues; `git diff --check` passed. Native-device typography, tab widths, selection and PDF acceptance remain separate checks.

Limitations: this preserves available text formatting, not original fonts, CSS, exact PDF coordinates, columns or page geometry. The original PDF viewer remains the faithful page view. Spaces/line breaks already discarded by earlier extraction cannot be recovered without a separate explicit re-import; existing originals and annotation-bearing passages are preserved. There is no automatic reconstruction or migration. Reader paragraph spacing and viewport wrapping still apply.

## Standalone mobile update — 2026-10-23

Current user behavior: this feature runs entirely in the mobile project without a backend, account, subscription, AI, billing or telemetry request. Article capture contacts only the original site. Cloud/account/upgrade descriptions in older sections below are historical future-integration contracts, not available actions.

Implementation/contracts: Flutter and SQLite retain the same original files, source representations, annotations, Markdown bodies, code-point locators, stable UUIDs, tombstones and local preferences. Old active/account databases reopen locally. `WorkspaceApi` has no request construction and always rejects transport; sync and old background deliveries are no-ops. The local immutable snapshot format remains available for recovery, while uploading/applying cloud acknowledgements is deferred. There is no dependency on a cloud checkout or parent fixture directory.

Validation: 178 local SQLite/widget tests and clean Flutter analysis cover the standalone app, including blocked transport with old active entitlements and preservation of existing notes/snapshots. Earlier dated platform/cloud verification below describes historical versions. Native signed builds, OS speech/share/network behavior and future API integration require separate acceptance. See [standalone architecture](../standalone.md).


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

## Mobile page-turning mode — 2026-10-16

The reader toolbar toggles directly between **Vertical scrolling** (the default) and **Page turning**. Page turning fits extracted text into screen-sized pages, packs short passages together and splits long passages across pages. Swipe right-to-left to advance and left-to-right to return, or use the labelled Previous/Next page buttons. A subtle perspective and edge shadow accompany the horizontal slide; reduced-motion settings omit this effect and make button navigation immediate. The current page number is shown. Font size, system text scaling, viewport changes and theme remain supported. Mode changes preserve the passage and approximately the position within it. The choice is saved locally for the active workspace database and restored on reopening.

In page mode, swipes cannot open the note drawer. **Only the floating note button opens notes**; selecting text still supports copying/highlight toggling, and the floating button uses that exact selection. Without a selection, a new note anchors to the first visible page fragment, rather than the beginning of a long stored passage. Existing notes remain accessible from the floating button and passage checkpoints. Switching back restores the scrolling reader and its drawer-opening gesture. Original PDF viewing, source metadata, explicit Resume here/Mark complete actions and the full source-notes/AI footer remain in vertical mode; this toggle changes the extracted reader only.

Implementation: `PagedReader` measures lines with Flutter `TextPainter` using the rendered width, text style, direction and system text scale. It materializes pages on demand with one-page lookahead, and `PageView.builder` mounts nearby pages. A fragment carries the original passage plus UTF-16 display start/end; shared selection actions add that start before using `ReaderText` to recover exact source code-point offsets and quotations. Page boundaries consume trailing line breaks visually without rewriting source text. Layout changes repaginate around the first visible fragment. Distant passage jumps measure intervening pages; there is no whole-document widget tree. A single unusually large passage is still measured as one text span.

API/data contracts: no backend endpoint, database schema, dependency, extraction, original file, content hash, passage ID, annotation, progress version or migration snapshot changes. Local SQLite metadata `reader_mode` stores `scroll` or `pages`. Device checkpoints retain `{passage_id,fraction}`: page mode uses the first visible fragment's display-character fraction within the passage; vertical mode uses the existing vertical fraction. These are approximate when crossing modes or changing typography. Explicit note targets still override device checkpoints and synchronized bookmarks. Mode/page changes do not write synchronized progress, enable sync or call backend/AI/telemetry services.

Validation: widget regressions cover mode persistence, edge swipe advancing the page without opening notes, button navigation, reopening at a later page, restored scrolling/drawer behavior, exact Unicode/reflowed selections from a later page saved through the FAB, complete text coverage across page fragments, multiple passages per page, distant jumps, font/system-scale changes and rotation. Tests also assert unchanged stored text and zero backend requests. Existing scrolling, checkpoint and authorization/domain regressions remain applicable. Native Android/iOS gestures, screen-reader behavior, typography and animation performance still require device acceptance. This is a horizontal slide with a small depth effect, not a physically curled page. Selection cannot span separate screen pages; extreme accessibility sizes may require vertical scrolling inside one page.

Verification result: all 72 mobile tests passed; after the final page-spacing adjustment, all 15 paging/reader tests passed again. Flutter analysis reported no issues and `git diff --check` passed. Normal-size page tests also verify zero vertical scroll extent. These results do not establish native-device acceptance.

## Global repeated-header and repeated-footer controls — 2026-10-16

Mobile **Settings → Reading settings**, also available from the reader's **Reading settings** toolbar button, now offers two independent switches: **Hide repeated headers** and **Hide repeated footers**. Both default off. The saved choice applies to every document in the active workspace database, in vertical and page-turning modes. Reader changes apply when the settings sheet closes and are used when opening other documents. Switch either option off to restore that margin's exact source text. Existing imports benefit without re-importing. The original PDF viewer remains faithful to the file; these controls affect extracted reading text, not PDF cropping or the reader's own Page labels.

Detection uses explicit integer `page` boundaries in the existing passage data, including pages split across multiple passages. It considers the first/last 15% of nonempty physical lines (at least one, at most two per edge), only on pages with at least three nonempty lines. Each candidate must be short (at most 140 UTF-16 units and 18 whitespace-separated words), occur on at least three distinct eligible pages, and appear on at least 60% of eligible pages. Separate odd/even evidence supports alternating running titles when at least six eligible pages exist. Whitespace/case and Arabic digit runs are normalized for matching; standalone Roman page numbers are recognized. Top and bottom evidence is independent. Unique footnotes, interior text, long references and pre/code passages are retained. Documents without explicit page boundaries, including current article/EPUB/TXT extraction, are left unchanged; other formats can use the same detector if their extractor supplies those boundaries. No page geometry, OCR or AI inference is used.

Implementation and contracts: `RepeatedPageMargins` derives transient source UTF-16 omission ranges. `ReaderText` filters those ranges before reflow and composes its display-to-source mapping back to the complete original passage. New notes/highlights still use exact original Unicode code-point offsets and quotations; selecting across a hidden interior span retains that span in source provenance. Page mode invalidates its display cache and repaginates when either preference changes. Existing stored annotations, originals, source passages/hashes, passage IDs, checkpoints, synchronized progress, backend APIs and migration payloads are unchanged. SQLite metadata keys `reader_hide_repeated_headers` and `reader_hide_repeated_footers` store `true`/`false`; absent/other values mean off. Preferences do not mark content dirty, create outbox operations or enable cloud access. They stay in the active local/account database and do not sync between workspaces/devices. Disabled filtering does not scan all page text. See [decision 013](../decisions/013-repeated-page-margins.md).

Validation covers independent switching/restoration, cross-document application, both reading modes, page-cache refresh, persistence through a real SQLite close/reopen without source/outbox changes, failed preference writes, distinct-page thresholds, alternating headers, changing page numbers, fragmented pages, Unicode line endings, retained unique footnotes/code/long references and exact Unicode annotation mapping after omission plus hyphen reflow. Reader tests save an actual note from filtered text and verify unchanged source text and zero backend requests. Existing subscription, local-only and migration tests remain applicable.

Limitations: this is a conservative text heuristic, not guaranteed header/footer recognition. It may miss changing chapter titles, multiline margins outside the small edge band, poorly ordered/missing line breaks, scanned PDFs, and very short documents/pages. Repeated short body text at a page edge can be mistaken for a running margin; the independent switches restore it. Unique footnotes are deliberately not blanket-deleted, and repeated footer references may be hidden when footer filtering is enabled. Original files and See reference retain complete source content. Reflow/pagination changes can move the approximate reading checkpoint within its passage. Native-device visual/gesture acceptance remains outstanding.

Verification result for the global margin controls: all 81 mobile tests passed, Flutter analysis reported no issues, and `git diff --check` passed. Native-device acceptance is not established by these checks.

## Mobile find in text — 2026-10-16

The reader toolbar offers **Find in text**. Enter a word or phrase to see a count and a scrollable list of occurrences with surrounding text. Tap a result to close search, jump to its matching line in vertical mode or its screen page in page-turning mode, and highlight the match in yellow. Empty queries show an entry hint; unmatched queries show an explicit empty state. Closing search without selecting a result keeps the current reading position.

Search runs entirely on-device over the current document's displayed extracted passages. It uses literal, case-insensitive substring matching, in passage/text order, with non-overlapping matches. Reflowed words and soft-hyphen removal follow `ReaderText`; hidden repeated margins are excluded. Matches do not cross passage boundaries. Original PDF-viewer search is outside this feature; PDF results navigate extracted text.

Implementation/data contracts: `reader_search.dart` holds transient passage IDs and UTF-16 display ranges with snippets. These ranges are never stored as annotation locators. Existing selection callbacks still map through `ReaderText.selection` to exact source Unicode code-point offsets. Vertical navigation combines the indexed passage jump with a measured text-line offset; page navigation uses the occurrence's display fraction. The yellow search mark is transient and does not create a saved highlight. No API/schema, original, stored passage, annotation, migration or synchronized-progress changes are introduced. Navigation may save the existing device reading checkpoint; search does not call the backend, AI, telemetry or enable cloud access. Changing margin preferences clears the transient match.

Validation: search unit coverage checks literal punctuation, case, repeated matches, blank/missing queries, emoji offsets and exact raw quotation mapping through reflow. Widget regressions search a distant, long passage and verify the matching text is onscreen in both reading modes, with unchanged source text, no annotations/progress writes and zero backend requests. Native Android/iOS keyboard, accessibility and device performance acceptance remain manual. Search scans the loaded extracted text synchronously; exceptionally large documents or very common queries can take longer, and all matching results are retained in memory while the sheet is open. Accent folding, stemming, OCR and cross-passage matching are not provided.

Verification result: Flutter analysis reported no issues, all 84 mobile tests passed (including the three new search regressions), and `git diff --check` passed. This does not establish native-device acceptance.

The mobile note drawer now follows the selected reader light/dark theme and opens from a larger 56 dp note button. Its top **All source notes** list is limited to the current/visible passages; selecting a preview loads the editor in update mode, while opening the button defaults to new-note mode. New notes omit See reference. See [contextual note drawer](annotations.md#contextual-mobile-note-drawer--2026-10-16) for buffer, annotation and validation contracts.

Distant page-mode jumps now replace the page controller with one initialized at the target after lazily measuring the required pages. This avoids a jump being clamped to the old viewport extent and returning to the start. Note-drawer regressions cover moving to a distant annotated passage and reopening the filtered list in both reading modes.

## Application appearance and active-session restoration — 2026-10-19

Mobile switches directly between vertical scrolling and page turning with a single toolbar button. Its tooltip names the destination mode; selection semantics expose page mode. This supersedes the earlier popup-menu interaction, while retaining `changeReadingMode`, the SQLite `reader_mode` choice, approximate passage/fraction transfer, exact annotation mapping and both modes' note-drawer behavior.

Light/dark appearance is an application preference. Mobile Settings and the reader change the same installation-wide choice, including Home, Library, navigation, dialogs and note editors. `AppAppearance` restores secure-storage `app_theme` before `runApp`, defaults to light for absent/invalid values, notifies the application and serializes writes. A failed write leaves the current appearance usable and reports that saving failed. Web persists `reading.theme` in browser localStorage, applies it at the document root and supplies it to all readers; its existing paper option remains available. Preferences are local to the installation/browser and do not sync across devices or alter subscription access. Native/original PDF content retains its own presentation.

When the app is terminated with a mobile reader open, startup resolves SQLite metadata `active_reader` through the existing stable document UUID and reopens the source using the existing device checkpoint. Deliberately returning from the reader clears the active marker, retaining its per-document checkpoint. Incoming initial shares take priority over restoring the old reader. Missing/deleted/invalid identities clear only the stale marker and return to Home. Explicit note targets still precede validated device checkpoints and synchronized bookmarks. UUID identity survives acknowledged migration; the marker does not store a temporary integer ID.

Web stores an active document ID in `reading.active:<user-id>` and a separate `{passage_id,fraction}` in `reading.position:<user-id>:<document-id>`. It restores through the authorized document endpoint after a valid subscription check, even if the source is absent from the current library page. Explicit note navigation takes precedence over a valid device checkpoint, then the synchronized bookmark. Position writes are throttled to 600 ms and flushed on pagehide, visibility changes and reader cleanup. Deliberate navigation and sign-out clear the active marker; account changes clear in-memory private reader state and invalidate stale asynchronous responses. Unavailable/forbidden/deleted sources fall back to Home; malformed positions are ignored and fractions clamped. Browser storage failures are reported without blocking reading.

API/schema contracts, source bytes/text/hashes, passages, Unicode annotation offsets, originals, synchronized progress and migration acknowledgement rules are unchanged. Appearance and automatic resume metadata do not create outbox operations, dirty source records, call AI/telemetry or enable backend transport in local mode. See [decision 014](../decisions/014-application-preferences-and-session.md).

Validation includes real SQLite close/reopen and acknowledged-ID-mapping assertions, active-marker deletion/invalid-identity checks, both reader modes' existing checkpoint tests, serialized preference failure/retry tests, workspace startup/navigation/theme tests and browser regressions for global appearance, off-page restoration, deleted targets, subscription/account isolation and corrupt checkpoints. Native cold termination and OS share delivery still require Android/iOS device acceptance. Positions remain approximate after font/layout/mode changes; a sudden termination may lose the last unsaved interval. Original PDF viewport/page restoration and restoring unsaved editor buffers are outside this change.

Verification for this update: Flutter analysis reported no issues and all 105 mobile tests passed. All 47 web tests, production build and lint passed. The existing backend WorkspaceTest/SubscriptionMigrationTest suites passed 46 tests with 264 assertions. `git diff --check` passed. The web build retains its existing non-blocking large-bundle advisory; no native-device or live-website acceptance is implied.

## Remove per-passage resume actions — 2026-10-19

The mobile reader no longer inserts **Resume here** below each passage. Web also removes the corresponding **Bookmark this position** button (previously labelled Resume here for accessibility). Automatic device position saving/restoration, position navigation, note checkpoints and **Mark complete** remain available. This supersedes the earlier per-passage explicit resume-action descriptions above.

No API/schema or stored-data changes: existing synchronized bookmarks/progress, device checkpoints, passage text/IDs, originals and annotation locators are preserved. Removal itself issues no progress or backend writes; Mark complete retains the existing synchronized-progress contract. Mobile and browser automatic-resume regressions check that the per-passage buttons are absent while position saving/restoration still works without synchronized progress writes. Native-device acceptance remains outstanding.

Verification: all 110 mobile tests, Flutter analysis, all 47 web tests, web production build/lint and `git diff --check` passed. The web build retains its existing large-bundle advisory.

## Visible mobile annotations — 2026-10-19

Extracted text now displays saved highlight and source-note ranges in yellow, with tappable note symbols in a 32 dp gutter in vertical and page-turning modes. Native selection actions retain Copy and add Highlight/Remove highlight and Add note in both modes. Nearby symbols group into a note menu. The existing source-note drawer, notebook and attachment flows remain authoritative; see [selection annotations](annotations.md#mobile-selection-notes-and-visible-range-marks--2026-10-19).

Rendering projects existing raw code-point locators through `ReaderText` without altering source text, hashes, originals, APIs or stored notes. Pagination and search line measurement reserve the gutter width. Hidden-only/invalid ranges are not painted; underlying notes are retained. Page-mode drag gestures remain reserved for page turns, with explicit note menu/marker taps enabled. Native-device acceptance and selection across pages/passages remain outside automated verification.

## Local listening — 2026-10-20

Mobile extracted readers now expose installed offline voice playback, sentence highlighting/follow, sentence navigation, rate and sleep controls. Selected text can start listening at its source sentence. Audio resume uses separate UUID/hash/code-point metadata; visual checkpoints and synchronized progress are unchanged. Narration composes the existing reflow/margin map without rewriting original passages or annotation quotations. No backend, billing or cloud generation is involved. Tests cover source projection and separate local metadata; real-device background/locale/performance acceptance is pending. See [audio](audio.md) for contracts, implementation, validation and limitations.

## Background local listening — 2026-10-20

Local narration stays in native playback when the app is backgrounded or the screen locks. Android's media foreground service owns sentence progression independently of the activity and holds a bounded, playback-only partial wake lock; pause/stop/completion/error release it. iOS retains its spoken-audio session, native sentence progression, audio background declaration and remote commands. Backgrounding continues listening but stops microphone dictation. Explicit reader exit/player close and account/workspace transitions stop listening, and task removal/force-stop are outside uninterrupted playback guarantees.

Flutter lifecycle regression checks no playback stop on background/lock transitions; native resources compile into the debug APK. Audible lock-screen playback, media controls, OEM battery restrictions, interruptions and actual iOS behavior still require real devices. No reading checkpoint/progress or source contract changes. See [audio](audio.md).

Android voice inventory now includes offline voices from all installed TTS engines (for example separate Samsung and Google stores), with the engine shown in the picker and bound during playback. Network-required/not-installed voices remain excluded. This addresses a default-engine-only discovery gap; the reported Italian issue still requires phone verification. Reader Speak note starts inline immediately and shows an editable acceptance modal only after speech ends; see [audio](audio.md) for the superseding flow, contracts and device limitations.

## Mobile saved images and hyperlinks — 2026-10-21

The scrolling reader shows saved raster images and tappable HTTP(S) reference links following their associated passage. In page mode, **Images and links** opens the current passage's media in a scrollable sheet so images cannot overflow text pagination. Missing/invalid image bytes show alternative text or an offline-unavailable label. Links open externally only on an explicit tap; failure displays a message. Image rendering uses saved bytes only, without remote loading on reader open.

`PassageMedia` consumes existing `links: [{text,url}]` and additive `images: [{src,alt,data?}]`; unsupported URL schemes and non-raster data are excluded from rendering. Text, code-point selection offsets, passage IDs, hashes, annotations, search and pagination text remain unchanged. Images sit next to the extracted text rather than reproducing the original HTML layout. PDF originals retain their existing visual reader. Image capture bounds, old-source behavior and EPUB internal-link limitations are documented in [capture](capture.md#mobile-first-share-navigation-and-saved-media--2026-10-21).

Validation covers safe links, saved image decoding/offline fallback, and integration in scrolling and paged readers. Native image codecs, external browser opening, PDF hyperlink interaction and visual/device acceptance remain platform checks.

## Mobile export, reference-only notes and listening position — 2026-10-22

Every source reader and library source menu offers local Export document. Source text inclusion is optional; note/reference export is described in [privacy and export](privacy-data.md). Note anchors retain gutter navigation without automatically highlighting their text, and bottom highlight cards use a dark surface in dark mode. The headphones action supplies selected text or the current visible passage, and the player allows another section/page to be chosen; see [audio](audio.md).

These UI changes preserve source files, text, hashes, passage IDs, selection offsets and synchronization contracts. Both reader modes share annotation behavior. Automated selection/player regressions cover note markers and section choice; actual native contrast, export destinations and speech playback still require device checks.

## Compact mobile reader toolbar — 2026-10-23

The toolbar retains Back on the left and only Export/download, Listen and Settings on the right. Reader Settings collects application dark theme, page-turning mode, text size, Find in text, Collections and tags, Audio settings and repeated-margin preferences. These actions retain their existing local persistence and source-offset behavior. Delete file and notes is also available in Settings, with an explicit cascade warning. The export action retains its existing format/options dialog.

Implementation: `SourceReader` owns the compact `SpeechPlayer` and opens its audio preferences through a stable widget key. Settings sheets scroll within 85% of the viewport. Margin changes rebuild the audio plan; changing ordinary settings does not recreate playback. No new API, source locator, content rewrite, entitlement or telemetry behavior is introduced. Reader mode/theme/search/margin regressions use the settings entry point; a 320-pixel widget regression checks nonoverlapping Back/download/listen/settings targets. Device layout, gestures and accessibility remain manual acceptance checks.

## Inline hyperlinks and source artwork — 2026-10-30

Hyperlinked source words are now underlined and tappable in scrolling, page-turning and guided text readers; links are no longer listed after the paragraph or in the page media sheet (now **Images**). The same `ReaderAnnotations` spans compose links with highlights, note markers, search and focus. Recognizers are disposed with the widget. New source code-point ranges project through `ReaderText` and page fragments; old label-only records are resolved without modifying source text. RSVP speed-reading words and original PDF hyperlink rendering retain their existing behavior.

Artwork is shown from saved bytes in Library, Continue reading, the scrolling reader header and source-without-file notebook. **Set featured image** is available in Library’s source menu and Reader settings, and as an image button in external notebooks. Automatic article/EPUB cover discovery, manual selection bounds and preservation tests are described in [capture](capture.md#inline-links-featured-artwork-and-article-introductions--2026-10-30). Original files and existing annotations are not changed by artwork edits. Real-device gestures/browser handoff, file picking and codecs remain acceptance checks.

## MOBI and EPUB reading — 2026-10-30

EPUB keeps its existing spine-based reader. Imported legacy MOBI text now enters the same passage reader, with search, code-point annotations, local speech and saved positions. Original bytes are kept even when extraction fails. Supported MOBI encodings/compression, bounds, format limits and automated preservation checks are documented in [capture](capture.md#local-ebook-formats--2026-10-30). Native file picking and device reading acceptance remain unverified.

## Search result visibility — 2026-11-02

Selecting an occurrence in **Find in text** closes the result list, navigates to
its position and leaves the exact word or phrase marked in yellow in scrolling
and page-turning readers. The mark is display-only: it stays until another
result is selected or reader settings clear it, and never creates a saved
annotation. Case-insensitive matching retains the displayed text's original case.

Implementation: `SourceReader.readingSettings` completes the local appearance
and margin refresh before opening search. This prevents a delayed preference
read from clearing a newly selected match. Existing UTF-16 display ranges and
Unicode code-point source locators, UUIDs, API/SQLite contracts, original files,
source text, saved notes and highlights remain unchanged. No transport is added.
This is a navigation sequencing fix within the existing architecture.

Validation: reader-search regressions delay preference reads and check the exact
yellow span, visible target line, word/phrase matching, emoji offsets and
unchanged source/annotations with zero backend requests in scrolling and page
modes. Original PDF rendering and RSVP speed-reading do not paint these extracted
text spans. Native Android/iOS keyboard, accessibility and visual acceptance
remain device checks.

Verification for this fix: all 52 targeted reader, local-first and repository
tests passed; `flutter analyze --no-pub` reported no issues.

## Opening general search references — 2026-11-02

General Search now passes its query and optional source locator to the reader.
The matching text takes precedence over a saved reading position and uses the
same transient yellow spans as Find in text, without saving an annotation.
See [general search](organization-search.md#general-search-opens-the-matching-text--2026-11-02)
for contracts, token fallback, validation and limitations.

## Follow the listening position — 2026-11-03

The local audio player now enables follow on opening. Scrolling tracks measured
sentence lines inside long passages; page mode opens the page at the spoken
segment's mapped display offset, even within the current passage. Audio settings
can disable follow or re-enable it to reveal the current segment immediately.
Search and audio share text measurement; the search mark remains independent.
Source code-point locators, originals, notes, highlights, UUIDs and storage/API
contracts are preserved. Validation and sentence-level/device limitations are
in [audio](audio.md#automatic-audio-follow--2026-11-03) and
[decision 043](../decisions/043-audio-sentence-follow.md).

## Visible audio waits — 2026-11-10

The bottom audio player separates itself from the reader with a themed surface
and top border. Voice discovery and playback preparation use a contrasting,
animated status panel above the controls. It occupies footer space without
covering text or blocking navigation and disappears after waiting. Source text,
originals, annotations, Unicode code-point locators, UUIDs and saved reading/audio
positions retain their existing contracts. See [audio behavior, implementation,
validation and device limits](audio.md#prominent-nonmodal-audio-waits--2026-11-10).

## Exclusive reading-mode selection — 2026-11-10

Reader settings presents scrolling, page turning, speed and guided reading as a
single radio group. Exactly one mode is selected; select another option to switch,
or select Vertical scrolling to return to scrolling. The existing local
`reader_mode` metadata values and position-transfer behavior are unchanged.
Implementation uses Flutter RadioGroup/RadioListTile, retaining localized labels
and mode icons. No API, schema, UUID, Unicode locator, source or annotation change,
new dependency or transport is introduced; no new architectural decision is needed.

Validation covers all four choices, local persistence, reader rendering and
speed/guided navigation. Native accessibility and Android/iOS acceptance remain
device checks.
