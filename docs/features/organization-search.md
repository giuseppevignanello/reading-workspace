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

## Mobile collection dialog lifecycle fix — 2026-10-19

Library → Collections → New now keeps its name controller inside a dedicated `CreateCollectionDialog` state for the full dialog-route lifetime, including its closing animation. Previously the calling screen disposed the controller as soon as `showDialog` returned, while the focused TextField could still rebuild; this caused a controller-after-dispose error and cascading widget lifecycle assertions, including `_dependents.isEmpty`.

Create trims the name, rejects empty/over-100-code-point values, disables duplicate submission while saving and supports the keyboard Done action. Cancel or tapping outside closes an idle dialog without creating a collection. A failed local write keeps the dialog and input visible with a retryable error. A save already underway can finish if its dialog is dismissed; completion checks mounted state before accessing UI. A successful write refreshes the library and follows the existing sync flow; refresh failures use the workspace error handling rather than prompting a duplicate collection creation.

No API, SQLite schema, group ownership, subscription, migration or source/annotation contracts changed. Existing collection staging remains local and durable; anonymous creation makes no backend, AI or telemetry calls. The implementation follows the same controller ownership pattern as capture and document-destination dialogs, without a new dependency or architectural change.

Validation includes an integration regression reproduced against the previous implementation, then passing through real local SQLite creation, whitespace trimming, library refresh, focused dismissal and zero backend calls. Widget regressions cover blank names, duplicate callback prevention, write-error/input retention and retry, keyboard submission and dismissal during a pending save. Native Android/iOS keyboard, animation and accessibility acceptance remains a device check.

Verification: all 124 mobile tests passed, including the new collection regression and dialog lifecycle checks. Flutter analysis reported no issues and `git diff --check` passed. No native-device acceptance is implied by these automated checks.
