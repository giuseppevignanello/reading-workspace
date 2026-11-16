# Notes, highlights, source notebooks, and writing documents

## Native selection, explicit highlights and persistent colors — 2026-11-16

Behavior: retain native long-press/drag selection and handles on Android/iOS.
Selecting text, releasing a drag, copying, writing/dictating a note or choosing a
future color creates no highlight. The header replaces general commands with
icon-only Copy, Highlight, Add note, Speak note and Change highlight color. Only
an explicit Highlight click (header or existing selection menu) saves a new mark.
On text intersecting saved highlights, Highlight becomes Remove highlight; the
palette edits their color. Partial selections target the complete intersected
highlight records, without silently splitting their ranges. Notes remain independent.

Colors: Yellow (default), Green, Blue, Pink and Orange. Choosing a color remembers
it for future highlights across sources and workspace reopens. On a selection
intersecting saved highlights, choosing a color also recolors those marks. Choosing
a color for unmarked text sets the preference only. Cancel changes nothing.
Native selection keeps its OS tint/handles while active; stored colors paint after
selection clears. Search yellow and temporary guided/audio focus retain precedence.
Existing platform-menu Copy and annotation actions stay available. These rules
supersede the November 14 header behavior below.

Implementation/contracts: selection callbacks update only a header notifier,
not the text subtree; rebuilding a rich `SelectableText` resets its controller
and interrupts native drag handles. Serialized explicit writes refresh the header
without replacing active selectable spans. Additive local metadata
`reader_highlight_color` stores `yellow|green|blue|pink|orange`; unknown preferences
and legacy colors display yellow without rewriting records. Saved marks reuse the
existing `color` field. Idempotent creation verifies quotation, code-point bounds
and source hash. Recolor/removal reread current records in a transaction, preserving
IDs/UUIDs, note links, source locators and metadata while incrementing versions; removal uses existing
`metadata_json.removed` tombstones. Color plus existing-record changes commit
atomically. Preference-only changes do not dirty source/sync state. No SQLite schema,
HTTP contract, original file/text, transport or dependency changes. Backups already
include these records and metadata. See [decision 051](../decisions/051-explicit-selection-highlights-and-colors.md).

Validation covers native long-press/drag recognizers on Android/iOS widget variants
in scrolling, paged and guided readers at 320 pixels; no writes on selection/release
or color choice alone; explicit saves; retained handles on plain/rich text; reselecting
saved ranges; clipboard, independent note/dictation saves, recolor/removal and zero
backend requests. SQLite tests cover reopen/defaults, idempotence, Unicode source
validation, atomic rejected cross-source/stale edits, unchanged sources/notes and
stable highlight UUIDs/tombstones. Original PDF page coordinates, multi-passage
selection and one-word speed mode retain their existing limitations. Physical
Android/iPhone gesture, microphone and screen-reader acceptance remains unverified.

Verification: all 81 targeted reader, selection, color, repository, note-deletion
and local-first tests passed. Static analysis of the seven changed/new Dart files
reported no issues, and `git diff --check` passed.


## Selection actions in the reader header — 2026-11-14

Behavior: selecting a nonempty extracted-text range replaces the reader's three
general header actions with icon-only **Highlight / Remove highlight**, **Add note**
and **Speak note**, in that order. The icons depict a highlighter, a writing note
and a microphone, with existing localized tooltips/accessibility labels. Clearing
the selection restores Export, Listen and Reading settings. Existing platform
selection-menu actions remain available, including Copy and the annotation actions.
This applies to scrolling, paged and guided reading on Android and iOS.

Implementation/contracts: `SourceReader` rebuilds its header on selection changes.
Both header and selection menu use `selectionAnnotationActions`, freezing the
quotation and exact source locator before focus moves to an editor or microphone.
Highlight retains its existing toggle; writing opens the same source-note drawer;
speaking uses the same local capture/review/explicit-save flow. A second capture
is disabled while voice capture is active. No API, SQLite schema, stable UUID,
Unicode code-point locator, original-file or source-text changes; no network call
or new dependency is introduced. See [decision 049](../decisions/049-reader-selection-header-actions.md).

Validation: widget coverage uses Android/iOS platform variants across scrolling,
paged and guided modes at 320-pixel width. It checks header replacement/restoration,
highlight creation/removal, written/dictated note saves with exact Unicode source
references, unchanged source text and zero backend requests. Existing selection-menu,
reader-controls, interaction, pagination, guided and local-first regressions remain
applicable. Native Android/iPhone gestures, VoiceOver/TalkBack and microphone
behavior require real-device checks; widget platform variants do not establish
native acceptance. Original PDF pages and one-word speed mode have no extracted
text selection controls.

Verification: all 41 targeted tests passed across the new header suite and the
existing selection, reader-controls, interaction, guided, paged and local-first
suites. Static analysis of `lib/main.dart` and the new test file reported no issues;
`git diff --check` passed.


## Notes retain references without highlighting — 2026-11-10

Creating a text or dictated note on selected text or a whole passage retains its
reference and gutter note icon, without painting its range yellow. Only explicit
highlights/search matches and temporary reading/audio focus paint text. Removing
an overlapping explicit highlight leaves the note icon and an uncolored reference.
This supersedes the November 3 restoration below and ADR 043's note coloring.

