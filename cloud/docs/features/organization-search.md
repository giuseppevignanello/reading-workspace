# Collections, tags, and search

## Python and independent-project update — 2026-10-23

Current behavior: this feature's cloud paths run in Python and require owned authenticated/subscribed access. The mobile application is a separate standalone project with no backend, AI, billing or telemetry calls; earlier upgrade/sync descriptions below are historical future-integration contracts. No local originals, sources, annotations, stable UUIDs or pending recovery snapshots are removed by the project split.

Contracts/implementation: preserve `/api/v1` entity JSON, source hashes and Unicode code-point locators; web CSRF uses `/api/v1/auth/csrf`. Cloud implementation now lives in `backend/workspace/` with SQLAlchemy/Alembic and a Python worker. Original encrypted cloud files are explicitly transferred using a read-only source importer; new `rw_*` tables do not overwrite previous tables. The native purchase dependency and mobile network implementations were removed. Mobile owns its reader, SQLite, fixtures and documentation independently.

Validation: current Python domain/authorization/import tests, web regressions/build/lint and mobile SQLite/widget/analyzer results are recorded in [testing](../testing.md) and [status](../status.md). Earlier dated test counts and framework-specific implementation names below describe historical versions, not acceptance of the rewrite. Live providers, PostgreSQL production roles, native devices, large-library scaling and actual data cutover remain separate acceptance. See [decision 022](../decisions/022-python-and-independent-projects.md).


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

## Mobile Collections destination — 2026-10-20

The mobile bottom menu now opens **Collections** in the former AI position, with a folder icon. It shows existing collections and their saved sources and reuses the existing New collection dialog. Library retains its reading-state filters and collection controls. This gives anonymous local users a useful organization destination without a subscription prompt.

Implementation: `mobile/lib/main.dart` replaces the destination label/icon and renders the existing collection controls for both Collections and Library. No API, SQLite schema, dependency, source locator, identity, migration or entitlement contract changes. Existing collection records, originals and annotations remain untouched. This navigation change does not retire the remaining source-level AI controls or backend endpoints; those remain subject to the transition plan.

Validation: `flutter test --no-pub test/workspace_flow_test.dart` passed all 7 tests, including the real SQLite regression checking the absence of an AI navigation destination, local creation from Collections, visibility of the same collection in Library, focused dialog dismissal and zero backend calls. `git diff --check` passed. Native-device layout/accessibility acceptance remains a manual check.

## Mobile search within the open source — 2026-10-16

The mobile reader also offers **Find in text**, separate from library search. It searches only that source's current extracted display text, using case-insensitive literal word/phrase matching, and lists tappable occurrence snippets. Selecting one navigates to the matching line/page and marks the occurrence transiently. It works in anonymous local mode without transport; cloud authorization and library FTS contracts are unchanged. Original content, annotations and stored search indexes are untouched. See [reading](reading.md#mobile-find-in-text--2026-10-16) for display-offset mapping, implementation, validation and limitations. Search does not span passage boundaries or search original PDF graphics; hidden repeated margins are excluded.

## Mobile collection dialog lifecycle fix — 2026-10-19

Library → Collections → New now keeps its name controller inside a dedicated `CreateCollectionDialog` state for the full dialog-route lifetime, including its closing animation. Previously the calling screen disposed the controller as soon as `showDialog` returned, while the focused TextField could still rebuild; this caused a controller-after-dispose error and cascading widget lifecycle assertions, including `_dependents.isEmpty`.

Create trims the name, rejects empty/over-100-code-point values, disables duplicate submission while saving and supports the keyboard Done action. Cancel or tapping outside closes an idle dialog without creating a collection. A failed local write keeps the dialog and input visible with a retryable error. A save already underway can finish if its dialog is dismissed; completion checks mounted state before accessing UI. A successful write refreshes the library and follows the existing sync flow; refresh failures use the workspace error handling rather than prompting a duplicate collection creation.

No API, SQLite schema, group ownership, subscription, migration or source/annotation contracts changed. Existing collection staging remains local and durable; anonymous creation makes no backend, AI or telemetry calls. The implementation follows the same controller ownership pattern as capture and document-destination dialogs, without a new dependency or architectural change.

Validation includes an integration regression reproduced against the previous implementation, then passing through real local SQLite creation, whitespace trimming, library refresh, focused dismissal and zero backend calls. Widget regressions cover blank names, duplicate callback prevention, write-error/input retention and retry, keyboard submission and dismissal during a pending save. Native Android/iOS keyboard, animation and accessibility acceptance remains a device check.

Verification: all 124 mobile tests passed, including the new collection regression and dialog lifecycle checks. Flutter analysis reported no issues and `git diff --check` passed. No native-device acceptance is implied by these automated checks.

## Home and workspace design — 2026-10-20

Home on web and mobile prioritizes continuing a source, recently saved items and recent notes. Resume cards appear only when a source is in progress (up to three); empty notes sections are omitted. Generic greetings, promotional callouts, date decoration and web loaded-page statistics have been removed. Web page headings outside Home also omit the repeated introductory copy. Existing reading and extraction states remain available in source rows; mobile omits the redundant `ready` label while retaining preparation/failure/partial states.

