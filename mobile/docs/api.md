# Local data contracts

## Dictation readiness — 2026-11-02

Android local `dictate({session, locale})` returns `{awaitsReady: true}` after
queuing recognizer startup. Only the session-tagged `dictationReady` event marks
capture ready; it may precede the method reply. Duplicate, completed and stale
events cannot restart capture. A 45-second readiness wait expires with native
cancellation. Current iOS also returns `{awaitsReady: true}` and emits readiness
after appending its first nonempty input buffer (2026-11-10). Null replies retain
legacy synchronous semantics. Existing
transcript/final/error events, note storage and blocked backend contracts remain
unchanged. See [decision 041](decisions/041-dictation-readiness.md).

## Local voice failure lifecycle — 2026-11-03

Downloaded startup publishes session/index-scoped playback_synthesis on failure
before native Stop cleanup. Cleanup Stopped cannot erase that failure; terminal
failed sessions ignore late events. Explicit retry uses a fresh session. Local
model/first-WAV startup and native missing-WAV waits are bounded at 120 seconds;
OS voice startup remains 15 seconds. Method/event shapes and persisted data are
unchanged. See [decision 042](decisions/042-local-voice-startup-failures.md).

## Downloaded local voice assets — 2026-11-02

No new backend route or SQLite content schema is introduced. The additive local
speech methods `listenFiles({session,count,index,voice,rate,sleepMinutes})` and
`audioFile({session,index,path})` use the existing channel and session-tagged event
stream; `audioRequest` asks Flutter for a missing local WAV at an index. Native
paths are restricted to private `reading-voice-*` temporary directories, WAV
extension and files of 45–8,000,000 bytes. Local `local-piper:<versioned-pack-id>`
voice IDs are distinct from OS voice IDs. Existing event/index semantics and
code-point audio-position metadata remain authoritative. A separate application
support manifest holds each installed public model's version, SHA-256 and file
sizes; models and temporary audio are absent from custom workspace ZIP backups.
Only explicit asset downloads use HTTPS; there is no text/audio inference route.
See [audio](features/audio.md) and [decision 039](decisions/039-downloadable-local-reading-voices.md).

This app currently has no operational cloud API client. All `WorkspaceApi` entry points reject before HTTP; no endpoint or credential setting enables it. Local SQLite stores entity JSON, exact original bytes, source hashes/passages, Unicode code-point locators, stable UUID note keys, relationships, versioned tombstones and recovery snapshots. `body` remains the supported Markdown string. Future server integration must use a versioned HTTP contract and full acknowledgement before synchronization, with original content/annotations preserved. See [standalone](standalone.md).

## External bibliographic sources

Local `documents.type = external` identifies a source without bytes/extraction. `has_file = false`; optional author and `metadata_json.citation` describe the source. Its canonical notes use ordinary `document_id`/`note_key` identities with `source_reference = {kind: external, source_uuid, title, author, citation, location}`. Manual `location` is not a passage locator or quotation; no `content_hash` or fabricated range is generated. Save/append/version checks, source deletion tombstones and complete backups use the existing machinery. The independent cloud API uses the same provenance fields for direct creation, but mobile has no enabled HTTP adapter and external-source snapshot migration is deferred; see [feature contract](features/external-sources.md) and [decision 031](decisions/031-external-source-notebooks.md).

## Mobile-local inline links and artwork — 2026-10-30

New HTML/EPUB passage `links` entries add integer `start` and exclusive `end` Unicode code-point bounds, beside `text`/HTTP(S) `url`. Bounds refer to the passage text before display transformations. Legacy `{text,url}` remains readable. `documents.featured_image` optionally contains `{src?,alt,data?,origin?}`; `data` is a saved PNG/JPEG/GIF/WebP data URI and manual selections use `origin: manual`. Full local backup and immutable recovery rows retain both fields. Manual artwork edits increment document version while preserving text/hash, locators, original bytes and UUIDs. Record/image limits and extraction behavior are documented in [capture](features/capture.md). These are local record extensions, not new HTTP routes or a claim that the independent cloud migration validator accepts them; mobile backend transport and sync remain disabled.

## Local MOBI representation — 2026-10-30

Mobile accepts `.mobi` in addition to PDF/EPUB/TXT; local documents use `type: mobi`, the existing filename/file hash/original bytes contract and `pN` extracted passages. HTTP(S) links use Unicode code-point ranges. No schema migration or backend request is introduced. This is a local-only extension; future cloud import must version/validate acceptance of this type before enabling synchronization. See [capture limits](features/capture.md#local-ebook-formats--2026-10-30).

## Local document-open receipts — 2026-11-18

No HTTP contract changes. The private `com.quolivra.app/share_inbox` channel's
`pending` result accepts existing Android `{id,text}` and new Android/iOS
`{id,path,filename}` document receipts. `acknowledge({id})` removes one receipt
and its staged copy after SQLite import. `changed` is a notification hint;
startup/resume reread durable storage. Source JSON optionally retains
`local_open_delivery_id` for receipt replay deduplication; it is not a source UUID
or locator. Original bytes are limited to 100 MiB, while expanded-format and
backup limits remain independent. Staged deliveries are outside workspace ZIPs.
