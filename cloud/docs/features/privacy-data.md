# Privacy, export, deletion, and metrics

## Python and independent-project update — 2026-10-23

Current behavior: this feature's cloud paths run in Python and require owned authenticated/subscribed access. The mobile application is a separate standalone project with no backend, AI, billing or telemetry calls; earlier upgrade/sync descriptions below are historical future-integration contracts. No local originals, sources, annotations, stable UUIDs or pending recovery snapshots are removed by the project split.

Contracts/implementation: preserve `/api/v1` entity JSON, source hashes and Unicode code-point locators; web CSRF uses `/api/v1/auth/csrf`. Cloud implementation now lives in `backend/workspace/` with SQLAlchemy/Alembic and a Python worker. Original encrypted cloud files are explicitly transferred using a read-only source importer; new `rw_*` tables do not overwrite previous tables. The native purchase dependency and mobile network implementations were removed. Mobile owns its reader, SQLite, fixtures and documentation independently.

Validation: current Python domain/authorization/import tests, web regressions/build/lint and mobile SQLite/widget/analyzer results are recorded in [testing](../testing.md) and [status](../status.md). Earlier dated test counts and framework-specific implementation names below describe historical versions, not acceptance of the rewrite. Live providers, PostgreSQL production roles, native devices, large-library scaling and actual data cutover remain separate acceptance. See [decision 022](../decisions/022-python-and-independent-projects.md).


## User behavior

Free mobile stores and processes this feature locally without an account or backend call. Cloud/web access requires an active subscription; see [local-first](local-first.md), [subscriptions](subscriptions.md) and [migration](local-cloud-migration.md). Local export includes originals and annotations; cancellation never deletes device content.

Private content is isolated by account; export returns readable JSON with source relationships. Original files are separately downloadable. Account deletion removes database records, sessions/tokens, and stored files. Users opt into AI.

## Contracts and implementation

Approved server-side privacy architecture; RLS runtime role, tenant context, encrypted originals, private/no-store responses, content-free aggregate usage counters with monthly HMAC pseudonyms. Metrics have event counts, not URLs/titles/text/notes/chats. AI token usage stays in private user counters.

Detailed payloads and errors: [API reference](../api.md). Shared decisions: [architecture](../architecture.md).

## Validation

Cross-user API tests, encrypted-file ownership tests, export/deletion tests, PostgreSQL missing-context/read/write checks.

## Limitations and future changes

Production TLS, volume/object/backup encryption, key management, access audit, provider agreements, and retention are operator responsibilities. Backup deletion follows retention rather than instant selective purging. Telemetry event coverage is an initial subset; no analytics SDK or administrator content browser exists. Paid billing is not enabled.

When extending this feature, preserve ownership, source provenance, and durable retry/conflict behavior; update this document and the relevant tests with the new contract.

## Cancellation and recovery

Free mobile never sends telemetry or source content to the service. Subscription mode is private server processing, not end-to-end encryption. Local ZIP export is independent of authentication. Explicit cloud export/recovery/deletion are available without an active subscription, and cloud account deletion requires verified cancellation of an external renewing subscription. Device caches survive cancellation/sign-out and are isolated by workspace/account. The 90-day recovery/purge policy is documented under [subscriptions](subscriptions.md); automatic destructive scheduling is disabled.

## Local mobile speech boundary — 2026-10-20

Cloud audio generation is deferred: no speech provider, cloud-text opt-in, cloud audio endpoint or speech billing meter is introduced. Dictation requests OS microphone/speech permission at use, requires on-device recognition and never falls back to cloud transcription. Application capture uses volatile buffers, with no recording file or audio export/cache. Transcripts are reviewed and inserted into an unsaved editor; explicitly saved text follows the existing note export/sync rules. Playback notifications expose the app name rather than source titles. Workspace/mode changes stop engines and drain audio-position writes. The implementation includes code/Flutter privacy guards; OS/OEM egress, storage, crash and device acceptance remain unverified and must be measured before release. See [audio](audio.md) for contracts and limitations.