The shared `ReaderAnnotations` renderer excludes annotations with a note payload
from yellow painting, preserving marker grouping/navigation in scrolling, paged
and guided readers. No source, note, quotation, original, UUID, code-point locator,
SQLite/API contract or backend boundary changes. Existing notes need no migration.
Validation covers both themes, page/scroll readers, Unicode selection-note saves,
independent highlights and icon navigation. Original PDF coordinates, speed-reader
annotations and real-device gestures remain existing limitations. See
[decision 045](../decisions/045-note-references-and-capture-readiness.md).


## Note range highlighting restored — 2026-11-03

Saved source notes again paint their referenced text yellow while retaining the
existing tappable gutter icon and grouped-note menu. This applies to existing
and new notes in scrolling, paged and guided extracted readers, in light and
dark themes. It supersedes the reference-only rendering introduced on October
22. Removing an independent highlight leaves the note's mark and icon visible.
Temporary speech/guided focus still takes precedence; yellow returns when it moves.

Implementation/contracts: `ReaderAnnotations` includes note ranges in its existing
yellow span composition. No separate highlight record, API/schema change or data
migration is needed. Source originals, note UUIDs, quotations, Unicode code-point
locators and local-only transport boundaries remain unchanged. Existing
whole-passage notes mark their saved range; hidden-only/invalid ranges cannot be
painted and remain available in notebooks. Original PDF pages and one-word speed
reading do not display these extracted-text annotations.

Validation covers selection-note saving, exact Unicode anchors, yellow text and
icon navigation in scrolling/page modes, both themes, overlap with independent
highlights and removal of those highlights, unchanged source text and zero
backend requests. Native Android/iOS visual, gesture and accessibility acceptance
requires device checks. See [decision 043](../decisions/043-note-range-highlighting.md).

Verification: all 55 targeted selection, guided-reader, rendering, inline-link,
local-first and repository tests passed. Static analysis of the two changed Dart
files and `git diff --check` passed.

## Standalone mobile update — 2026-10-23

Current user behavior: this feature runs entirely in the mobile project without a backend, account, subscription, AI, billing or telemetry request. Article capture contacts only the original site. Cloud/account/upgrade descriptions in older sections below are historical future-integration contracts, not available actions.

Implementation/contracts: Flutter and SQLite retain the same original files, source representations, annotations, Markdown bodies, code-point locators, stable UUIDs, tombstones and local preferences. Old active/account databases reopen locally. `WorkspaceApi` has no request construction and always rejects transport; sync and old background deliveries are no-ops. The local immutable snapshot format remains available for recovery, while uploading/applying cloud acknowledgements is deferred. There is no dependency on a cloud checkout or parent fixture directory.

Validation: 178 local SQLite/widget tests and clean Flutter analysis cover the standalone app, including blocked transport with old active entitlements and preservation of existing notes/snapshots. Earlier dated platform/cloud verification below describes historical versions. Native signed builds, OS speech/share/network behavior and future API integration require separate acceptance. See [standalone architecture](../standalone.md).


## User behavior

Anonymous free mobile works entirely locally, with no backend, AI or telemetry call. Web/cloud content requires an active subscription. Existing sources, originals and annotations are preserved; see [local-first](local-first.md), [subscriptions](subscriptions.md) and [migration](local-cloud-migration.md).

The bottom-right reader button starts a **new note at the current position**. After saving and closing a note, opening the button again shows an empty editor. On mobile, tappable note previews at the top of the drawer show notes anchored to the current/visible passages; selecting one fills the editor and switches the action to **Update note**. Unsaved buffers are scoped to their source passage/selection or explicitly edited note during that reader session: reopening the same unfinished note resumes it, while moving to another passage does not fill the new editor with the previous note. Save before leaving the reader/application. Explicit New note asks before discarding the current unsaved buffer.

Select a quotation or use the currently visible extracted passage. The anchor is frozen while writing. Whole-passage fallback retains at most the first 20,000 Unicode code points, respecting the cloud quotation limit. Each note stores the verified quotation, source title, original URL, content hash and exact passage locator independently of highlight lifetime. PDF anchors refer to extracted text, not original-viewer coordinates.

The note drawer and writing-document editor now use **visual rich-text editing**: bold/italic/strike/code styles appear directly in the editable text, without Markdown delimiters. The toolbar also supports headings, lists, quotations and undo/redo. There is no separate Write/Preview workflow. Existing formatted bodies load visually without a save or automatic body rewrite on opening. Formatting at the cursor also applies to subsequently typed text. Save is explicit; failed or conflicting saves retain the editor buffer. Flutter keeps Save note/Update note and Add to document visible below the scrolling editor, with keyboard insets.

Choose a destination document or **Create a new document** directly from the note. The reader saves a new/changed note before attaching it, so no separate pre-save step is necessary. Enter the new document title and create-and-add. Repeat for other documents. If document creation succeeds but copying fails, the new document remains selectable for retry; retrying that selection does not create another document. No rollback deletes the saved note or destination. Writing documents can also be created from Documents and edited as complete articles.

