# Privacy, export, deletion, and metrics

## Optional local voice assets — 2026-11-02

The voice manager downloads public models from GitHub only after **Download
voice**. GitHub sees ordinary download connection metadata; no document, note,
source/workspace identity, recording or generated audio accompanies the request.
Inference and playback have no network fallback. Models live outside workspace
content/backups and can be removed independently. Temporary generated WAVs are
bounded to current/lookahead segments, removed after drained session cleanup and
cleaned after process death on the next synthesis start. Existing originals,
annotations, stable UUIDs and recovery snapshots are unchanged. OS backup/device
encryption and real-device egress have not been certified. See [audio](audio.md).

## Complete local backups — 2026-10-28

Settings now exposes complete local ZIP export/import and reopening previous workspaces. The obsolete synchronization status screen and account wording have been removed. Import validates before activation, restores into a separate database transaction, preserves the previous workspace and always stays local. New exports include raw saved records, original bytes, UUIDs, locators, checkpoints, recovery metadata, retained operations, theme/audio preferences and pending shares. Legacy v1 ZIP import is supported with its originally exported data. The active workspace is exported separately from other retained workspaces; credentials and unsaved text are excluded. ZIPs are readable and limited to 256 MiB. See [local backup](local-backup.md) and [decision 026](../decisions/026-local-workspace-backups.md) for the versioned format, validation and device limitations. Historical service-specific sections below describe older contracts, not mobile UI actions.


## Standalone mobile update — 2026-10-23

Current user behavior: this feature runs entirely in the mobile project without a backend, account, subscription, AI, billing or telemetry request. Article capture contacts only the original site. Cloud/account/upgrade descriptions in older sections below are historical future-integration contracts, not available actions.

Implementation/contracts: Flutter and SQLite retain the same original files, source representations, annotations, Markdown bodies, code-point locators, stable UUIDs, tombstones and local preferences. Old active/account databases reopen locally. `WorkspaceApi` has no request construction and always rejects transport; sync and old background deliveries are no-ops. The local immutable snapshot format remains available for recovery, while uploading/applying cloud acknowledgements is deferred. There is no dependency on a cloud checkout or parent fixture directory.

Validation: 178 local SQLite/widget tests and clean Flutter analysis cover the standalone app, including blocked transport with old active entitlements and preservation of existing notes/snapshots. Earlier dated platform/cloud verification below describes historical versions. Native signed builds, OS speech/share/network behavior and future API integration require separate acceptance. See [standalone architecture](../standalone.md).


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

## Editable Android export filenames — 2026-10-28

The filename remains editable in Android's system save dialog for PDF, DOC, TXT and Markdown exports, including notes. The generated bytes are retained until destination selection and written directly to the returned URI; no second rename is performed. The selected format supplies an explicit MIME type. Empty generated content is rejected before opening the picker, cancellation performs no write, and stream/open/write failures reach the existing Export failed message. Completion follows stream flush/close. Original document titles, notes, references, UUIDs, source locators, SQLite and API/subscription contracts are unchanged; all processing stays local.

Implementation: `saveDocumentExport` uses the Android `DocumentExportSaver` method channel and retains FilePicker on other platforms. See [decision 023](../decisions/023-android-renamed-document-export.md). Regression tests cover generated PDF/RTF/TXT/MD content passed intact with MIME types, a renamed returned URI, cancellation, empty output and provider errors. These channel tests do not establish native provider acceptance: verify on Android by changing the suggested title in the system picker, saving and reopening each format, then testing cancellation and failed destinations. Native process death is not resumable; retry from the preserved source. A provider may leave a partial destination after a failed write.

Validation for the filename fix: all 12 export tests and 19 local-first/repository tests passed; Flutter analysis and diff whitespace checks passed; the debug Android APK compiled successfully. System-picker rename/reopen acceptance on a physical Android device remains unverified.

## Explicit mobile file and document deletion — 2026-10-23

Mobile source menus now offer Delete file and notes instead of Archive; the reader Settings exposes the same action. Confirmation states that deleting a source removes its cached original, canonical notes, highlights and notes notebook. Writing documents have a separate Delete document action that preserves source notes and other documents. Historical copies in independently authored documents remain and are disclosed before confirmation. Cancel performs no mutation; failed local transactions retain the source, notes and original bytes.

No new routes or schema are required. Existing DELETE documents/{id} now cascades through owned notes/highlights/progress and removes the stored original; subscribed snapshot reconciliation accepts source/highlight deletion markers with existing UUID/version checks. Local deletion performs no backend call, stops audio, waits for active local extraction, clears resume metadata and atomically marks the workspace dirty. Normal reads/search hide deletion markers; full raw snapshots preserve them until acknowledgement to prevent resurrection. Tombstone payloads, migration history and backups may retain content under existing retention rules; there is no restore UI or secure-erasure claim. Source URLs/files outside the application's storage and previously exported copies are unaffected.

Validation covers local original removal/cascade/rollback and draft independence, plus cloud cascade, foreign/stale/expired-subscription rejection and stale-device reconciliation. Device deletion flows and operational backup/object-store retention remain manual checks. See [decision 021](../decisions/021-mobile-source-and-writing-document-deletion.md).

Verification for this update: all 190 mobile tests and the 51 backend Workspace/SubscriptionMigration tests (334 assertions) passed; Flutter analysis, Python linting and diff whitespace checks passed. This is automated regression evidence, not native-device or operational erasure acceptance.

## Explicit outgoing document sharing — 2026-11-19

Document share actions hand only the user-selected generated export to the OS
share sheet. No automatic upload, backend transport, account integration or
background delivery is added. A destination app chosen by the user may send or
store the exported contents under its own permissions. Temporary readable export
files remain in the app cache for delayed readers; staging copies older than
24 hours are cleaned on the next share, with OS/plugin cache retention separate.
Originals and workspace records are preserved. See [export behavior, contracts,
validation and device limits](document-export.md#download-or-share--2026-11-19).
