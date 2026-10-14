# Readers and progress

## User behavior

Free mobile stores and processes this feature locally without an account or backend call. Cloud/web access requires an active subscription; see [local-first](local-first.md), [subscriptions](subscriptions.md) and [migration](local-cloud-migration.md). Local export includes originals and annotations; cancellation never deletes device content.

Read extracted passages with headings, paragraphs, quotations, source links, adjustable size, and light/paper/dark web themes. Native reading offers size and contrast. PDF uses browser native PDF viewing on web and pdfrx on mobile. Bookmark a passage or mark complete; progress synchronizes.

## Contracts and implementation

`Reader` in web App, Flutter `SourceReader`, `reading_progress`; platform-independent passage/page IDs and normalized progress. Optimistic version conflicts prevent a device silently replacing newer progress.

Detailed payloads and errors: [API reference](../api.md). Shared decisions: [architecture](../architecture.md).

## Validation

Progress-version API test; source-reader browser verification; Flutter analyzer; local cache/Unicode tests.

## Limitations and future changes

Native PDF visual rendering, device resume, sharing, and OS scheduling need platform testing. Progress bookmarks are explicit passage actions; automatic scroll-derived reading progress and PDF coordinate annotations are future improvements. EPUB/OCR are not available.

When extending this feature, preserve ownership, source provenance, and durable retry/conflict behavior; update this document and the relevant tests with the new contract.