Documents → Source notebooks is always the authoritative grouping of all notes sharing a source `document_id`. It displays **only the user's notes**, without full quotations/source passages. Each note has a compact See reference action, plus separate editing/attachment actions. Mobile also opens the source position by tapping the note itself. Explicit note navigation takes precedence over an older reading bookmark. Attaching a note to any number of writing documents never removes it from its source notebook. Attached notes share one identity and show its latest content everywhere. Historical provenance/snapshot text remains available if the source note is deleted; see the shared-note update below.

Selecting the same exact highlighted range toggles it off; historical exact duplicates are removed together, while overlapping/other ranges remain separate. Highlight removal preserves source notes and their provenance. Existing standalone notes remain editable; no conversion/deletion runs on upgrade.

## API and data contracts

`notes.body` remains a string containing the portable Markdown representation, used behind the visual editor. Existing body/version, SQLite and snapshot-migration contracts remain; shared attachments add a stable metadata identity and a duplicate endpoint described below. Native/web editor offsets are UTF-16; source locators still count Unicode code points with an exclusive end. Canonical Markdown may normalize during an intentional edit/save; simply opening/selecting existing content does not rewrite the original body.

Passage-note POST uses `document_id,body,selected_text,locator_json:{passage_id,start,end}`. FastAPI verifies ownership, exact source text/bounds and stamps the current content hash. Mobile validates against local source text. `metadata_json.source_reference` retains `{title,original_url,content_hash,quoted_text,locator_json}`. Body edits use `{body,version}` and preserve provenance/version conflicts.

Writing documents reuse `metadata_json.kind = draft`; their body can be empty and they have no source document relationship. Creation uses the existing `POST /notes` with `{kind:"draft",body:"",title}`. `POST /notes/{draftId}/entries` accepts `{version,note_id}`, locks the owned destination, rejects foreign/non-source inputs and stale versions, and retains a shared-note key plus a provenance/fallback snapshot including `note_body`; new attachments do not insert a disconnected body copy into authored document text. Create-and-add deliberately uses separate durable requests: a created document survives append failure. Mobile `createDraft({title})` returns the staged record and validates a non-empty title up to 255 code points; `createNote` returns its staged record for continued editing. Both use the existing atomic SQLite staging path.

Source-notebook provenance remains stored even though quotations are omitted from the notebook UI. References use source hashes/locators and stable note UUID keys rather than nested platform-specific integer IDs, preserving UUID migration behavior. `Document.open_passage_id` is a client-only navigation hint, not a new API field or persisted progress write. Missing/legacy locators open the source without inventing a passage.

Mobile highlight removal retains `metadata_json.removed = true` for migration/recovery; readers/search hide those records. Web uses the existing DELETE route. Legacy API/replay source-level notes remain compatible. Full acknowledgement is still required before migration enables sync. See [API](../api.md).

## Implementation notes

React uses Tiptap/ProseMirror; Flutter uses Flutter Quill and a Markdown serializer. A safe explicit parser builds editor documents from the same supported body subset on both platforms. User HTML, image/link syntax and unsupported content enter as literal text, never active embeds. Browser schema/paste excludes links, images and HTML attributes; native external rich clipboard paste is disabled. No preview/editor fetches remote content. The persisted representation stays portable and rendering handles serializers' escapes/entities/italic conventions. Editor undo/redo is supplied by the editing engine; it does not undo an already persisted save/copy.

Reader draft buffers are separate from saved annotation records. Source-note editing remains explicit. Notebook navigation uses existing passage IDs; no text/extraction/locator rewrite is introduced. Native destination-picker state owns its text controller through the dismissal animation, avoiding disposal during pending widget rebuilds. Retry retains the created destination.

## Validation

Web regressions cover visual styles/toggling without visible markers, no body rewrite on mount, literal HTML, Unicode source anchors, blank FAB after save, explicit editing, passage-scoped unsaved buffers, note-only notebooks, direct passage navigation, save-and-create-and-add, multi-document copies, retained destinations on append failure and existing conflict behavior. Flutter widget checks cover the visual controller/styles, literal content/no rewrite, blank FAB after saving, notebook content/tap, and destination retry without duplicate creation. Shared `fixtures/note-formatting.json` tests verify the same readable content and inline marks. Real SQLite tests check returned draft/title, invalid titles, multiple destinations, reference/body retention and conflicts with no backend transport. Existing backend ownership/subscription/migration suites remain applicable.

## Limitations

Native device keyboard, IME, accessibility, gestures and clipboard acceptance remain manual release checks; widget/analyzer success is not native acceptance. The new native editor/plugin dependencies require rebuilding the native app. Web currently includes editor dependencies in the main production bundle (Vite reports a size advisory).

Supported portable formatting includes bold, italic, strike, inline code, headings 1–3, flat bullet/numbered lists and quotations. Tables, images, active links, arbitrary fonts/colors and full CommonMark are outside scope. Imported non-default ordered-list starts/nesting are not fully represented by the native editor. Unsupported syntax remains literal on load; canonical serialization after edits may escape it. Search indexes the stored representation. There is no autosave, bibliography formatter, collaboration or DOCX export. Body limit remains 100,000 characters and migration size bounds remain unchanged.


