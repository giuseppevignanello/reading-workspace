# Readable local document exports — 2026-10-28

## Verified Android saving and suggested names — 2026-11-02

Suggested names strip a recognized trailing file extension from the document title before filename sanitization and append the chosen format once: `Book.pdf` becomes `Book.pdf` for PDF or `Book.doc` for DOC, rather than `Book_pdf.pdf`. Stored titles, original filenames and existing records remain unchanged.

Android now closes the output stream, reopens the selected URI and compares every byte with the generated content. A mismatch triggers one truncate/write/verify retry at the same destination. Persistent empty, partial or corrupt output and read/write failures show the existing export error instead of completing silently. Duplicate picker callbacks cannot start concurrent writes. Verification uses a bounded 8 KiB buffer on the worker thread and also covers local ZIP backups. Other platforms retain FilePicker saving.

Validation covers the Dart filename/format adapter, renderers and export dialog, plus standalone Java provider simulations. This is an ephemeral export contract with no SQLite/API, UUID, locator, source-content or authorization changes. Providers that cannot reopen their output for reading report an error; failure may leave a partial destination. Device/provider persistence and process-death recovery are not guaranteed. See [decision 037](../decisions/037-verified-android-document-exports.md).

## Behavior

PDF, DOC (Word-compatible RTF), TXT and Markdown exports place each numbered reference immediately after its note or highlight, before the next entry. There is no final bibliography to cross-reference. The explicit `Reference [n]:` label distinguishes source title, page/passage, character bounds, original URL and quotation from authored text. Reference numbering remains in the corresponding Note/Highlight heading.

PDF uses an A4 page with 48-point margins, a 22-point document title, 14-point section headings, 11-point bodies and indented 9-point dark-grey references. Spacing and page numbers improve scanning. Word-compatible RTF uses the same size hierarchy and indented grey reference paragraphs. Markdown uses blockquotes for references; TXT uses indentation. References-off exports still omit provenance and standalone highlights. Optional source text precedes notes; drafts retain authored prose and resolve current shared notes with historical fallbacks.

## Contracts and implementation

`DocumentExport.sections` retains authored bodies and headings; `sectionReferences` associates provenance with each section index. Every renderer reads that association in order. This is an ephemeral, read-only output projection, with no SQLite/API/snapshot, stable UUID, code-point/exclusive-end locator, subscription or authorization changes. All generation remains offline, using the bundled font. Export destinations are managed separately.

PDF text chunks can flow across pages; prefer whitespace boundaries to avoid introducing broken words, with a bounded fallback for long unbroken text. Page-space guards reduce isolated headings/reference labels. Long notes and quotations may span pages; there is deliberately no unbounded note-plus-reference container.

## Validation and limitations

Export tests cover adjacent references in TXT/MD/RTF, matching section indices, standalone/missing-provenance notes, notes-only filtering, removed/unrelated highlights, draft current/historical content, Unicode/RTF escaping and long multi-page PDF output. Save-adapter regressions check format compatibility. A generated two-page PDF sample was rendered and visually inspected; macOS RTF text conversion verified readable ordering and Unicode. Tests/analyzer do not establish Android/iOS destination or Microsoft Word acceptance.

Bodies retain stored Markdown as literal readable text; this change styles document structure rather than interpreting body Markdown. PDF glyph coverage remains limited by bundled Noto Sans. TXT/MD readers control font size; Markdown blockquotes distinguish references without HTML. DOC remains RTF compatibility output, not DOCX or binary Word 97. No source images/original PDF layout are reconstructed. This supersedes the final References-section layout described in the older export documentation and decision 020. See [decision 024](../decisions/024-adjacent-export-references.md).

## External source references — 2026-10-30

Numbered references for paper/unimported sources render their title, author, bibliographic details and optional manual page/chapter label. Missing manual locations display External source rather than an unavailable extracted passage. Mixed-source drafts still resolve current shared notes with historical fallbacks. PDF/RTF/TXT/Markdown all use the same read-only projection; original uploaded-source character locators are unchanged. See [external sources](external-sources.md) for data, preservation tests and limitations.

## Export format selector — 2026-11-02

The format dropdown fills the available dialog width and allows multi-line labels with variable item heights. The complete localized DOC compatibility label remains readable both in the menu and after selection, including narrow screens and enlarged text. `document_export_dialog.dart` uses `isExpanded: true`, `isDense: false` and `itemHeight: null` rather than intrinsic label width or fixed-height rows.

This is a layout-only correction: format identifiers, generated bytes, local save destinations, SQLite/API contracts, UUIDs, locators and original content are unchanged. No architectural change is introduced. Regression tests reproduce the previous right overflow and cover opening the menu, selecting DOC and cancelling in English, Italian, Catalan and Spanish at 320px width with 1.0×/1.6× text. Native-device layout and accessibility acceptance remain separate checks.

## Download or share — 2026-11-19

The source reader and note/writing-document editor use a share icon. Library and
Documents menus expose the same **Share document** action. Opening it offers
**Download document** and **Share document**; dismissing the menu does nothing.
Both destinations then offer PDF, DOC (Word-compatible RTF), TXT and Markdown,
references/highlights and optional source text, using the existing saved-content
projection. Save editor changes first. Download retains the verified Android
save adapter and other platforms’ file picker. Share creates a file attachment
and opens the native OS sheet, allowing installed compatible destinations such
as email, WhatsApp and Drive. The app does not send messages or upload directly.

Implementation: `showDocumentActions` selects the destination; `exportDocument`
keeps common generation/options. `shareDocumentExport` stages a uniquely scoped
file in the app temporary directory and calls `share_plus` with its MIME type,
filename, title/email subject and an on-screen iPad popover anchor. Temporary
staging directories older than 24 hours are removed on the next share; recent
files remain available for receivers reading after sheet dismissal. OS/plugin
caches may also retain copies; this is not secure deletion. No SQLite, API,
UUID, Unicode code-point locator, backup or authorization contract changes.
Sources, originals, annotations and historical note copies remain untouched.
No account, backend, telemetry, subscription or automatic network transfer is
introduced. After the user selects a destination, its application controls
transmission, account access and storage.

Regression checks cover both menu choices at 320px with 1.0×/1.6× text in all
four interface languages, format selection/cancellation, reader entry point,
attachment bytes/name/MIME for every format, native dismiss/failure propagation,
and unchanged input. Existing domain/offline preservation tests remain required.
Verification: all 58 targeted tests passed, Flutter analysis reported no issues,
and the debug Android APK compiled successfully.
Native Android/iOS sheet behavior, iPad presentation, installed-app availability
and actual attachment receipt/opening need physical-device acceptance. Opening
a share sheet or its result does not prove delivery. See decision 059.
