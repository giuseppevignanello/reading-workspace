# 017 — Local native listening and transcript-only dictation

Date: 2026-10-20. Status: implemented baseline; native-device acceptance pending.

## Decision and scope

The founder approved the [audio audit](../plans/phase-2-audio-audit.md) and then explicitly deferred cloud audio generation. Implement native installed TTS and verified on-device STT through narrow Kotlin/Swift Flutter channels, without new third-party packages, provider SDKs, billing products, model downloads or backend endpoints. Optional neural models remain an evaluation branch after native benchmarks and licensing review; they are not installed or selected by this change.

Native direct speech is not an audio-file generator. Android `TextToSpeech` and iOS `AVSpeechSynthesizer` own playback and sentence progression. Android has a private media-playback foreground service/session; iOS uses the spoken-audio session and remote command center. Lock-screen metadata uses the application name rather than source titles or quotations. Background operation remains subject to OS limits and real-device validation.

Dictation uses Android's dedicated on-device recognizer on API 31+ (installed-locale support verification on API 33+) and Apple's `SFSpeechRecognizer` only with on-device support and `requiresOnDeviceRecognition=true`. No generic Android recognizer, remote recognizer fallback, microphone HTTP endpoint or recorder-file API exists in this implementation. iOS SpeechAnalyzer is a future adapter enhancement; retaining the existing iOS 15 minimum does not require it. Missing assets/permission/support leave typed notes available.

## Provenance and persistence

`SpeechChunk` composes existing `ReaderText` display/reflow/margin maps with conservative sentence segmentation. Native engines receive display text; immutable original passages, exact quotations, exclusive code-point locators and hashes remain authoritative. Current sentence highlighting is transient. Word-level precision is not promised. Pause/resume deliberately restarts the current sentence on both platforms, avoiding guessed callback offsets on older Android engines.

Device metadata `audio_position:<document-uuid>` stores version, content hash, passage ID and sentence start in original code points. `audio_preferences` stores version, locale, selected installed voice per locale and rate. These are workspace-local metadata, separate from visual reader checkpoints, synchronized bookmarks, note identities and the migration manifest. No SQLite schema change or cloud API change is required. Stable document UUIDs survive full migration acknowledgement and integer-ID remapping. Stale source hashes invalidate audio resume instead of guessing a new anchor.

Dictation first pauses listening, uses volatile capture only, replaces interim hypotheses rather than appending duplicates, and presents editable text. Confirm inserts literal text into the selected rich-editor range with undo/formatting retained. Existing Save persists the canonical Markdown text note with the existing source reference, `note_key`, versions and attachment semantics. Speech never overwrites quotations with dictated text or autosaves a note. Background/disposal cancels dictation; account/mode/migration boundaries stop engines and drain local audio-position writes before the workspace changes. Playback does not automatically resume after recording.

## Consequences and validation limits

No cloud-text consent screen or speech provider policy is introduced. Just-in-time OS microphone/speech permissions and EN/ES/IT local-processing copy remain necessary for dictation. Saved transcript text follows existing note export and explicitly enabled Pro sync rules; audio does not enter those contracts.

Dart unit/widget/real SQLite tests, complete mobile regression suite and an offline Android debug build verify implementation-level behavior. iOS syntax/project-resource validation is not iOS compilation. Samsung/iPhone airplane-mode, egress/storage inspection, locale availability, lock-screen/headset/focus, latency/WER and thermal/battery acceptance remain outstanding. OS/OEM speech-service behavior cannot be certified by an app HTTP mock. See [audio feature](../features/audio.md) for current limitations and device procedure.

Rollback hides the reader listening/microphone controls and disables the native bridge/service. Ignore additive metadata; do not drop databases, rewrite locators, delete originals/notes/history or enable generic AI generation. Cloud audio remains deferred.

## Follow-up decisions — global language, direct capture and background ownership

The founder requested a Home-style two-action reader FAB: Text note opens the existing drawer; Speak note and the selection toolbar's matching action capture speech-only and save a canonical text note directly. The direct-save dialog has no editable transcript or locale picker; the installation's `dictation_language` preference is chosen in Settings, and ordinary note editing remains available after save. Existing editor-insertion dictation is a separate editing affordance. Failed saves retain transcript; source/workspace hashes are checked before persistence, with originals/locators unchanged.

Normalize OEM locale tags before native voice/recognizer matching. List same-language installed voice variants with their real locale and exact region ranked first. A dedicated Android on-device recognizer that reports `ERROR_CANNOT_CHECK_SUPPORT` may recognize directly, as on API 31–32, without substituting a generic service. Explicit unsupported/missing locales still fail safely. TTS engine refresh after settings/retry must not reset a currently active background session just to enumerate voices.

Android media service, rather than the activity, owns playback. Activity destruction detaches UI and stops capture but does not stop that service. A bounded normal partial wake lock supports sentence transitions with the screen off; release it on pause/stop/error/completion/service loss. Session UUIDs prevent activity-recreation callback collisions. Startup arms account-boundary cleanup without initializing speech, ensuring a new Flutter activity can stop an existing native session before changing users. Native notification controls remain available; automatic reader UI reattachment after activity recreation is deferred. This is an implementation decision, not real-device acceptance evidence.


## Superseding follow-up — immediate capture, editable acceptance and engine inventory

The founder now requests Speak note to start immediately, then an editable transcription modal with acceptance after speech ends. This supersedes the previous no-edit direct-save decision. The existing capture state is embedded inline in the reader; a separate review-only instance owns editing/acceptance and cannot start the microphone. Global language, exact frozen source anchor, workspace/source validation, retryable canonical save and no recording persistence remain unchanged. Editor-insertion dictation keeps its separate flow.

Enumerate offline voices from every installed Android TTS engine and bind playback by engine-plus-voice identity. Samsung/Google can have separate installed voice stores, so checking only the default engine is insufficient. Preserve offline/not-installed filtering. Do not refresh engines during active playback. Previously saved voice identifiers can fall back to the first eligible voice without deleting other preferences or source data.

Do not gate dedicated Android local recognition on optional support inventory. Start `createOnDeviceSpeechRecognizer` with the requested normalized language and handle authoritative runtime errors on all API 31+ versions. `EXTRA_PREFER_OFFLINE` is defense in depth and never justifies using a generic recognizer. A device without the dedicated local service remains unavailable; distinguish that from missing TTS packages. No automatic assets/model install or remote fallback is approved. Hardware reproduction of the reported Samsung issue remains pending.
