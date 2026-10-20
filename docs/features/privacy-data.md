# Privacy, export, deletion, and metrics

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