Web provides Home shortcuts to Search, the library and Documents. Recent note previews explicitly open Documents; mobile previews open their existing note editor, and View all opens Documents. Mobile View library clears the reading-state filter. Returning Home through web navigation or the brand restores newest-first ordering; the brand also clears library filters and pagination. The web import control is keyboard focusable. Shared web rows have larger archive targets, clearer metadata and hover/focus feedback. Responsive grids stack on small screens, and theme colors cover note previews. Mobile uses themed resume and note cards, flexible large-text labels, bottom clearance for the add menu, and pull-to-refresh even on short pages.

Contracts/implementation: this is a presentation change in React/CSS and Flutter's `WorkspaceHome`; it adds no API endpoint, dependency, schema, source locator, migration or subscription contract. Cards and shortcuts reuse existing reader, capture, note editor and navigation actions. Mobile remains anonymous/local by default with backend transport forbidden; web content still requires an active entitlement. Records, originals, annotations and ordering contracts are preserved. No new architectural decision is introduced.

Validation: web regressions cover resume cards and Home shortcuts alongside the existing capture, reader and subscription tests. Mobile home widget tests exercise empty-state capture/import, resume, library, documents and note actions at 360 logical pixels with 1.6× text scaling in both themes. Existing SQLite workspace tests cover local capture, sharing, timestamp ordering, theme restoration and zero backend calls. Browser fixture checks cover desktop and narrow web layouts. Native device accessibility and platform acceptance remain manual checks. Home displays the loaded sources (up to eight recently saved) and three note previews; it is not a full-library activity feed. Web note previews lead to Documents rather than deep-linking to an editor.

Verification: all 50 web tests and 126 mobile tests pass. Web production build/lint and Flutter analysis pass; the web build retains its existing large-bundle advisory. Fixture previews with fictional content: [desktop](../screenshots/web-home-desktop.png) and [narrow web, dark theme](../screenshots/web-home-narrow-dark.png). These browser previews are not native-mobile acceptance evidence.

## Mobile delete actions — 2026-10-23

Source rows replace Archive with Delete file and notes; existing archived sources are not automatically modified. Writing-document rows now offer Export document and Delete document. All destructive actions require confirmation, with an explicit original/notes/notebook/highlight warning for source deletion. Deleting a writing document retains canonical source notes. Source deletion removes linked notebook records from Documents and search while preserving historical attachments in independent drafts. Refresh and subscribed sync reuse existing flows; anonymous mode performs no backend call. Data/version/tombstone contracts and local/cloud cascade validation are documented in [privacy and deletion](privacy-data.md#explicit-mobile-file-and-document-deletion--2026-10-23). These are individual mobile actions; web archive UI and bulk deletion are unchanged.

## External sources in the library — 2026-10-30

Source without a file appears in the top bar and empty library. Home/Library label the new `external` type explicitly, and Documents includes its notebook even when empty. Opening the source shows bibliography, notes and an editor with a responsive layout. Existing source-title/note-content search and organization endpoints remain applicable; there is no paper-source text to search. See [external sources](external-sources.md) for contracts, tests and limitations.

## Visible search references — 2026-11-02

Behavior: opening a general-search source result carries the submitted query
into the web reader, jumps to the matching extracted text and marks it in yellow.
Matching note/highlight results offer **Open matching source**, preferring their
referenced passage. If a note-only query is absent from source text, a valid
quoted source range is marked instead. The reader also offers **Find in text**,
a word/phrase field, occurrence count, Previous/Next match and Clear search.
Clearing removes the search mark; saved highlights remain. Late saved-progress
responses cannot move a newly searched occurrence out of view.

Implementation/contracts: `readerSearch.ts` matches literal case-insensitive
substrings and translates JS UTF-16 boundaries to Unicode code points. General
search prefers a literal phrase, then the first matching query token, because
server FTS can match nonadjacent tokens/prefixes. Navigation query/locator fields
on the client document are ephemeral and never submitted to the API or stored
as annotations. `renderHighlights` splits display spans at saved/search boundaries
so overlapping highlights retain exact source text and selection offsets.
Authenticated subscribed access, tenant ownership, `/api/v1` payloads, UUIDs,
originals, source hashes and stored annotation locators remain unchanged.

Validation: web regressions cover general-search navigation, in-reader word/
phrase matching, next/previous/clear/empty states, emoji/code-point offsets,
note-reference fallback, saved/search overlap and a delayed progress response.
The navigation test verifies no content mutation requests. Existing Python
subscription, ownership and search-isolation regressions remain applicable.

Limitations: this searches available extracted passage text, not original PDF
page graphics or OCR. Metadata/title-only matches without an extracted occurrence
show no fabricated body match. Note editors and external-source notebooks retain
their existing presentation. Literal reader matching does not stem words, fold
accents or span passages. Token fallback may identify only part of a general
FTS query; stem-only matches without a literal token have no extracted mark.
Browser/device visual and accessibility acceptance remain manual checks.

Navigation state decision: [transient search navigation](../decisions/025-transient-search-navigation.md).

Verification: all 58 web tests passed; production build and lint passed (the
existing large-bundle advisory remains). Ten Python subscription, ownership and
search regressions passed. These checks do not establish visual/device acceptance.