The reader's Speak note path displays a noneditable transcription and saves it directly as an ordinary text note; edits happen afterward. Its language is an installation-wide secure-storage tag, not account content or telemetry. Android now retains native listening across activity/background transitions with a bounded playback-only wake lock, while microphone capture still cancels on background/disposal. Optional language-query failure can use the existing dedicated on-device recognizer; it never enables generic/cloud recognition. No new processor, provider consent, audio file, model download or cloud endpoint is introduced. Actual OS/OEM egress and storage verification still requires device testing.

## Per-document mobile exports — 2026-10-22

Sources of every type (PDF, EPUB, text and captured articles), source notebooks, individual notes and writing documents can be exported locally as PDF, DOC (Word-compatible Unicode RTF), UTF-8 TXT or Markdown. Use the source reader/library menu or the writing document/note editor's Export document action. Export reads saved content; save pending editor changes first. Include references and highlights is enabled by default and can be switched off for notes-only output. Sources also offer optional full extracted source text. Originals are retained, including when export is cancelled or fails; ZIP workspace recovery export remains available separately.

Exports separate Document/Note/Highlight sections from a numbered References section. Notes link to reference numbers; references include exact quotations and the PDF page number when available, otherwise the one-based source passage position plus the original passage ID/character locator when needed. Highlight-only records are included in source exports with references enabled; removed highlights are excluded. Draft exports resolve current shared-note content using the existing stable key and retain historical fallback bodies for deleted notes. They do not add unrelated highlights from attached sources. References-off output omits quotations, locators and standalone highlights. Authored prose is retained in writing-document exports.

Implementation: `DocumentExport` creates a read-only projection from the active workspace's SQLite records. `pdf` renders offline with bundled OFL Noto Sans; no font/content/network downloads occur at export time. DOC uses escaped Unicode RTF with a `.doc` filename and an explicit compatibility label, not binary Word 97/DOCX. All formats retain the supported stored Markdown body as readable text; rich layout, embedded source images and original PDF typography are not reproduced. PDF glyph coverage is limited by the bundled font (including some emoji/non-Latin scripts); very long PDF lines are bounded for pagination. Original files remain available in workspace ZIP exports. Native document-provider save/cancel behavior and Word import compatibility require device/application acceptance.

API, ownership, subscription, source-reference/Unicode locator, SQLite and migration contracts remain unchanged. Export is available without authentication or an active subscription and never enables cloud access or sync. Automated tests cover notes-only filtering, standalone/removed/unrelated highlights, page/character references, live shared-note resolution/historical fallback, Unicode TXT/MD/RTF and multi-page PDF generation. Backend authorization behavior remains covered by existing unchanged suites.

## Explicit mobile file and document deletion — 2026-10-23

Mobile source menus now offer Delete file and notes instead of Archive; the reader Settings exposes the same action. Confirmation states that deleting a source removes its cached original, canonical notes, highlights and notes notebook. Writing documents have a separate Delete document action that preserves source notes and other documents. Historical copies in independently authored documents remain and are disclosed before confirmation. Cancel performs no mutation; failed local transactions retain the source, notes and original bytes.

No new routes or schema are required. Existing DELETE documents/{id} now cascades through owned notes/highlights/progress and removes the stored original; subscribed snapshot reconciliation accepts source/highlight deletion markers with existing UUID/version checks. Local deletion performs no backend call, stops audio, waits for active local extraction, clears resume metadata and atomically marks the workspace dirty. Normal reads/search hide deletion markers; full raw snapshots preserve them until acknowledgement to prevent resurrection. Tombstone payloads, migration history and backups may retain content under existing retention rules; there is no restore UI or secure-erasure claim. Source URLs/files outside the application's storage and previously exported copies are unaffected.

Validation covers local original removal/cascade/rollback and draft independence, plus cloud cascade, foreign/stale/expired-subscription rejection and stale-device reconciliation. Device deletion flows and operational backup/object-store retention remain manual checks. See [decision 021](../decisions/021-mobile-source-and-writing-document-deletion.md).

Verification for this update: all 190 mobile tests and the 51 backend Workspace/SubscriptionMigration tests (334 assertions) passed; Flutter analysis, Python linting and diff whitespace checks passed. This is automated regression evidence, not native-device or operational erasure acceptance.
