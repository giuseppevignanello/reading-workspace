# Collections, tags, and search

## Standalone mobile update — 2026-10-23

Current user behavior: this feature runs entirely in the mobile project without a backend, account, subscription, AI, billing or telemetry request. Article capture contacts only the original site. Cloud/account/upgrade descriptions in older sections below are historical future-integration contracts, not available actions.

Implementation/contracts: Flutter and SQLite retain the same original files, source representations, annotations, Markdown bodies, code-point locators, stable UUIDs, tombstones and local preferences. Old active/account databases reopen locally. `WorkspaceApi` has no request construction and always rejects transport; sync and old background deliveries are no-ops. The local immutable snapshot format remains available for recovery, while uploading/applying cloud acknowledgements is deferred. There is no dependency on a cloud checkout or parent fixture directory.

Validation: 178 local SQLite/widget tests and clean Flutter analysis cover the standalone app, including blocked transport with old active entitlements and preservation of existing notes/snapshots. Earlier dated platform/cloud verification below describes historical versions. Native signed builds, OS speech/share/network behavior and future API integration require separate acceptance. See [standalone architecture](../standalone.md).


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

## External-source notebooks — 2026-10-30

A Source without a file is listed in Home/Library with a book icon and author, and in Documents → Source notebooks even when empty. Opening it shows bibliography, note cards and New note. Existing title search and collection record contracts apply; extracted-text search is unavailable because no source text exists. Notebook note actions wrap below full-width content. See [external sources](external-sources.md) for behavior, validation and limitations.

## Mobile Home refresh — 2026-11-02

Behavior: Home uses a rounded tonal header with Library/Documents shortcuts, a grouped recently-saved source list and bordered note/document cards in light and dark themes. Continue reading, empty-library capture actions, source menus and pull-to-refresh retain their existing actions. Recent documents shows up to three writing documents (`metadata_json.kind=draft`), with title and plain-text body preview; tapping opens the existing document editor. Recent notes remains separate (up to three non-drafts) and shows a smaller source title when available. Empty sections are omitted. New labels are bundled in English, Italian, Catalan and Spanish.

Contracts/implementation: `WorkspaceHome` derives these sections without changing stored records. Note provenance first resolves a nonempty title from the linked `document_id` in the loaded local sources, then falls back to `metadata_json.source_reference.title`. Unlinked notes without a saved reference omit the secondary line. Recency means creation order: local negative microsecond IDs sort ascending (newest first), then retained positive IDs descending. The sort uses a copy of the notes list and does not alter Documents ordering or stored data. No timestamps are fabricated, and this is not a last-edited activity feed. Source sorting remains captured-at order, capped at eight. No API/data schema, UUID, code-point locator, preservation, subscription or transport contract changes; mobile remains entirely local. This presentation-only update introduces no architectural decision.

Validation: Home widget regressions cover source-title resolution and historical fallback, unlinked notes, separate document/note limits, newest-first local ordering, exact-record editor callbacks, record preservation, four-language previews and narrow 360px layouts at 1.6× text scale in both themes. Workspace-flow SQLite regressions cover navigation, captures, restored sessions, source ordering and zero backend calls. Native Android/iOS appearance, accessibility and platform acceptance still require device checks.

Limitations: recent documents includes writing documents, while source notebooks continue to be reached through sources or Documents. Recency uses existing identities because note records do not consistently carry creation/edit timestamps; retained positive records are ordered by ID after local records. Long previews/source titles truncate visually, with full content available in the existing editors.

## Shared workspace presentation — 2026-11-02

Behavior: Documents, Search, Collections, Library and the Settings sheet now use Home's rounded tonal header, icon and title hierarchy. Drafts (including body previews), standalone notes, search results and expandable collections/source notebooks use bordered panels. Library groups its filtered source rows in the same surface as Home. Existing creation, opening, menus, filtering, expansion, refresh and local backup actions remain available; content below the fold is scrollable. External-source bibliography uses the same header and Notes section heading.

Implementation: `WorkspaceHeader`, `WorkspaceSection` and `WorkspacePanel` in `lib/widgets/workspace_style.dart` share theme-derived colors and spacing with Home rather than copying its decoration into each destination. Headers support wrapping actions and flexible section titles. See [decision 038](../decisions/038-shared-workspace-presentation.md). Reader typography and keyboard-aware writing layouts retain their specialized controls.

