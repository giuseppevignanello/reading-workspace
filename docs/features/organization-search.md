# Collections, tags, and search

## User behavior

Free mobile stores and processes this feature locally without an account or backend call. Cloud/web access requires an active subscription; see [local-first](local-first.md), [subscriptions](subscriptions.md) and [migration](local-cloud-migration.md). Local export includes originals and annotations; cancellation never deletes device content.

Create collections/tags, assign them to sources, filter the library, and search source text and annotations. Web supports reading-state filtering and library sort/pagination; mobile has local search and offline collection creation/assignment.

## Contracts and implementation

PostgreSQL generated tsvector + GIN index for documents. Notes/highlights/group searches use scoped text queries. Mobile creates FTS5 when available, falls back to FTS4 with unicode61 tokenizer. Group names and relations are user-owned; pivot tables also enforce RLS.

Detailed payloads and errors: [API reference](../api.md). Shared decisions: [architecture](../architecture.md).

## Validation

Collection ownership, search isolation, PostgreSQL FTS/RLS verification, mobile Unicode FTS test.

## Limitations and future changes

Advanced folders/projects, bulk web actions, publication/source/date controls beyond API support, semantic search, and large annotation pagination are future work. Web library pages contain 50 sources, search groups are capped at 50; home counts describe loaded sources.

When extending this feature, preserve ownership, source provenance, and durable retry/conflict behavior; update this document and the relevant tests with the new contract.
