# 006 — Portable formatting for notes and writing documents

Date: 2026-10-16

Superseded for editor presentation by [decision 007](007-visual-note-editing-and-navigation.md). Markdown remains the storage contract; writing is now visual.

Keep note `body` as a string and introduce a small shared Markdown subset through a toolbar and preview on web and Flutter. This gives users bold, italic, strike, inline code, headings, lists and quotations without introducing platform-specific rich-text payloads or changing the durable notes/migration entity contracts. Source text and quotation locators remain separate and unchanged. Saved copies preserve the Markdown body and existing reference snapshots.

Both platforms use text-only safe renderers with explicit styling elements/spans. HTML, images and links are literal text, and preview triggers no transport. No browser HTML is stored or executed. Keep matching transformations under a common fixture so UTF-16 editor selection behavior and Unicode source code-point locators cannot be confused.

Writing exposes the markers and a Preview control; this is not a WYSIWYG editor or full CommonMark implementation. Existing note strings are preserved byte-for-byte; supported marker sequences in historical strings may now display as formatting. Do not rewrite historical data or adopt platform-specific rich-text documents silently. Revisit a versioned document representation if a future requirement adds visual editing, tables or embedded media.
