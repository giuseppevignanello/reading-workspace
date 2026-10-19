# Collections, tags, and search

## User behavior

Free mobile stores and processes this feature locally without an account or backend call. Cloud/web access requires an active subscription; see [local-first](local-first.md), [subscriptions](subscriptions.md) and [migration](local-cloud-migration.md). Local export includes originals and annotations; cancellation never deletes device content.

Create collections/tags, assign them to sources, filter the library, and search source text, passage notes and writing drafts. Inbox navigation has been removed from web and mobile; captures go directly to the library. Documents contains source notebooks and drafts; existing archives and reading states are preserved. Web supports reading-state filtering and library sort/pagination; mobile has local search and offline collection creation/assignment.

## Contracts and implementation

PostgreSQL generated tsvector + GIN index for documents. Notes/highlights/group searches use scoped text queries. Mobile creates FTS5 when available, falls back to FTS4 with unicode61 tokenizer. Removed mobile highlights remain durable but are excluded from local search indexing and cloud highlight search results. Draft title/body use the existing notes search contract; grouped source notebooks do not duplicate searchable records. Group names and relations are user-owned; pivot tables also enforce RLS.

Detailed payloads and errors: [API reference](../api.md). Shared decisions: [architecture](../architecture.md).

## Validation

Collection ownership, search isolation, PostgreSQL FTS/RLS verification, mobile Unicode FTS test, removed-highlight search exclusion, and web navigation/capture regression coverage.

## Limitations and future changes

Advanced folders/projects, bulk web actions, publication/source/date controls beyond API support, semantic search, and large annotation pagination are future work. Web library pages contain 50 sources, search groups are capped at 50; home counts describe loaded sources.

When extending this feature, preserve ownership, source provenance, and durable retry/conflict behavior; update this document and the relevant tests with the new contract.

## Mobile search within the open source — 2026-10-16

The mobile reader also offers **Find in text**, separate from library search. It searches only that source's current extracted display text, using case-insensitive literal word/phrase matching, and lists tappable occurrence snippets. Selecting one navigates to the matching line/page and marks the occurrence transiently. It works in anonymous local mode without transport; cloud authorization and library FTS contracts are unchanged. Original content, annotations and stored search indexes are untouched. See [reading](reading.md#mobile-find-in-text--2026-10-16) for display-offset mapping, implementation, validation and limitations. Search does not span passage boundaries or search original PDF graphics; hidden repeated margins are excluded.
