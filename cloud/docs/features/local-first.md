# Free local reading

## Python and independent-project update — 2026-10-23

Current behavior: this feature's cloud paths run in Python and require owned authenticated/subscribed access. The mobile application is a separate standalone project with no backend, AI, billing or telemetry calls; earlier upgrade/sync descriptions below are historical future-integration contracts. No local originals, sources, annotations, stable UUIDs or pending recovery snapshots are removed by the project split.

Contracts/implementation: preserve `/api/v1` entity JSON, source hashes and Unicode code-point locators; web CSRF uses `/api/v1/auth/csrf`. Cloud implementation now lives in `backend/workspace/` with SQLAlchemy/Alembic and a Python worker. Original encrypted cloud files are explicitly transferred using a read-only source importer; new `rw_*` tables do not overwrite previous tables. The native purchase dependency and mobile network implementations were removed. Mobile owns its reader, SQLite, fixtures and documentation independently.

Validation: current Python domain/authorization/import tests, web regressions/build/lint and mobile SQLite/widget/analyzer results are recorded in [testing](../testing.md) and [status](../status.md). Earlier dated test counts and framework-specific implementation names below describe historical versions, not acceptance of the rewrite. Live providers, PostgreSQL production roles, native devices, large-library scaling and actual data cutover remain separate acceptance. See [decision 022](../decisions/022-python-and-independent-projects.md).


## User behavior

Android/iOS open directly into an anonymous library. No login, subscription, API URL or backend connection is needed to read imported content, annotate it, create/edit notes, organize collections/tags, search, track progress or export. This mobile experience is free forever. Web requires an account and an active cloud subscription.

Save a link to persist its URL before extraction. The device contacts the original site and parses the article locally. A failed download leaves a retryable source. Already downloaded articles and PDF/EPUB/TXT files remain readable offline. No local action calls FastAPI, sends telemetry or invokes AI. Fetching a new article requires access to its source website.

Import stores the original bytes and document record in one SQLite transaction before attempting extraction. TXT uses UTF-8; PDF uses the bundled pdfrx engine; EPUB follows the package spine. Scanned PDFs preserve the original but may have no extractable text. DRM/encrypted EPUB is unsupported. Existing notes/highlights never depend on successful extraction. New passage annotations start from selectable extracted text. Documents collects notes by source and supports empty writing drafts, reference-preserving note copies and full-text editing locally; see [annotations](annotations.md). Re-selecting a highlight toggles it off without deleting originals or linked notes.

Settings → Export local data and original files creates a ZIP containing `workspace.json` and `files/<document-id>.bin`. The JSON includes records, source text, metadata, relationships, locators and progress. File IDs link originals to their documents; rename `.bin` to the recorded source extension when opening manually. Export does not contact the backend. Keep exports outside the app before removing the app/device storage. ZIP restore UI is not implemented.

## Contracts and implementation

`LocalStore` schema version 2 stores records, files, FTS, metadata and stable per-record UUID identities. Anonymous installations use `reading_local.db`; earlier authenticated caches can be opened locally on upgrade. Account-bound caches stay separate from newly created anonymous workspaces on sign-out. Existing caches are preserved, not erased on subscription expiry.

`WorkspaceRepository` defaults to `local`; `WorkspaceApi.backendEnabled` defaults to false and rejects transport before HTTP. Release HTTPS validation happens only when cloud communication is explicitly enabled. Local edits mark records dirty for future reconciliation. `LocalContent` uses pure Dart reader_mode/html, archive/XML and SHA-256. It never calls a content-extraction service. RevenueCat is configured only from an explicit upgrade/store-management action.

Bounds: article downloads 2 MiB, four redirects; file imports 20 MiB; EPUB 2,000 entries, 100 MiB declared expanded size, 2 MiB per entry, 1,000 chapters. HTML is converted to structured text/passages; scripts and unsafe links are excluded. EPUB contents are read in memory, never extracted to filesystem paths.

## Validation and limitations

Additional SQLite tests verify highlight toggling, source references, copying notes into multiple drafts and edit conflicts without backend transport. Real SQLite FFI tests verify zero backend transport for local edits/search/files/export and expired leases, original-file export, stable identities, EPUB order and article sanitization. Native PDF extraction, store plugins, share extensions and signed release binaries still need Android/iOS device acceptance. SQLite is app-private and relies on platform/device encryption; it is not encrypted with SQLCipher. Background execution is best effort.

## Startup and capture preferences — 2026-10-19

Mobile still starts anonymously without a backend connection. An interrupted active reading session can open directly into its locally available source; otherwise startup shows Home. A new shared URL takes priority over the previous reader. Installation-wide light/dark appearance restores before the main interface and applies across local/account workspaces without synchronizing any content or preference.

Home's add menu exposes existing document import and Save Link. URL persistence is acknowledged independently from extraction; pending URLs and interrupted article jobs survive reopening. Exact shared URLs reuse an existing local source without replacing its annotations. Reading-session metadata uses the existing SQLite stable UUID identity, while appearance and the serialized pending-share queue use existing secure storage. No new dependencies, account requirement, backend/AI/telemetry call, source schema or migration acknowledgement change is introduced.

See [reading](reading.md#application-appearance-and-active-session-restoration--2026-10-19) and [capture](capture.md#immediate-mobile-capture-and-share-visibility--2026-10-19) for behavior, contracts, tests and limitations. Real SQLite and full-workspace widget regressions exercise these flows with backend transport forbidden. Native-device acceptance remains outstanding.

## Home presentation — 2026-10-20

Anonymous Home now uses the same content-first hierarchy as web: optional resume cards, recently saved sources, and optional recent notes. An empty library shows Save a link and Import file actions using the existing local capture/import flows. No account, backend, AI, telemetry, source storage or migration changes accompany the refresh. The existing add menu remains available. See [organization and Home design](organization-search.md#home-and-workspace-design--2026-10-20) for navigation, implementation, validation and limitations.

## Local speech — 2026-10-20

Installed offline voices and verified on-device dictation are available without an account/subscription. Audio actions do not enable backend transport, billing or telemetry. Anonymous startup does not probe/download speech assets. Original recordings are not saved by app code; only explicitly saved transcript text becomes a normal note. Optional neural downloads and all cloud audio remain deferred. New position/voice settings use local metadata, not content sync or a schema migration. Tests forbid backend traffic during listening/note integration; actual OS-engine offline/egress behavior still requires device acceptance. See [audio](audio.md).

Global dictation language is now an installation secure-storage preference, selected once in Settings and reused for every spoken note without backend configuration. The reader offers Text note / Speak note; the speech-only option saves a regular editable text note directly while retaining no recording. EN/ES/IT installed voice matching tolerates OEM locale notation; system settings/voice refresh remain explicit. Background listening uses native media playback and a bounded playback-only Android wake lock; microphone capture still stops in the background. Device acceptance remains pending; see [audio](audio.md).