## Mobile reflowed source selections — 2026-10-16

The mobile reader can show reflowed PDF/TXT prose and hide discretionary soft hyphens; see [reading](reading.md). Selecting the visible text still creates notes/highlights with the exact original source substring and exclusive code-point offsets. The UTF-16 display selection is mapped before creating a locator, checking an existing highlight or saving a note through the FAB/context menu. This preserves backend/local exact-text validation and existing annotations across migration. A quotation spanning a removed line division deliberately includes that original division in its stored provenance; copying from the reading text uses the reflowed display.

No API, database or source-reference shape changes. Unit tests verify mapping across CRLF, hidden hyphens and emoji; a widget regression verifies saving the exact original quotation and locator without backend traffic or source rewriting. Existing local domain tests remain applicable. Ambiguous physical breaks and unmapped PDF font glyphs are documented reader limitations; the original PDF is always retained.


## Shared note editing and independent duplicates — 2026-10-16

Keep the existing source-notebook notes dropdown. Its Edit action now opens **Edit note**, with a visual **Note text** editor and no document-title or reassignment fields. Only actual writing documents retain their title and authored-document editor. The note editor explains that changes affect every attached document. Drafts display attached notes separately from authored prose, with **Edit note** and **Duplicate for this document** per attachment. Source notes also offer an independent duplicate action. Mobile's independent duplicate preserves the editor's current content without saving it into the original.

Each non-draft note has immutable `metadata_json.note_key` (UUID). A document attachment stores that key in its existing `metadata_json.references[]` item, alongside its source locator and historical `note_body`. New attachments leave the quotation on the canonical source note instead of duplicating it in the destination. Clients resolve the key against the user's canonical notes and render the current body; no fan-out body rewriting is required after subsequent edits. New attachments leave `draft.body` as authored prose. Attaching the same key to a destination twice is idempotent after the normal version check. Editing a source note submits only `{body,version}`; sending a title for a non-draft note is rejected. Sources, source relationships, original files and annotation offsets are unchanged.

**Duplicate** creates a new note ID and fresh UUID, preserving content and source provenance. It does not mutate or rename the original. When invoked for a specific attachment, it atomically creates the copy and replaces only that destination reference's key; all other attachments retain the original key. Both source-note and destination-document versions are checked. Copies can then be edited globally across their own attachments, independently of the original. Backend requests require authentication, an active cloud subscription and ownership of all involved records. Mobile anonymous operation stays local with no backend/AI/telemetry calls. UUID metadata survives full snapshot migration and acknowledged integer-ID remapping; sync/version conflict behavior remains in force.

Existing unkeyed snapshots are resolved only when one source note uniquely matches their stored body and provenance. Before that note is edited or duplicated, known references acquire its key, preserving their original `note_body`, quotation, and raw historical document body. Rendering suppresses only an exact historical auto-appended block and displays the shared note separately. When explicitly saving authored document text, the prior raw body is retained in `metadata_json.legacy_body`; source quotation/reference snapshots remain stored. `legacy_embedded` tracks the old auto-appended presentation. Arbitrary user-written text is not searched/replaced by note edits.

Unidentifiable/ambiguous legacy copies remain visibly labelled historical copies with their saved text; `historical_only` prevents ambiguous copies from drifting to a different note after a candidate is edited or deleted. No identity is guessed and nothing is deleted. A missing/deleted canonical note likewise falls back to the retained snapshot. Historical snapshots are not the current note body and should not be used to render a linked live note when the canonical note is available. Old clients that only display raw draft bodies must be upgraded for live attachments. Cloud changes become visible on the other device after normal successful sync/refresh; this change does not add live push collaboration. Conflicting edits remain explicit, and migration must still be fully acknowledged before sync switches on.

Validation: mobile domain tests cover one note attached to multiple drafts, shared edits, exact provenance, independent per-document duplication, stale-version rejection and legacy adoption without body rewriting or transport. A widget regression opens a note from a document, verifies no title field, edits content and observes the refreshed attachment. Web regression edits one attached note in two documents, duplicates one attachment and verifies independent content and preserved authored prose. Backend tests cover global identity/provenance, duplicate atomicity, stale versions, non-draft title rejection, foreign note/destination rejection, missing attachments, subscription/authentication denial, legacy adoption and shared identities surviving migration. Validation completed: Flutter analyzer clean; all 64 mobile, 38 web and 63 backend tests passed. Web build/lint, source formatting and `git diff --check` passed. Vite retains its existing bundle-size advisory. Native keyboard/gesture and cross-device deployment acceptance remain manual checks.


## Compact source references — 2026-10-16

Source-related notebooks and writing documents show only note content plus **See reference**. The reference is collapsed by default in document displays and editors, including the reader's note drawer. Web expands the selected reference on demand; mobile presents a dismissible reference dialog. Both offer Go to passage when the canonical local/owned source is available and Open original for a valid HTTP(S) original URL. Source-notebook mobile entries retain direct source navigation via their compact button and note tap. The existing notebook dropdown remains unchanged.