Contracts: presentation only; no API, SQLite, UUID, Unicode locator, source content, original-file, annotation, ordering, transport or subscription changes. Mobile remains anonymous/local, including restored sessions and background tasks.

Validation: targeted Home, workspace-flow, external-source and note-editor regressions plus Flutter analysis. The collection/library regression scrolls to collections below the new Library header before checking local creation and focused dialog dismissal. Native Android/iOS visual and accessibility acceptance remains a device check.

## Workspace header cleanup — 2026-11-02

The workspace AppBar now contains Settings only; the duplicate file-upload icon
has been removed. File import remains available through **+ → Upload Document**
and existing Home import shortcuts. `lib/main.dart` reuses the same import action.
There are no API, data, UUID, locator, original-file, annotation or local-only
transport changes, and no new architectural decision.

Validation: the SQLite workspace-flow regression checks that the AppBar has no
upload icon while the floating add menu still exposes Upload Document and saves
links locally with zero backend calls. Flutter analysis passes. Native-device
layout and accessibility remain unverified.

## Reader search result visibility — 2026-11-02

The reader finishes refreshing settings before opening **Find in text**, so a
late local preference read cannot erase a selected word/phrase's yellow mark.
The match remains display-only; source text, annotations, UUIDs, code-point
locators, APIs and the local-only boundary are unchanged. Delayed-read, exact-span
and navigation regressions cover scrolling and page mode. See [reader behavior,
implementation and device limits](reading.md#search-result-visibility--2026-11-02).

## General search opens the matching text — 2026-11-02

Behavior: opening a source result from **Search** carries the submitted query to
the local reader, navigates to its first displayed occurrence and paints the
word/phrase in yellow. A note/highlight result prefers its referenced passage;
when its query occurs only in the note, a valid quoted source range is marked.
A result without a linked source can open its existing note editor. In-reader
**Find in text** retains its occurrence list and exact navigation.

Implementation/contracts: `SourceReader.initialSearch` and
`initialSearchLocator` are route-only parameters; the existing display/source
mapping is reused for navigation after local preferences/content load. An
explicit search overrides a saved device position, without changing synchronized
progress. Late results from a superseded query are ignored. No new API, SQLite,
UUID, code-point locator or outbox contract exists; originals, text and saved
annotations remain unchanged. No backend/AI/billing/telemetry transport is added.

Matching/limits: prefer the complete literal case-insensitive query; because
library FTS also matches tokens and prefixes, fall back to the first query token
present in extracted text. Metadata/title-only matches and notes without a valid
source locator do not invent a body occurrence. Original PDF graphics are not
searched. Extracted-text marks are available in scrolling and page readers;
existing speed/guided navigation remains approximate. Editors and external-source
notebooks retain their existing presentation. Native-device acceptance is pending.

Validation: a real SQLite/widget test imports a Unicode TXT, searches a phrase,
opens its source, checks the yellow span and confirms unchanged source/notes/
highlights and zero backend calls. Reader tests cover initial query navigation
in scrolling/pages as well as the existing delayed-settings and long-passage
navigation regressions.

Navigation state decision: [transient search navigation](../decisions/042-transient-search-navigation.md).

Verification: 54 targeted reader, workspace-flow, local-first and repository tests
passed; Flutter analysis reported no issues. Device acceptance remains separate.

## Open newly created writing documents — 2026-11-10

Documents → Create empty document now opens the newly saved draft directly in
the existing editor after refreshing the workspace. It reuses the returned note
record, including its stable identity, rather than creating a second draft.
Saving and returning follow the normal editor flow; dismissing an unchanged
editor retains the already created empty document. Navigation checks mounted
state after refresh. Creation errors retain existing workspace error handling.
No API, schema, UUID, source, annotation, subscription or transport contracts
change; mobile stays local and anonymous. No new architectural decision is
needed. A real SQLite widget regression verifies immediate editor opening, title
editing/saving, one retained draft and zero backend requests. Native keyboard and
platform acceptance remain device checks.
