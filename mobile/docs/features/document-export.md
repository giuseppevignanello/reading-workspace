# Readable local document exports — 2026-10-28

## Behavior

PDF, DOC (Word-compatible RTF), TXT and Markdown exports place each numbered reference immediately after its note or highlight, before the next entry. There is no final bibliography to cross-reference. The explicit `Reference [n]:` label distinguishes source title, page/passage, character bounds, original URL and quotation from authored text. Reference numbering remains in the corresponding Note/Highlight heading.

PDF uses an A4 page with 48-point margins, a 22-point document title, 14-point section headings, 11-point bodies and indented 9-point dark-grey references. Spacing and page numbers improve scanning. Word-compatible RTF uses the same size hierarchy and indented grey reference paragraphs. Markdown uses blockquotes for references; TXT uses indentation. References-off exports still omit provenance and standalone highlights. Optional source text precedes notes; drafts retain authored prose and resolve current shared notes with historical fallbacks.

## Contracts and implementation

`DocumentExport.sections` retains authored bodies and headings; `sectionReferences` associates provenance with each section index. Every renderer reads that association in order. This is an ephemeral, read-only output projection, with no SQLite/API/snapshot, stable UUID, code-point/exclusive-end locator, subscription or authorization changes. All generation remains offline, using the bundled font. Export destinations are managed separately.

PDF text chunks can flow across pages; prefer whitespace boundaries to avoid introducing broken words, with a bounded fallback for long unbroken text. Page-space guards reduce isolated headings/reference labels. Long notes and quotations may span pages; there is deliberately no unbounded note-plus-reference container.

## Validation and limitations

Export tests cover adjacent references in TXT/MD/RTF, matching section indices, standalone/missing-provenance notes, notes-only filtering, removed/unrelated highlights, draft current/historical content, Unicode/RTF escaping and long multi-page PDF output. Save-adapter regressions check format compatibility. A generated two-page PDF sample was rendered and visually inspected; macOS RTF text conversion verified readable ordering and Unicode. Tests/analyzer do not establish Android/iOS destination or Microsoft Word acceptance.

Bodies retain stored Markdown as literal readable text; this change styles document structure rather than interpreting body Markdown. PDF glyph coverage remains limited by bundled Noto Sans. TXT/MD readers control font size; Markdown blockquotes distinguish references without HTML. DOC remains RTF compatibility output, not DOCX or binary Word 97. No source images/original PDF layout are reconstructed. This supersedes the final References-section layout described in the older export documentation and decision 020. See [decision 024](../decisions/024-adjacent-export-references.md).