New mobile/backend document attachments retain `note_key`, user-note fallback body, source title/URL/hash and passage locator, but do not copy `quoted_text` or any source passage into the destination body or reference metadata. The canonical source note retains its exact verified quotation and offsets for annotation validation, reference inspection, migration and recovery. Clients resolve that canonical reference on demand; missing/deleted canonical notes still retain a source link/locator and user-note snapshot. Existing source originals, annotations, reference quotations and raw historical document text are not deleted or rewritten by opening this UI. Exact historical auto-appended blocks remain hidden by the existing authored-body presentation; unrelated user-written text is preserved.

No new routes/schema or authorization changes. Anonymous mobile opens local references without a backend/AI/telemetry request; opening an external original is a separate user action. Shared editing and independent duplication remain unchanged. Existing migration payloads containing quotation snapshots remain accepted and preserved. This refines [decision 011](../decisions/011-shared-note-attachments.md).

Validation covers a mobile writing document showing note-only content, explicit reference reveal, navigation to the exact source passage, unchanged document body and retained canonical quotation. Web tests cover collapsed references in both document and note editor, explicit reveal/collapse, source-notebook passage navigation and shared-note editing. Mobile domain/API regressions assert new attached metadata omits `quoted_text`, body remains authored text, and canonical source provenance is retained. Validation completed: all 65 mobile, 39 web and 63 backend tests passed; Flutter analyzer, web build/lint, source formatting and `git diff --check` passed. Native device visual/gesture acceptance and external URL launch remain manual checks.

## Notes while turning pages — 2026-10-16

Mobile page-turning mode reserves horizontal swipes for page navigation and opens notes only through the floating button. The selection context menu retains copy/highlight actions; use the floating button to create a selection note. With no selection, the note anchors to the first visible page fragment (up to the existing 20,000 source-code-point cap). Existing notes and editing remain in that drawer. Vertical scrolling retains its previous gesture/context-menu behavior.

Both readers share selection handlers. Page fragments add their UTF-16 display start before mapping through `ReaderText`, preserving exact raw quotations, Unicode code-point locators and source hashes even after hyphen removal or on later pages of one passage. No annotation API/schema or stored note migration changes. Widget coverage saves a note from a reflowed later-page selection and checks its exact original span, retained source text and zero transport. Cross-page selection and native gesture/accessibility acceptance remain limitations; see [reading](reading.md).

## Optional repeated page margins — 2026-10-16

The global mobile header/footer controls in [reading](reading.md) filter display text only. `ReaderText` composes omission and reflow mappings so selection-based notes/highlights in either reading mode retain exact raw quotations and source code-point offsets. Existing annotation identity, source hash, See reference text, APIs and migration data are unchanged. Turning filtering off restores margin text, including material referenced by existing notes. A widget regression saves a note after hiding a PDF header and verifies its exact raw quotation/offsets, unchanged passage and zero transport; unit coverage also crosses an omitted interior span. Hidden source text cannot be selected directly until the relevant option is disabled. Detection can misclassify repeated edge prose; see reading limitations.


## Contextual mobile note drawer — 2026-10-16

The reader note button now uses the standard 56 dp floating-action size (previously 40 dp). The sliding drawer follows the reader's selected light/paper or dark theme, including surfaces, text, editor border and active formatting controls. **All source notes** sits at the top, with compact tappable previews for notes anchored to the current or visible extracted passages. The preview list scrolls within a bounded height so it does not push the editor behind a long list. An empty position shows **No notes at this position**. The redundant source-title heading and source-notebook explanation are removed.

