# 034 — Inline hyperlinks and local source artwork

Date: 2026-10-30

## Decision

New HTML/EPUB passage links add exclusive Unicode code-point `start`/`end` bounds to the existing `{text,url}` entries. Text normalization tracks each character’s owning anchor, so repeated labels, nested inline markup and supplementary Unicode characters retain their original location. `ReaderText.displayRange` projects these bounds through reflow, omitted ranges and page fragments. Stateful `ReaderAnnotations` owns/disposes link recognizers and composes underlining with existing note, highlight, search and guided-reading styles. Legacy label-only links resolve in source order at display time without rewriting saved records. `PassageMedia` renders images only; page mode’s media sheet is labelled Images.

Sources gain optional top-level `featured_image: {src?,alt,data?,origin?}`. Raster `data` is a local data URI; `origin: manual` marks user-selected artwork. SQLite’s existing JSON records, full local backups and retained recovery snapshots preserve the field without a database migration. Manual changes stage a versioned document edit, retain stable UUIDs, originals, text/hash, passage IDs and annotations, and preserve a previous immutable snapshot as recovery data. Disabled HTTP migration remains disabled; this additive mobile record does not claim compatibility with the independent cloud HTTP validator.

Article discovery prefers Open Graph, then Twitter image metadata, then the first readable-body image. Featured media shares bounded capture/caching with body images and is fetched first. EPUB 2 `meta name=cover` and EPUB 3 manifest `cover-image` identify packaged raster covers, including artwork outside the spine. An arbitrary first illustration is not assumed to be a book cover. PDF/TXT and unrecognized covers allow manual artwork; no image recognition/OCR or PDF-page cover detection is introduced.

Image selection uses the existing file picker and raster decoder, permits PNG/JPEG/GIF/WebP up to 2 MiB and rejects a document exceeding the retained 4,000,000-character row budget. Automatic media keeps the existing 3,500,000-character extraction budget, including artwork; retries reserve room for a manual cover and trim optional newly extracted media first. A manually chosen cover wins over later extraction. Reading uses saved bytes exclusively.

Readability remains the main article extractor. Before it discards header material, the original first article/main scope supplies supported subtitle/standfirst/excerpt and author-bio blocks, with normalization/deduplication and a 4,000-character candidate bound. They become ordinary leading passages only for newly parsed sources. Existing ready sources and their locators are not silently rewritten.

## Validation and limitations

Fixture tests cover repeated anchors, Unicode, whitespace, page projection, legacy labels, safe schemes, highlighted clickable spans, external opening, metadata-only article artwork, restored header text, EPUB 2/3 covers, SQLite preservation, original bytes, recovery data, manual override and rejection bounds. Existing local-domain, reader, backup and transport-denial suites remain authoritative. Live downloaded HTML from the user’s Tascabile article was separately checked with the extractor and recovered the biography, subtitle and featured image URL; the raw article/probe are not committed. Native share delivery, picker behavior, image codecs, browser handoff and signed Android/iOS acceptance require device checks.

Header discovery is best-effort for supported semantic/class patterns, not arbitrary page layouts. Script-only/paywalled content, CSS/SVG artwork and EPUB SVG cover wrappers remain unsupported. A missing/failed cover leaves the source usable without artwork. Legacy label-only links cannot disambiguate an earlier identical unlinked label reliably. New offset-bearing links remove that ambiguity. Existing saved articles do not acquire missing introductions/media automatically, avoiding changes to annotations’ provenance.