Below that list, opening the floating button starts **New note** (or restores that anchor's unfinished new buffer). Selecting a saved preview fills the editor, marks the selected preview and enters **Editing note** with an **Update note** action. Saving changes the existing note/version; it does not create a duplicate. **New note here** returns to creation and asks before discarding unsaved edits. Switching to a saved preview preserves the unfinished creation buffer for reopening. **See reference** is absent for new notes and remains available while editing a saved note. Save/update and Add to document remain at the drawer bottom with keyboard insets.

Implementation/contracts: `positionNotes` filters the already source-scoped note records by current/visible passage IDs in scrolling and page-turning modes. The explicit current passage is included during indexed-jump layout handoff. Context is passage-level: notes elsewhere within a very long visible passage can also appear. Legacy notes without locators and notes at distant passages remain intact and accessible in the full source notebook. The drawer subscribes to position changes without rebuilding the reading body. Per-anchor/per-note buffers, frozen raw quotation/locators, shared-note UUIDs, source originals, API/data shapes, update version checks, authorization/subscription gates and migration acknowledgement are unchanged. Anonymous operation remains local with no backend, AI or telemetry calls.

Validation: light/dark and scrolling/page-mode widget regressions verify button size, theme/surface inheritance, top-list order, nearby-note filtering, empty positions, blank creation mode, hidden new-note reference, explicit editing/update labels, existing identity/version/provenance retention, distant notes preserved, unfinished creation-buffer restoration and zero transport. Existing reader and domain suites cover exact source anchors, update conflicts, shared attachments and local/cloud boundaries. Native-device keyboard, gestures, visual contrast and accessibility acceptance remain manual checks.

Verification result for this drawer update: Flutter analysis reported no issues, all 88 mobile tests passed, and `git diff --check` passed. These checks do not establish native-device acceptance.

## Mobile selection notes and visible range marks — 2026-10-19

Select text in the extracted reader to retain native actions (including Copy) alongside **Highlight** / **Remove highlight** and **Add note**, in both vertical and page-turning modes. Add note freezes the exact selected source quotation before opening the existing editor; saving creates a normal source note. The floating button and passage-level notes remain available. Saved highlights and note ranges appear yellow directly in the text. Notes also show an amber comment symbol in the adjacent gutter; tapping it opens that same note for updating. Nearby symbols share a menu so overlapping notes remain individually reachable. These notes remain in All source notes, source notebooks, search and writing-document attachments through the existing note identity/flows.

Contracts: no new API, SQLite schema, note type or highlight dependency. The existing `metadata_json.source_reference` retains exact raw quotation, source hash and `{passage_id,start,end}` with exclusive Unicode code-point bounds. Creating a selection note does not need a separate persisted highlight: the note's range supplies its display mark, so removing a standalone highlight cannot remove its note. `ReaderText.displayRange` projects saved source intervals to visible UTF-16 ranges, accounting for emoji, reflow and filtered margins; clipping is display-only. Hidden-only and invalid bounds have no display mark; records remain preserved and available in the notebook. Existing passage-wide locators naturally mark their whole saved range. Originals, annotations, backend ownership/subscription checks and full migration acknowledgement are unchanged. Anonymous mobile requires no transport.

Implementation: `ReaderAnnotations` composes overlapping annotation/search spans without inserting symbols into selectable/copied text. A 32 dp gutter keeps note controls separate from source text. Markers at nearby lines group into a menu. Page measurements and search line navigation use the same reduced text width. A multi-page annotation is marked on each visible fragment; selection cannot span separate page widgets. Page-mode drawer swipes remain disabled, while explicit menu/marker taps now open it. This supersedes the earlier FAB-only page-mode note restriction; see [decision 015](../decisions/015-mobile-selection-annotations.md).

Validation: widget regressions exercise the actual selection-menu items in both modes, preserve Copy/Highlight, save the raw reflowed Unicode quotation, check the visible mark, reopen the saved identity from its symbol and assert unchanged source data and zero requests. Projection tests cover hidden-only/invalid ranges, emoji, removed hyphens and line divisions. Overlapping note controls preserve every selectable character and open the chosen note. Existing real SQLite/domain, reader, note attachment and cloud authorization/migration regressions remain applicable.

Limitations: marks belong to extracted text, not original PDF coordinates. Native Android/iOS long-press, clipboard, keyboard, accessibility and visual acceptance still require device checks. Symbols are compact and nearby notes require a menu selection; there is no cross-passage/page selection or note autosave. Existing editor discard confirmation remains in force when starting a selection note with an unsaved buffer.

Verification: all 115 mobile tests passed, including existing SQLite/domain regressions; after final menu/color refinements, all 26 focused selection/reader/search/drawer tests passed. Flutter analysis reported no issues. Existing backend WorkspaceTest/SubscriptionMigrationTest passed 46 tests with 264 assertions, covering unchanged ownership/subscription and migration boundaries. `git diff --check` passed. These results do not establish native-device acceptance.

## Discoverable note deletion — 2026-10-19

Mobile exposes **Delete note** through a trash icon on each reader-drawer preview, beside the saved-note editor actions, in source notebook entries and in the standalone note editor's app bar. Opening a note from Home, a document attachment, a reader range symbol or a notebook leads to an editor with the same deletion action. A new, unsaved note has no delete action of its own. Both mobile reading modes support deletion. Web offers explicit Delete note actions in its reader and document note editors as well as its existing note cards; writing-document deletion retains its separate label.

Every deletion asks for confirmation, explaining that the canonical note leaves source/reader/note lists while writing documents retain their existing historical copies. Cancel keeps the note and editor buffer. Success refreshes lists, checkpoints and range symbols, removes that note's session buffer and returns its reader editor to creation mode (or closes its standalone editor). Other notes, unfinished creation buffers, independent highlights, authored document prose, sources and original files remain unchanged. Errors keep the note/buffer available with a visible retryable error. A highlight saved separately can continue marking the same text after a note is deleted.

Contracts/implementation: `WorkspaceRepository.deleteNote` validates the current local version and edit mode, adopts legacy attachment identities, and stages a versioned `deleted_at` tombstone. SQLite retains the complete note identity/body/provenance for snapshot reconciliation but excludes deleted notes from `all`, `get` and search. New mutations still use the complete UUID snapshot path, without introducing a legacy delete outbox operation. Migration includes every tombstone and requires full acknowledgement before switching to sync. FastAPI validates the note tombstone timestamp, resolves owned live/deleted identities, checks the cloud version before deleting a live note and acknowledges repeat deletions idempotently. An unchanged stale live-device snapshot receives the existing cloud tombstone; a conflicting edited snapshot is rejected without resurrecting the note. Existing direct web `DELETE /notes/{id}` and subscription/ownership gates remain unchanged. Anonymous deletion makes no backend, AI or telemetry calls. See [decision 016](../decisions/016-note-deletion-tombstones.md).

Validation covers real SQLite note/search removal, exact source/highlight/provenance preservation, retained historical document snapshots, stale local versions, write rollback, migration edit blocking and complete cloud acknowledgement without resurrection. Mobile widgets cover confirmation/cancel, both reading modes, deletion retry, buffer retention/reset and editor return. Web regressions cover confirmation/cancel, editor cleanup, historical attachments and failed-delete retry with unsaved content retained. Backend tests cover migrated tombstones, repeat acknowledgement, stale-device resurrection rejection, version conflicts, foreign-note rejection and expired subscriptions.

Limitations: there is no trash/recovery UI or undo action. Deletion is a logical tombstone, not a claim of immediate physical erasure from SQLite/cloud recovery storage. Existing historical attachments are retained rather than deleting authored documents or their saved snapshots. Migration conflicts retain both versions under the existing recovery workflow; a dedicated snapshot conflict-merge UI remains unavailable. Android/iOS native confirmation, gestures and accessibility require device acceptance.

Verification for deletion: all 121 mobile tests, all 49 web tests and 49 backend WorkspaceTest/SubscriptionMigrationTest tests (304 assertions) passed. Flutter analysis, web production build/lint, source formatting and `git diff --check` passed. The web build retains its existing large-bundle advisory. Native-device acceptance is still outstanding.

## Local dictation into explicit-save editors — 2026-10-20

The source-note and writing-document visual editors offer a microphone action. Verified on-device recognition produces editable text in a dialog; confirmation inserts literal text at the editor selection with formatting/undo preserved. Existing explicit Save still creates/updates the ordinary canonical note. Source quotations, code-point locators, note keys, attachments, tombstones and version conflicts retain their contracts. Unsupported recognition/permission leaves typing available; recording stops on background/disposal and before workspace/migration changes. No recording file, new note schema or backend route is introduced. SQLite/editor tests cover confirmation versus persistence and exact retained provenance; native privacy/device acceptance remains pending. See [audio](audio.md).

## Reader Text note / Speak note actions — 2026-10-20

The reader's floating note button now expands to Text note (the existing drawer) and Speak note (speech-only capture). The selection toolbar also offers Speak note with the exact selected quotation/code-point locator. The latter immediately starts inline capture using the global Settings dictation language, with Finish/Discard and no preliminary modal or per-note language selection. After capture ends, an editable transcription modal offers Accept/Discard; Accept saves the reviewed text directly through `createNote`. Failed writes retain the edited transcript for retry. This supersedes the earlier noneditable capture flow. Saved transcriptions are ordinary canonical text notes, editable afterward in the existing note editors. Markdown punctuation is stored as literal authored prose. Source hashes/quotes/locators, `note_key`, shared attachments, originals and synchronization/version rules remain unchanged. No original recording is retained.

Save failure keeps the recognized text for retry without a duplicate note; stale source/workspace changes reject save rather than reattach a guessed anchor. An unfinished typed-note buffer is not replaced by starting voice capture. Tests exercise FAB choices, selected anchors, no pre-save editing, later canonical edits and retained transcript on failed save with backend transport forbidden. Native recognition still requires supported on-device assets/permissions; use Text note when unavailable. See [audio](audio.md) for contracts and limits.

## First-open source-note anchor — 2026-10-21

A new text note can be saved on the first drawer opening even while reader preferences/checkpoint restoration is pending or a long source header keeps passages outside the viewport. The reader initializes its current passage from available passages synchronously and falls back to the first available passage when opening a new note without a current match. Previously this early-open path left `noteLocator` null and disabled Save despite a nonempty body until the drawer was reopened.

Empty notes remain disabled. Existing selected quotations and paged visible selections still take priority; original code-point offsets, quote text, note keys, persistence/version rules and API contracts do not change. Sources without extracted passages still cannot fabricate a passage-anchored note. The regression delays restoration, enters text through the text-input channel, saves on the first opening and verifies the stored quotation locator, with backend transport forbidden. Existing drawer checks cover typing enablement and update/buffer behavior in both modes/themes. Native keyboard acceptance remains a device check.

## Reference-only mobile notes and readable highlights — 2026-10-22

Adding a note to selected text or the current passage preserves its exact source reference and gutter note button, but no longer paints that range yellow. Only explicit highlights, search matches and the currently spoken range paint text. Existing notes and their quotations/locators remain intact, including whole-passage fallback anchors; no migration or record rewrite occurs. This supersedes the note-range coloring in ADR 015. Explicit overlapping highlights still paint their own ranges and removing one preserves the note marker. Both scroll and page modes use the same renderer. The highlight quotation cards use a dark background in dark mode to retain text and action contrast.

Document export distinguishes authored content/notes from numbered references and includes standalone highlights when references are enabled; see [privacy and export](privacy-data.md). No backend, subscription, schema, migration or source-locator contract changes. Selection widget regressions assert reference-only note rendering and marker navigation in both reader modes. Device selection/accessibility and contrast acceptance remain manual checks.

## Mobile writing-document and source-notebook deletion — 2026-10-23

Writing-document rows offer Export document and Delete document; writing editors also expose Delete document. Confirmation explains that the document and its attachments disappear while canonical source notes and other documents remain. Existing `deleteNote` version checks, migration edit guard and `deleted_at` snapshots now also apply to `metadata_json.kind=draft`; cancellation and failed writes retain the editor and unsaved buffer.

Deleting a source/file also removes every linked canonical note and its derived source notebook. The confirmation explicitly warns about the original, notes, notebook and highlights; historical copies already attached to other writing documents remain there. Source deletion is an atomic local transaction and an owned cloud cascade; see [decision 021](../decisions/021-mobile-source-and-writing-document-deletion.md). No note-key, quotation, locator or attachment schema changes. Durable deletion markers retain synchronization identities and are excluded from normal lists/search. Tests cover draft isolation, source cascade, original removal, local rollback, stale versions, migration guards, cloud ownership/subscription checks and stale-device resurrection. Native-device acceptance and secure physical erasure are not established.

## Readable exported notes — 2026-10-28

Document exports now place each labelled reference directly after its note/highlight, replacing the final References section. PDF and Word-compatible RTF distinguish references with smaller, indented grey text; Markdown uses blockquotes and TXT indentation. PDF adds a title/heading hierarchy, margins, spacing and page numbers. The read-only projection preserves note bodies, source locators, shared-note resolution and references-off filtering. See [document export behavior, contracts, validation and limitations](document-export.md) and [decision 024](../decisions/024-adjacent-export-references.md).


## Transient guided-reading focus — 2026-10-28

Guided reading reuses source selection, note gutter actions and code-point locator mapping. Its active sentence/line is blue, with contrasting foreground in light/dark themes. It temporarily takes visual precedence over overlapping yellow highlights/search marks; moving the guide reveals saved highlights again. Focus is display-only: stepping, playback, layout changes and resume never save highlights or modify note ranges, quotations, passage text or source files. Selecting text or opening a note pauses guided playback before using the existing annotation flow. See [guided reading](reading.md#guided-reading--2026-10-28) for pace, local metadata, verification and limitations. Widget regressions cover color overlap/restoration and source/note retention; real-device selection/accessibility acceptance remains outstanding.

## Mobile note previews — 2026-10-30

Home now shows a plain-text body preview for recent non-draft notes, with a localized Empty note fallback, instead of Untitled note or a legacy title. Writing documents keep their titles in Documents. This is a display-only change: all existing titles, bodies, references, UUIDs and locators are preserved. Home and SQLite/widget regressions check previews and preservation while switching the interface language. See [interface language](interface-language.md) for the four supported languages, implementation, validation and limits.

## External-source notes and editor usability — 2026-10-30

Mobile now also creates notes in a source notebook without importing the work. Manual page/chapter references remain distinct from verified passage locators. Paper-source notes share the same attachment/edit/deletion/export paths as imported-source notes. Source notebooks use full-width cards with wrapping labeled actions; visual editor tools scroll horizontally to preserve writing space. Workspace editors protect unsaved text and offer Save and add to document. See [external sources](external-sources.md) for behavior, additive data contracts, validation and limitations; this supersedes passage-only note creation for these mobile sources.

## Keyboard-aware mobile writing — 2026-11-02

The reader drawer keeps a dedicated, expanding writing viewport and fixed save/attach actions above the keyboard. Notebook previews scroll independently and collapse while the keyboard is visible; Hide keyboard restores the overview. A compact heading identifies new/edit mode during typing, and the source title remains visible. The visual editor adds a word count, a keyboard-dismiss action, a softer writing surface and spacing, while preserving its existing formatting, undo and dictation controls.

Writing documents show an Attached notes count that opens a scrollable sheet with references, editing and independent duplication. Attachments no longer reserve a fixed 240 pixels below the writing area. Opening the overview preserves unsaved authored text; returning from a shared-note edit refreshes its content. Saved note editors hide secondary explanatory/duplicate controls while typing.

Implementation: the reader editor expands inside a bounded Column rather than following notebook previews inside one ListView. Only the drawer consumes its keyboard inset; standalone editor screens use Scaffold resizing and pass keyboard visibility to the reusable editor because Scaffold removes the consumed body inset. The editor/controller is retained through these layout changes. No database, API, Markdown, UUID, locator, attachment or explicit-save contract changes; no transport is added. Word counts use whitespace-separated visible text, not Markdown syntax or language-specific tokenization.

Validation: keyboard-inset widget regressions cover 390×844 viewports, light/dark themes and paged/scrolling readers, checking the writing viewport and Save remain above the keyboard, controller/selection and unsaved text survive, notebook previews return, and saves preserve source provenance without transport. Document tests cover typing with an attachment, opening its sheet, reference navigation and refreshed shared edits. Native Android/iOS keyboard animations, predictive text, IMEs and accessibility still require device verification.

## Dismiss note actions from the text — 2026-11-10

When the reader's note button exposes Write/Speak actions, tapping outside that
action group, including directly on source text, closes it. A TapRegion handles
outside pointer events without consuming text gestures; inside taps still open
the existing note drawer or dictation flow. Back and the close button remain
available. No note is created by dismissing the menu. There are no API, SQLite,
UUID, Unicode locator, original-file or transport changes, and no new
architectural decision. Widget validation checks outside dismissal, subsequent
note opening and unchanged source/notes with zero backend calls. Native selection
and accessibility behavior still require Android/iOS device checks.
