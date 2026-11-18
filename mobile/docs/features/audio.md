# Local mobile listening and dictated text notes

## Buffered paragraph transitions — 2026-11-16

Downloaded voices prepare one additional native WAV player while the current
segment plays, reusing it at the next boundary when ready. Arrival of a buffered
file also triggers preparation. Pause, stop and seek release the prepared
player; only one extra player is retained. Generated WAVs retain up to 40 ms of
near-silent padding on each edge; internal pauses are preserved. No extra
network, source data or position-contract changes are introduced.

Validation covers silence trimming and the existing local buffer/session tests;
Android compilation and Swift parsing check the native changes. Audible timing,
quiet phonemes and background behavior still require physical-device acceptance.
This reduces preparation and model-padding gaps; it does not guarantee gapless
output or eliminate waits when synthesis has not finished.

## Supertonic numeric speaker references — 2026-11-16

Settings → Audio settings now exposes Supertonic's original numeric speaker
references (`sid 0` through `sid 9`) when the shared Supertonic 3 int8 pack is
installed. The pack is one shared archive for Italian, Spanish, Catalan and
English. Piper voices remain available as the lightweight alternative. The
same Audio settings page is reachable from global Settings and reader settings.

The archive is downloaded only after an explicit foreground action, pinned by
byte count and SHA-256, expanded atomically, and stored outside workspace data.
Before the first download, the app shows a localized ethical-use notice and
requires the user to confirm acceptance of the Supertonic model conditions.
Cancelling or dismissing the notice does not start a download. The notice
points to the retained model license and notices in the voice manager.
Playback loads one Supertonic engine at a time in the existing two-thread CPU
worker and passes the selected language and numeric speaker ID to sherpa-onnx. Existing
documents, source text, annotations, UUIDs, code-point locators, saved audio
positions, native media controls and mobile-only boundaries are unchanged.

The Supertonic archive is about 129 MB compressed and has a higher bounded
installation allowance than Piper. A 4 GB phone remains a target, not an
acceptance claim: real Android and iOS tests must measure model-load peak RSS,
first-audio latency, sustained playback, thermal/battery behavior and memory
pressure. No platform acceptance or guaranteed real-time performance is claimed.
See [decision 052](../decisions/052-expressive-supertonic-reading-styles.md).

The native file-playback bridge accepts both `local-piper:` and
`local-supertonic:` voice identifiers. This is required because Supertonic
uses the same generated-WAV pipeline but has its own voice-ID namespace.

## Opening words and actual capture readiness — 2026-11-10

Android no longer waits for `checkRecognitionSupport` before every dictated note:
that optional inventory probe could delay microphone startup by up to 1.5 seconds,
during which speech cannot be captured. Capture uses cached inventory when available
and retains direct on-device language validation plus the existing same-language
regional retry. `onReadyForSpeech` remains the readiness boundary, as specified by
[Android](https://developer.android.com/reference/android/speech/RecognitionListener).

Previously iOS acknowledged Listening after `AVAudioEngine.start`, before observing
input. It now returns `{awaitsReady: true}` and emits `dictationReady` only after
appending its first nonempty input buffer to the on-device recognition request.
The first buffer is retained in the recognition stream. First-buffer notification
is session/request guarded and emitted once; late callbacks cannot open a new note.
See [Apple's input node documentation](https://developer.apple.com/documentation/AVFAudio/AVAudioEngine/inputNode).

Both platforms show preparation until capture readiness and request one light
haptic cue at that transition, without a sound that could enter the recording.
Speak at **Listening**; haptic support depends on the phone/settings. Failed haptic
feedback does not interrupt capture. Early/late readiness, duplicate/stale events,
full opening phrases and feedback failures are regression-tested with transport
doubles. No artificial delay, recording file, cloud recognition, schema, source
locator, note identity or playback change is introduced.

These code paths establish avoidable startup latency and premature iOS feedback,
not a reproduced OEM recognition failure. Physical Android/iPhone tests must verify
opening words across repeated cold/warm captures; audio spoken before microphone
readiness cannot be recovered. See [decision 045](../decisions/045-note-references-and-capture-readiness.md).


## Prominent, nonmodal audio waits — 2026-11-10

Opening Listen shows a bordered, rounded tonal status panel with an animated
spinner while installed offline voices are checked (including local language
detection). After Play the same panel explains voice preparation until native
playback starts, including subsequent segment waits. Existing English, Italian,
Catalan and Spanish messages wrap with accessibility text scaling. The panel is
above the controls within the bottom player, outside the reading viewport; it
does not overlay text, take focus or block reading gestures. When waiting ends,
it disappears and the reader regains that space. Pause, Stop and close remain
available during preparation. The player surface, top border and elevation also
separate the controls from the reading background in light and dark themes.

Implementation/contracts: `SpeechPlayer` shares one live-region status component
for existing `loading` and `ListeningState.preparing` states, with inventory
checking taking precedence. During local playback, `DownloadedSpeech` prepares
the current chunk plus six look-ahead chunks and emits the contiguous buffered
range. The player renders that range as a determinate buffer bar; pausing keeps
the same look-ahead worker active so the buffer can grow. Theme
`primaryContainer`/`onPrimaryContainer` colors, a primary border and
medium-weight text distinguish the wait from the player surface. No source,
UUID, code-point locator, original, annotation, cloud transport or dependency
changes. See [decision 044](../decisions/044-prominent-audio-waits.md).

Validation: focused widget regressions hold voice discovery pending and exercise
Play/Pause in all four languages, both themes, at 320px with 1.6× text. They check
persistent visible progress, live announcements, no overflow, controls below the
status and over 400px of unobscured reading height on a 740px viewport. Local
transport tests cover seven-chunk look-ahead, buffer progress, pause and stop.
Actual Android/iOS visual contrast, screen-reader announcements and audible
startup timing still require device acceptance. At extreme text sizes or short
viewports, the wrapping panel consumes additional reading space.


## Automatic audio follow — 2026-11-03

Listening enables **Follow passage** by default each time the player opens.
The scrolling reader keeps the current sentence/segment's first line in view,
including later sentences inside a single long paragraph. When that line leaves
the upper reading band, a short scroll brings it toward the upper quarter of the
text viewport. Already visible lines do not trigger movement. Page mode selects
the page containing the spoken segment, including seeks within the same passage.
Audio settings can disable follow for free browsing; enabling it during playback
immediately reveals the current segment. Paused, stopped, preparing and stale
native events do not request a new follow movement.

Implementation/contracts: `SpeechPlayer.onFollow` now passes `SpeechChunk`
instead of a passage ID. `SourceReader` projects its original code-point bounds
through the visual `ReaderText` map, preserving PDF speech/display differences,
then shares line measurement with search navigation. Indexed jumps materialize
distant passages; a generation check rejects superseded pending scroll requests.
No HTTP/native speech method, database, saved audio-position format, UUID,
source text, original file or annotation changes. Everything remains local.
See [decision 043](../decisions/043-audio-sentence-follow.md).

Validation: 52 focused tests passed across reader follow, search, controls,
native-event integration and local speech; Flutter analysis passed. New checks
cover emoji source offsets, long-passage forward/backward seeks, distant passages,
scroll/page modes, default follow, toggle behavior, stale/preparing/paused events,
unchanged source/annotations and zero backend requests.

Limitations: follow uses the existing sentence/bounded-segment events, not
word-level timing; very long segments at large accessibility sizes can exceed a
screen. It follows extracted text, not the original PDF page viewport. Real
Android/iOS visual smoothness, audible timing and lock-screen return behavior
require device acceptance. No cloud authorization behavior is changed.


## Piper startup and visible failures — 2026-11-03

Downloaded voices now have a bounded 120-second preparation window for cold
model loading/first synthesis and missing subsequent WAVs, on Android and iOS.
System voices retain the 15-second startup deadline. Preparing remains visible
until playback, cancellation or failure; this is not an estimated wait time.
Initial synthesis exceptions and timeouts now retain the retry explanation even
when native cleanup emits Stopped. Late callbacks cannot restart failed sessions;
Play explicitly retries. Errors appear before waiting for safe inference cleanup.

Implementation/contracts: DownloadedSpeech publishes playback_synthesis before
startup cleanup and suppresses its Stopped event. AudioCoordinator invalidates a
failed session before cleanup. Native WAV deadlines match local startup. No
channel shape, stored content/position, UUID, code-point locator, original,
annotation, dependency or transport changes. See [decision 042](../decisions/042-local-voice-startup-failures.md).

Validation covers cold startup beyond 15 seconds, bounded deadlines, synchronous
Stopped callbacks, slow cleanup, native failures, late events, explicit retry and
an initial model-load failure through the reader coordinator. These are simulated
regressions. The reported Android inference failure itself has no device trace;
audible phone playback remains unverified. Increasing a deadline does not fix
corrupt models, native runtime failures or unavailable audio output. iOS can end
background preparation earlier under its own lifecycle limits.

## Visible voice preparation — 2026-11-02

After Play, the reader footer shows an animated spinner and “Preparing the
voice… Playback will start shortly.” (localized in English, Italian, Catalan and
Spanish). It stays visible until native playback actually starts, and reappears
when a downloaded voice is waiting for the next segment. Pause and Stop remain
available. Playing, paused, stopped, completed and failed states remove it;
errors retain the existing retry explanation. A live region announces the status.
Voice inventory checking retains its separate message.

Implementation/contracts: `AudioCoordinator` uses its existing `preparing`
state. `DownloadedSpeech` maps native session/index-scoped `audioRequest` events
to a Dart `preparing` event while continuing local synthesis. Stale sessions are
ignored. No native method, HTTP API, database, UUID, source locator, original or
annotation contracts change; no inference or document transport is added.
See [decision 041](../decisions/041-visible-voice-preparation.md).

Validation: all 49 focused audio/widget/transport tests passed, covering delayed
playback, waiting between segments, stale callbacks, pause, stop, completion and
errors; `flutter analyze --no-pub` reported no issues. Real Android
and iOS rendering and audible timing still require device acceptance. The
indicator is indeterminate: it does not estimate synthesis duration or progress.

## Dictation startup readiness — 2026-11-02

Voice-note capture and editor dictation show **Preparing microphone… Wait before
speaking.** until the microphone is ready, then **Listening…**. Android previously
showed Listening immediately after `startListening` queued startup, before
`onReadyForSpeech`; speaking in that gap could lose the opening words. This fixes
that demonstrated UI timing defect, without establishing it as the sole cause
of the reported phone behavior. Begin speaking only after Listening appears.

Implementation/contracts: Android `dictate` returns `{awaitsReady: true}` and
emits `{type: dictationReady, session}` from its active recognizer's
`onReadyForSpeech`. Flutter accepts readiness before or after the method reply,
ignores stale/duplicate callbacks, and cancels a missing-ready session after 45
seconds following the reply. The two-minute capture deadline begins at readiness.
iOS keeps its existing acknowledgement after `AVAudioEngine.start`; legacy/null
replies retain that synchronous readiness meaning. Preparation, recording and
finalization have distinct states with EN/IT/CA/ES preparation instructions.
See [decision 041](../decisions/041-dictation-readiness.md).

No audio prebuffer, saved recording, dependency, HTTP route, schema, source text,
UUID, locator or annotation changes. Partial hypotheses still replace each other
and the final transcription remains editable before acceptance. Existing
foreground/permission/cancellation and strict local-only boundaries apply.

Validation: 48 focused Flutter tests passed across local speech, voice-note flow
and SQLite integration. New cases cover delayed readiness, readiness preceding
the reply, stale/duplicate events, timeout cancellation and preservation of a
complete opening phrase through partial/final results. These use injected speech
events, not real microphone recognition. Flutter analysis passed. Actual Android
recognizer startup latency and the reported lost words still require phone
acceptance; speech spoken before readiness cannot be recovered by this change.

## PDF speech line reflow — 2026-11-02

PDF listening now joins physical line wraps with spaces and rejoins line-end
hyphenation, including PDFium's U+0002 division marker. Sentence punctuation and
blank-line paragraph breaks still delimit narration. This applies immediately to
existing saved PDF passages as well as new imports, with both OS and downloaded
voices; no reimport is needed. Other document types retain their current speech
formatting, and the visual reader keeps literal PDF line breaks.

Implementation/contracts: `SourceReader.passageDisplay(forSpeech: true)` opts
only PDF audio into the existing `ReaderText` reflow/source map before
`SpeechPlayer` builds bounded chunks. Header/footer preferences apply to both
views. Highlights, selection starts and audio resume continue to address original
Unicode code points. No stored text, hashes, UUIDs, originals, notes, API/schema,
dependencies or transport behavior changes. See [decision 040](../decisions/040-pdf-speech-reflow.md).

Validation: speech regressions cover LF/CRLF/CR/Unicode separators, line-end
hyphens, PDFium markers, emoji, hidden margins and exact source projection.
Scrolling/page-reader regressions verify separate literal display and PDF speech
views, with TXT/EPUB/MOBI unchanged. The 55 focused audio/reader tests passed.

Limits: extraction order, columns, tables, OCR, page boundaries and ambiguous
hyphenated compounds are not reconstructed; reflow is heuristic. Genuine single
line breaks in verse/lists may be joined. Long sentences retain bounded splits.
No supplied failing PDF or audible Android/iOS acceptance was verified.

## Optional downloaded reading voices — 2026-11-02

Settings and Reader → Audio settings now offer **Offline reading voices**.
Download only the desired voices: Italian Paola, Spanish Dave, Catalan Ona and
English US LJ. Each downloads about 21 MB and occupies about 37 MB installed.
Download/install needs roughly 100 MB of temporary free space. No model is
automatically installed; only the shared runtime adds to the application binary.
Installed voices join the existing same-language reader picker alongside OS
voices. Language selection stays global; existing voice/rate/position preferences
are preserved. Installing a reading voice does not install dictation assets.

Downloads contact GitHub and its HTTPS release-asset hosts only after an explicit
foreground action. The catalog is bundled; opening settings, restoring sessions,
reading, dictating and old background tasks do not download anything. Documents,
notes and generated audio are never sent with downloads. After installation,
Piper inference and WAV playback run locally without internet, account or
subscription. There is no remote fallback. Download progress, cancel, retry,
removal, space estimates, voice credits and component licenses are provided.
Leaving the manager or backgrounding the app cancels an in-progress installation;
retry starts over.

Contracts/implementation: [decision 039](../decisions/039-downloadable-local-reading-voices.md)
defines the pinned catalog and file manifest. Local channel additions are
`listenFiles({session,count,index,voice,rate,sleepMinutes})`,
`audioFile({session,index,path})` and native `audioRequest` events. WAV paths must
be private, bounded local files. The native session starts before inference; one
worker/model with two CPU threads prepares current plus two future segments.
Reader segmentation is bounded near 400 UTF-16 units while source UUIDs, hashes,
exclusive code-point ranges, originals and annotations remain unchanged. Existing
audio metadata and dictation/backend contracts do not change. Custom backups
exclude replaceable voice packs and temporary WAVs. OS backup policies are not
certified by this change.

Validation: unit/widget and real archive tests cover explicit download, size/hash
verification, safe extraction, cancellation/retry, recovery, lookahead, seek,
stale callbacks, model release and source projection. All four voices generated
nonempty WAVs through the actual worker on macOS; these are host integration
results, not phone quality/performance acceptance. See [validation](../testing.md).

Limitations: one app-managed voice per language; no Kokoro, cloning, word-level
alignment, document rewriting or automatic chapter generation. A running native
synthesis call drains before cleanup. Android activity/Flutter-engine detachment
stops generated playback; ordinary screen-off/background playback uses the media
service while the engine remains alive. iOS implementation requires a real Xcode
build and device acceptance. Speed, RAM, battery, thermal behavior, offline egress
and long-session continuity on 4 GB phones remain unverified. Public distribution
also requires satisfying eSpeak NG GPL/source obligations documented in decision
039. Older no-model-download statements below describe the superseded baseline.

## External-source notebooks — 2026-10-30

Sources without files now expose **Speak note** directly in their notebook beside **New note**. Capture begins immediately with the existing global audio language and inline Finish/Discard controls. An editable transcription review precedes Accept, which saves an ordinary external-source text note. Discard saves nothing; failures retain the review for retry. Saved notes retain the source bibliography/stable UUID, can receive a page/chapter through Edit note, and can be added to writing documents. No audio is retained or transported, no fake passage locator is generated, and no storage/API/native speech contract changes. The existing editor microphone remains available. See [external sources](external-sources.md) for implementation, validation and device limitations.

## Standalone mobile update — 2026-10-23

Current user behavior: this feature runs entirely in the mobile project without a backend, account, subscription, AI, billing or telemetry request. Article capture contacts only the original site. Cloud/account/upgrade descriptions in older sections below are historical future-integration contracts, not available actions.

Implementation/contracts: Flutter and SQLite retain the same original files, source representations, annotations, Markdown bodies, code-point locators, stable UUIDs, tombstones and local preferences. Old active/account databases reopen locally. `WorkspaceApi` has no request construction and always rejects transport; sync and old background deliveries are no-ops. The local immutable snapshot format remains available for recovery, while uploading/applying cloud acknowledgements is deferred. There is no dependency on a cloud checkout or parent fixture directory.

Validation: 178 local SQLite/widget tests and clean Flutter analysis cover the standalone app, including blocked transport with old active entitlements and preservation of existing notes/snapshots. Earlier dated platform/cloud verification below describes historical versions. Native signed builds, OS speech/share/network behavior and future API integration require separate acceptance. See [standalone architecture](../standalone.md).


Status: native baseline with compatibility/global Auto update, 2026-10-21; **real-device acceptance pending**. Cloud audio generation is deferred by founder decision. This feature does not install models or change subscriptions. See [architecture decision 017](../decisions/017-local-native-audio.md) and [audit/task sequence](../plans/phase-2-audio-audit.md).

## User behavior

In the mobile extracted-text reader, tap **Listen offline** (headphones). Choose **Audio language · all reading and notes**, then **Auto · detect language**, a language reported by the installed offline voice/recognizer inventory, or **Choose another language** for a manual request, select a compatible voice, and Play. This setting is global across documents and workspaces. New installations default to Auto; existing explicit choices are preserved. Auto identifies the current reading segment locally, then selects a same-language installed voice with its actual locale. An uncertain detection or missing matching voice disables Play with an explanation; it never silently substitutes English. Playback controls precede settings so they remain reachable on short screens. Controls provide sentence previous/next, pause, stop, speed (0.75–2× subject to the OS engine), a sleep timer and optional Follow passage. The currently spoken sentence is highlighted without creating an annotation. Playback resumes at the last saved audio sentence for the unchanged source; selecting text and choosing Listen offline starts at that sentence instead. Visual scrolling/checkpoints and synchronized bookmarks remain separate. Listening continues while the app is backgrounded or the screen is locked through native playback/media controls. Close the player or deliberately leave the reader to stop audio. Dictation, unlike listening, stops in the background. While the player is open it occupies the reader footer in place of the ordinary position slider; notes and reader navigation remain available.

Pause/resume restarts the current sentence rather than guessing a word boundary. The sleep timer starts with each new playback request, including a seek/rate change. Reopening the player restores the global language and workspace-local voice/rate settings. The System speech settings button is retained; returning from it refreshes all installed engines and the language picker. Original PDF viewing is unaffected: narration uses available extracted text with the reader's existing reflow and margin filtering. Sources without readable text have an unavailable state; no OCR or source rewriting occurs.

The reader note button expands into **Text note** and **Speak note**, like Home's floating add menu. Text note opens the existing note drawer. Speak note starts capture immediately using the global language, with inline Finish dictation/Discard controls and no preliminary app modal. The OS may request microphone permission. On the final result (or Finish with a bounded final-result wait), capture ends and a modal shows an editable transcription. Accept saves a normal source-linked text note; Discard saves nothing. There is no per-note language picker. Select a source quotation and choose **Speak note** in the selection toolbar to use the same flow with that exact frozen anchor. Failed saves retain the transcription in the dialog for retry; cancel creates no note. Recordings are never retained.

Choose **Audio language · all reading and notes** in the reader audio panel or app Settings. The installation-wide `audio_language` secure-storage preference contains `auto` or a language tag and persists across notes, documents, workspaces and restarts; capture waits for it to load. Listening and dictation share this language choice, while reading voices remain separate from dictation assets. The picker combines installed TTS locales from all engines with installed recognition locales reported by Android; it does not label merely downloadable or online languages as installed. **Choose another language** permits an explicit locale even when the optional inventory omits it; it does not establish that its assets are installed. Reading still requires an eligible offline voice, and dedicated local recognition reports its own support errors. A saved manual choice remains visible if its engine temporarily disappears. Auto dictation requests Android 34+ on-device language detection/switching, restricted to installed recognition languages when reported. Engines may ignore those optional flags; choose an explicit language if switching fails. Older Android and the current iOS Speech adapter explain that an explicit dictation language is required. A failure offers **System dictation settings**, which opens voice-input settings rather than TTS settings. The existing writing/editing-editor microphone shortcut can still insert reviewed text into its explicit-save buffer; that is separate from the reader's direct-save Speak note flow. OS microphone permission remains just-in-time. Unsupported local recognition leaves the Text note route available. Listening pauses before dictation and resumes only on user action.

All local speech capabilities are free, including in anonymous and expired-subscription workspaces. They neither enable FastAPI transport nor initialize billing. There is no cloud voice, cloud transcription, allowance meter or cloud-consent flow. Downloaded/local neural models are not included in this baseline. Saved note text may sync only through the existing explicitly enabled subscribed workspace; microphone audio never participates.

## API and data contracts

No backend routes, HTTP clients, note types, billing entitlements or SQLite schema migrations were added. Existing note body/version, canonical `note_key`, `source_reference`, tombstones, shared attachments, original files and complete migration acknowledgement contracts are preserved.

Platform channels:

- `reading_workspace/local_speech`: `voices({locale?})` (omitting locale returns all installed offline voices), `detectLanguage({text})` (language tag or null), `dictationLanguages()` (installed recognition tags or an empty/unknown inventory), Android-only `speechStatus()` (local model/OS/API and availability, displayed only on capture failure), `listen({session,chunks,index,voice,locale,rate,sleepMinutes})`, session-scoped `pause/resume/stop`, `stopAll`, explicit `speechSettings({kind?})` (`dictation` opens voice-input settings; default opens TTS settings), `dictationAvailable({locale})`, `dictate({session,locale})`, `finishDictation({session})`, `cancelDictation({session})`.
- `reading_workspace/local_speech_events`: maps with a session token; playback `playing/paused/stopped/completed/error` includes sentence `index`; Android `dictationPermission` includes `active` while the OS permission activity owns the foreground; `transcript` includes text and final status; `dictationError` may include a content-free reason code for permission, missing assets, unsupported locale, no speech, audio failure or busy recognizer, never transcript/PCM/provider exception. Late events from replaced sessions are ignored. Native utterance generation IDs prevent stale completion advancing a new session.
- `voices` lists installed same-language candidates, exact region first; the picker displays each actual voice locale, and synthesis uses that locale. Android canonicalizes underscore/ISO-3 OEM codes (`eng_USA`, `ita_ITA`, `spa_ESP`) before matching and still excludes network-required/uninstalled voices. Android enumerates all installed TTS engines, including separate Samsung/Google voice stores. A voice may also supply a localized `languageName`. Locale normalization accepts whole legacy tags incorrectly stored inside an OEM `Locale.language`, in addition to ordinary ISO-3 language/country fields. Voice IDs are opaque `engine-package::native-voice` values and the picker includes engine labels. Playback binds the selected engine and voice; old cached single-engine IDs are treated as stale by the existing picker fallback. Installed engine packages are discovered without waiting on the default engine, each binding has a four-second deadline, and failed/hung engines or failed voice-list reads are isolated from working engines. Retry and return from System speech settings refresh all engines without interrupting an existing background session merely to query voices. iOS likewise lists same-language installed variants with exact locale first.
- Android recognition starts the **dedicated on-device recognizer** with the normalized globally selected locale on every supported OS version. Optional API 33+ `checkRecognitionSupport` inventory has a 1.5-second deadline and is a locale spelling/region hint, never an availability gate. Prefer the installed same-language tag (for example `it` instead of `it-IT`); on a pre-speech missing/unsupported locale error, a region-specific request retries the base language once. Empty, failed, unsupported or timed-out inventories still proceed with dedicated local capture. Picker probes are destroyed before starting capture so they do not compete for the recognizer. Recognition's own errors report missing assets/unsupported locales. `EXTRA_PREFER_OFFLINE` is additionally set; locality depends on `createOnDeviceSpeechRecognizer`, never that preference alone. There is no generic/server fallback or automatic download. `local_recognizer_missing` distinguishes absence of the dedicated service from TTS reading voices, which are a separate capability.

Workspace-local SQLite `metadata`, excluded from content sync/migration records:

```json
{"key":"audio_position:<stable-document-uuid>","value":{"version":1,"content_hash":"source-hash","passage_id":"p1","start":42}}
{"key":"audio_preferences","value":{"version":1,"rate":1.0,"voices":{"it-IT":"installed-voice-id"}}}
```

Actual metadata values are JSON strings. Source ranges use exclusive Unicode code points; display/native indices use UTF-16. `SpeechChunk.source` and `range` compose display-to-source projection without modifying stored source text. Audio position advances on native sentence-start/explicit navigation events, never on merely preparing the plan. Reopening after completion can repeat the final sentence. Invalid/stale metadata falls back safely. Voice/rate settings stay in their workspace; language is installation-wide and none of these settings changes server locale. Read `audio_language` first, then the legacy installation-wide `dictation_language`. If neither exists, preserve the first opened workspace’s valid legacy `audio_preferences.locale`; otherwise default to Auto. Never delete legacy metadata, source files or annotations. New voice/rate writes omit the superseded workspace locale. A current global choice always wins over old workspace values.

## Implementation notes

- `mobile/lib/audio/speech_text.dart`: bounded conservative sentence groups, abbreviation/decimal protection, surrogate-safe bounds and exact source projection using existing `ReaderText`.
- `audio_coordinator.dart`: session lifecycle, stale-event isolation, serialized position writes, error handling and stop/drain registration for workspace transitions.
- `native_speech.dart`: injectable local platform transport, initialized lazily by audio actions; no backend/provider dependency. Repository `localOnly/upgrade` and logout stop audio before switching mode/database. Application startup enables native boundary cleanup without probing voices or starting an engine, so account changes can also stop a service surviving activity recreation. Standalone repositories without a native session retain a no-op cleanup path.
- `speech_player.dart`, `speech_language.dart`, `dictation_language_setting.dart`, `speech_copy.dart`: global Auto/manual choice, installed-locale union/deduplication, local text detection, same-language/exact-region voice selection, reader controls, optional visual follow and EN/ES/IT audio copy. Text detection samples at most 4,000 Unicode code points from the current audio position, with a 0.5 native confidence threshold and bounded channel wait. Android API 29+ uses the OS `TextClassifier.detectLanguage` on a worker thread; iOS uses `NLLanguageRecognizer`. No provider, model/dependency download, classifier event logging, text persistence or cloud API is added. OS/OEM implementations still need egress/privacy qualification. Existing surrounding app UI is not fully translated by this change.
- `dictation_dialog.dart`, `widgets/note_editor.dart`: just-in-time permission, session-bounded dictation, replacement of partial hypotheses, editable transcript and plain-text Quill insertion after confirmation. Migration edit guard runs before opening capture; cancel/failed saves preserve existing editor/source semantics. Reader capture starts inline and hands text to a separate editable review modal only after microphone capture ends; Accept bypasses editor insertion and saves the reviewed text; its save callback verifies the original workspace/source hash and calls the existing canonical note repository. Markdown punctuation is escaped as literal authored text, independently of unchanged source quotations. Capture stops on background, route loss, native error or disposal. The Android permission prompt is a separate preparing state: its system activity must not cancel the pending request. Native capture waits for a visible activity after permission approval; cancel, disposal and the bounded preparation timeout still discard the request, and actual background microphone capture is stopped. Sessions are bounded to two minutes with a final-result timeout; preparing has a bounded timeout and cancellation.
- Android `LocalSpeech.kt`, `SpeechPlayback.kt`, `MainActivity.kt`: dedicated local recognizer, filtered native voices, direct synthesis, audio focus, noisy-route pause, sleep handler, private foreground playback service and MediaSession/notification. Service owns playback independently of activity destruction, while an activity detach cancels only microphone capture. A normal partial wake lock is held only during active sentence playback, refreshed with a 10-minute bound at sentence boundaries and released on pause/stop/completion/error. Service destruction pauses only its matching session and releases resources; session UUIDs avoid activity-recreation callback collisions. Service is not sticky and stops with task removal; notification text is localized and does not expose source titles. No microphone background service or always-on silent audio is used.
- iOS `Runner/LocalSpeech.swift`, `AppDelegate.swift`: installed voice enumeration, direct speech/delegates, spoken-audio session, interruption/route handling, remote commands, strict on-device Speech request and volatile AVAudioEngine capture. English/Spanish/Italian usage descriptions are bundled. Audio background mode is declared; no background microphone mode is added.

## Validation

New `local_speech_test.dart` covers Unicode/reflow/hidden-margin source quotes, bounded sentence segmentation, stale session events, preparation versus spoken progress, failed metadata writes, unsupported dictation, incremental transcript replacement and microphone cancellation on background.

`local_speech_integration_test.dart` uses real SQLite FFI, the actual Quill editor and an injected native transport. It verifies no note persistence before explicit save, unchanged source hash/quotation with canonical note identity, migration capture denial, narrow-screen player layout, separate audio/visual resume and zero backend transport. Existing reader/annotation/migration/local-first regressions remain applicable. Native calls in these Flutter tests are controlled doubles; they do not establish OS privacy/performance or store acceptance.

Verification for this implementation: full mobile suite (138 tests) passed; Android `:app:assembleDebug --offline` succeeded using Android Studio's bundled Java runtime; iOS Swift syntax parse and project/plist/localized-resource validation passed. Dart analysis passed with no issues; final evidence is recorded in [testing](../testing.md). No backend/web code or authorization contracts were changed, and no production/provider/model requests were used for validation.

## Limitations and device acceptance

- Android app floor remains the Flutter-resolved API 24; native dictation is unavailable below API 31. All API 31+ versions use dedicated on-device recognition with locale error handling, without the optional API 33 inventory gate. OEM engines may have language/session restrictions. No fallback model or automatic asset download is shipped: install system assets explicitly and retry, otherwise use Text note. Installed reading voices do not establish dictation availability. If Samsung does not expose a dedicated on-device recognizer, dictation remains unavailable under the local-only requirement; no bundled alternative model is installed.
- iOS floor stays 15. The older Speech API is used with strict local support checks; newer SpeechAnalyzer/asset-management integration is not implemented. The active host has CommandLineTools rather than Xcode, so no iOS typechecked build, simulator or phone acceptance is claimed.
- Devices must qualify installed voice/recognizer availability per locale, including airplane mode **and** network-enabled egress inspection. No generated audio cache or microphone recording is created by application code. OS-owned implementation details and third-party TTS engines still require actual-device review; app HTTP mocks cannot prove system-wide silence.
- Native playback owns sentence progression in the background, with lock-screen controls, but uninterrupted background execution, calls/headset routes, accessibility speech coexistence, sleep behavior, latency, WER, thermal and battery claims require real hardware. Samsung model/OS/access and iPhone testing are pending. Do not mark Phase 2A/2B device gates accepted yet.
- Sentence planning currently materializes the document's transient projections and sentence list on the Flutter thread before starting playback; only one native utterance is synthesized at a time. Very large documents need measured startup/memory/jank qualification and may require incremental/off-thread planning before release. This baseline does not claim the audit's performance thresholds are met.
- Auto reading selects one language for the current sampled reading segment when preparing/refreshing the player; continuous per-sentence mixed-language switching is not implemented. Short/ambiguous text, unavailable classifier models, unsupported device classifiers and API <29 require manual language selection. Android Auto dictation requires API 34+ and engine support; the OS may ignore language switching. The iOS 15 Speech adapter has no installed-recognition-asset inventory or spoken-language Auto mode, so it reports unknown inventory and requires manual dictation. TTS inventory never proves dictation support. Word timings, app-bundled neural assets, provider generation, audio export and advanced in-passage seek are not shipped. Source mapping is sentence/passage based, and deterministic segmentation is conservative rather than a complete linguistic parser.

Samsung acceptance checklist: install an offline EN/ES/IT voice/recognizer pack explicitly; use nonprivate TXT/EPUB/article/PDF fixtures; test airplane-mode listening, selection/follow, pause/seek/rate, screen lock/headset/call interruption, process restart/resume, dictation correction and explicit save. Inspect app/OS network and app temp/SQLite/export/logs after stop/cancel/permission denial/process kill. Confirm no original recording and no backend call; verify unavailable states with missing assets and older OS support. Record device/OS/engine/assets/build plus p50/p95 and failure rates under the audit protocol. Repeat on an iPhone before iOS acceptance.

## Language compatibility, direct voice notes and background update — 2026-10-20

New regression evidence includes global language persistence/restart/read-write races, actual EN/ES/IT voice locales, missing-asset explanations, the two-action FAB, direct save without editable transcript, selected exact source quotation, canonical editing afterward, retry after failed save, and continued playback across Flutter background/screen-lock lifecycle events. `android/speech-tests/SpeechLocalesTest.java` runs 16 assertions against the actual native normalization/matching helper with the bundled JDK and no new dependencies. Android hardware was not connected (`adb devices -l` empty), so these changes repair identified code paths but do not claim reproduction or device acceptance of the reported English/Italian failure.

The app lifecycle regression verifies that backgrounding does not issue a playback stop; it cannot verify Android power/OEM restrictions or physical lock-screen sound. Use the Samsung/iPhone checklist above for audible playback, interruption, headset/notification controls, battery and privacy acceptance. Force-stop, task removal and OS process termination are not uninterrupted-playback guarantees. Flutter activity recreation may leave native listening active with notification controls until a new UI session is started; automatic reattachment of that UI session is not implemented. No cloud inference, model download, billing product, backend route or source migration was added.

Current follow-up verification: **151 Flutter tests and 16 native locale assertions passed**, plus the Android offline debug APK build and Swift syntax check. No physical device was connected, so language availability and audible background/lock-screen playback still require Samsung/iPhone acceptance.


## Immediate capture and Samsung compatibility follow-up — 2026-10-20

This follow-up supersedes the earlier noneditable direct-save UX. Capture starts with one tap on Speak note, including selection-toolbar capture. Only after capture ends does an editable review modal appear; Accept persists the reviewed text with the frozen original anchor and existing source/workspace validation. Failed writes retain edits for retry. No note is persisted before acceptance, and no recording is stored. Existing editor-insertion dictation retains its separate explicit-save flow.

Android now queries all installed TTS engines rather than only the default engine. This fixes the code path that hid voices installed under a different engine, while still excluding network-required/not-installed voices. The recognition inventory gate was removed, leaving the dedicated local recognizer to report actual start/locale errors. This addresses identified compatibility defects, but the reported Samsung failure has not been reproduced here: no Android device is connected. Exact Samsung model/Android version and runtime error are requested for remaining device diagnosis. Listening in Italian and all-locale dictation still require hardware acceptance; installed TTS packages cannot guarantee local speech recognition.

Validation adds per-locale immediate capture tests (US/UK English, Italian, Spanish), inline cancellation, missing-recognizer explanation, bounded finalization retaining partial text, stale final-event isolation, editable acceptance and failed-save retry. Native locale tests retain 16 assertions against production normalization/TTS matching; obsolete inventory-matching code was removed. See [testing](../testing.md) for the completed run results. No API, schema, dependency, model, cloud or billing change.

The user reports installed Italian voices under both Samsung and Google, a possible Galaxy A20 (model/OS not confirmed), and the old “offline language pack is missing” error for dictation. This identifies the old inventory-gate/error path, not a verified missing TTS voice. Failed inline capture now displays local device/Android/API status to make the next report actionable. The status stays in the UI and is never transmitted or logged. Missing dictation assets copy explicitly distinguishes speech-recognition settings from reading-voice packages.

Completed follow-up verification: **157 Flutter tests and 16 native locale assertions passed**, Dart analysis clean, Android offline debug APK build passed, and whitespace validation passed. Test doubles verify app behavior, not OEM voice/recognizer operation. Previous 151-test evidence above predates this follow-up.


## SM-A145R compatibility and global Auto update — 2026-10-21

The reported device is now confirmed by the user as **Samsung SM-A145R, Android 15/API 35**, with Italian packs downloaded in Samsung and Google and all-language dictation failing. Device access is unavailable: ADB returned no devices and the user cannot connect the phone now. This supersedes earlier uncertain model information. The changes repair demonstrated failure paths (whole-tag OEM locales, one engine blocking other engines, region-specific recognition requests, the permission-activity cancellation race, and the fixed four-language picker), but **do not establish the root cause or acceptance on this Samsung**. A missing dedicated recognition service remains an explicit limitation; downloaded Samsung/Google reading voices cannot create that service. No generic/server recognizer fallback was introduced.

New regression coverage includes Auto default and restart persistence beyond EN/ES/IT, deduplicated TTS/recognition inventories, global picker changes reaching immediate note capture, Auto passed unchanged to native recognition, Italian automatic voice selection, unavailable/uncertain detection without English substitution, immediate manual override, and one-time legacy workspace-locale preservation. Real SQLite tests retain unchanged source hashes and forbid backend transport. Native JVM tests exercise production OEM normalization and installed-locale selection, including generic Italian, exact-region preference, stale/empty inventories and unrelated-language rejection. Native Android flags/classifier/engine behavior still requires hardware acceptance.

Before accepting this report as resolved, install the new APK as an update with the existing signature (preserve app data), select Italian manually and test both available engine voices in airplane mode, then test Auto on an Italian paragraph. Test manual Italian dictation before Auto dictation. If it fails, record the exact displayed reason/device information and whether a dedicated recognizer is available; test the System dictation settings link separately from the TTS download link. Do not uninstall or clear the local library. See [ADR 018](../decisions/018-global-audio-language.md) and [testing](../testing.md) for implementation evidence.

Completed implementation verification: **166 mobile tests, 27 native locale assertions, clean Flutter analysis, offline Android debug APK build, Swift syntax parse and whitespace validation**. Native service/engine callbacks remain mocked or compilation-only in these checks; Samsung SM-A145R and iPhone acceptance remains pending.


## Incomplete language inventory follow-up — 2026-10-21

The user confirms that English plays, Italian and other selected languages report unavailable offline, and the voice-note settings list only English, Dutch and Portuguese. Italian is downloaded according to the user. This remains an unresolved device report, not evidence that Italian assets are missing. No attached phone is available to inspect the engine response.

User behavior: **Choose another language** allows Italian/Spanish/English shortcuts or another valid BCP-47 locale request even when the inventory omits it. This global preference reaches note capture unchanged. The dialog explicitly distinguishes requesting a language from proving installation. An unavailable reading voice is still refused rather than substituting English. Settings refresh the inventory on return from system settings; the reader retains its existing refresh path. EN/ES/IT unavailable copy now attributes the report to the engine rather than asserting that the user has not downloaded a pack.

Contract/implementation: new optional Android `speechDiagnostics()` returns device/OS, dedicated-recognizer availability, best-effort cached recognition tags (explicitly incomplete), and each discovered TTS engine's package, label, initialization outcome, inventory-known flag and raw/canonical voice locales with `networkRequired` and `notInstalled` flags plus the exact `excludedReason` used by the selectable inventory. **Check detected voices** displays this content-free report locally as selectable text, only on explicit action. Non-Android/older adapters display an unavailable-details message. Engine queries have the existing per-engine deadlines; an active playback session is retained. No transcript, source text, files, HTTP request, automatic download, generic recognition fallback, billing or data migration is involved. Offline eligibility checks remain strict: Android documents that selecting a `notInstalled` voice may itself initiate a download, so this flag is not simply ignored to make a language appear ([Android engine reference](https://developer.android.com/reference/android/speech/tts/TextToSpeech.Engine)).

Validation: regression fixtures reproduce an inventory containing only EN/NL/PT and verify that manual Italian persists and reaches immediate local note capture. Another test rejects malformed tags, accepts Japanese, and displays per-engine exclusion/failure details. Existing local-only/source/annotation/migration regressions remain applicable. Device diagnosis still requires the updated APK's report; these changes do not establish a fix for Italian playback or recognition on SM-A145R.

Completed verification for this follow-up: **176 Flutter tests passed, 33 native JVM assertions passed, clean Flutter analysis and Android offline debug APK build passed**. The first full run caught two obsolete copy assertions; after updating them to the engine-attributed messages, the full suite passed. ADB returned no attached devices. The APK includes diagnostic/manual-selection changes; Italian playback and recognition are still unverified and unresolved on the reported Samsung.

## Italian voice activation/recovery follow-up — 2026-10-21

Device feedback now confirms Italian dictated notes work and Italian reading voices appear, while English reading works and every selected Italian Samsung/Google voice fails after Play. This supersedes the earlier unknown recognition status. The generic `failed` message does not establish the native cause; no phone is connected for reproduction.

User behavior: Android first tries the selected voice. If activation fails, or synthesis fails before audio starts, it tries the other installed offline voices of the same language, once each, across available engines. Exact-region candidates precede other regions; concrete voices precede generic `-language` aliases within the same rank. The player displays the actual successful voice, without automatically overwriting the saved preference. It never retries an output-device failure, repeats a sentence after audio started, substitutes English for Italian, selects network/download-required voices, or calls `setLanguage` to activate an unchecked default voice. An exhausted attempt now shows a reading-specific EN/ES/IT error for voice rejection, unfinished voice assets, synthesis, output, audio focus, or generic startup failure. Dictation copy/flow is separate.

Contract/implementation: `SpeechVoiceFallback.java` owns the filtered, deduplicated per-request retry inventory. Android rechecks the current voice flags and verifies the active voice identity/locale after `setVoice`. It also normalizes the selected Voice locale at activation, preserving its engine-returned name, quality, latency and offline flags. Previously only inventory matching/display normalized OEM locales: Android serializes ISO-3 language/country from the supplied Voice during `setVoice`, so malformed whole-tag/ISO-3 OEM Locale fields could still reach synthesis with empty/invalid fields. Normalization now applies at this boundary too, without selecting a different engine voice or default language. Both native error callback overloads and synchronous queue refusal are handled; utterance generation/session checks discard stale callbacks. Playback `playing` events optionally include the actual engine-qualified `voice`; `error` optionally includes an allowlisted `reason`. Old/iOS events without these fields remain supported. Explicit local `speechDiagnostics()` now includes `lastPlaybackFailure` with stage, reason, voice ID, numeric native error code when supplied, and up to 20 failed attempt summaries. It survives inventory refresh, clears for the next playback request, and stays in memory; no source text, transcript, audio, raw exception, automatic logging or transport is added. Backend/SQLite/subscription/migration contracts remain unchanged.

Validation: JVM tests exercise production fallback ordering, cross-engine Italian recovery candidates, region retention, deduplication, exhaustion, stale/ineligible selection refusal and exclusion of English/network/missing/invalid candidates. Flutter coordinator/widget tests exercise specific native reasons, stale failure isolation, successful retry clearing the message, actual-voice display, and existing SQLite/source/account/migration boundaries. These tests do not execute OEM synthesis. **The root cause and successful Italian playback on SM-A145R remain unverified until the updated APK is tested on the device.** If it still fails, reproduce once, then open Check detected voices and inspect `lastPlaybackFailure` before another playback request.

Completed automated validation: **177 Flutter tests, 38 locale assertions and 13 fallback assertions passed; Flutter analysis clean**. No physical device was attached. The expanded reader fixture required explicitly draining its real SQLite position write before asserting a subsequent language switch; that fixture and the full suite pass after the correction. Android build verification is recorded in [testing](../testing.md).

## Preserve queued voice loading before synthesis — 2026-10-21

The updated device report supplies native `errorCode: -4` for every attempted Italian voice from both requested engines. Android defines this as `ERROR_SERVICE`; it must not be conflated with `ERROR_SYNTHESIS` (-3), an output failure (-5), or missing assets (-9). The user also confirms Italian previews work in both engines' system settings and other apps; Italian dictated notes continue to work. This establishes that reinstalling/downloading Italian voices is not supported as the diagnosis from this report.

Implementation/user behavior: the reader previously called `setVoice` followed by `speak(..., QUEUE_FLUSH, ...)`. Android `setVoice` queues a caller-owned `LoadVoiceItem`; a subsequent flush can discard it before it runs. An already-loaded default English voice can hide this ordering bug. The reader now stops previous output **before** selecting the installed voice and enqueues speech with `QUEUE_ADD`, preserving the queued voice load. Sentence completion appends the next sentence without flushing. Foreground-service start/resume reloads the selected voice after stopping, including pause before the first audio callback; native media previous/next stops/reloads before appending its chosen sentence. Switching engines also stops the previous engine's output. Session/utterance generations and strict offline voice eligibility remain in effect. No arbitrary delay, `setLanguage`, unchecked voice, server fallback, new model/dependency, content rewrite, schema, billing or subscription change is involved.

Contracts: playback reasons add optional `playback_service` for Android `ERROR_SERVICE`, with reading-specific EN/ES/IT copy. Existing events and `lastPlaybackFailure` shape remain compatible; raw -4 is retained. The change repairs the demonstrated queue-ordering hazard; **it does not prove that queue cancellation is the sole cause of this OEM service error**. No new automatic reconnection was added: the concrete queue-ordering repair was prioritized over speculative service rebinding.

Validation: `SpeechQueue.java` is the production voice-activation/enqueue policy, used by the Android adapter. Its JVM fake models pending caller-owned voice loads and speech, showing why flush-after-select discards an unloaded language while preloaded English still works, then verifying stop-before-select plus append for Italian/Spanish/English, sentence progression, early pause/resume and replacement/skip cancellation. These are 22 deterministic policy assertions, not execution of Samsung/Google synthesis or a reproduction of the OEM -4 response. Full mobile suite: **177 passed**; native checks: **38 locale + 13 fallback + 22 queue assertions passed**; Flutter analysis clean. Android APK/device status is recorded in [testing](../testing.md). Re-test Italian Play and early pause/resume on the Samsung; if failure persists, the latest `lastPlaybackFailure` is still required. System previews and other apps working are user-provided evidence, not testing performed on this host.

Platform reference: the installed Android SDK's `TextToSpeech.setVoice`/`TextToSpeechService.loadVoice`, `enqueueSpeechItem`, `stopForApp`, and `setCurrentSpeechItem` implementation was inspected; Android documents [ERROR_SERVICE](https://developer.android.com/reference/android/speech/tts/TextToSpeech#ERROR_SERVICE) and [queue modes](https://developer.android.com/reference/android/speech/tts/TextToSpeech#QUEUE_ADD).

## Choose listening section — 2026-10-22

Opening the mobile headphones player starts at the selected text, otherwise the current visible reading section, ahead of an older audio checkpoint. The player also offers a section/page selector and **Use current reading section**. Selecting stops prior playback and positions the next Play at that section's first speakable chunk; Auto language is detected again there. Empty/nonspoken sections are omitted. Explicit text selection retains its exact start offset. With no explicit/current passage (other integrations), the existing hash-validated audio resume remains available.

The picker projects existing passage IDs onto speech chunk indices; native playback events, local audio checkpoints, source locators, backend authorization and subscription contracts are unchanged. Reading sources, originals and annotations are never rewritten. Integration coverage checks initial current-section playback, choosing an earlier section and returning to the visible section with backend transport forbidden. Real Android/iOS voice playback and selector gestures remain device acceptance work.

## Minimal mobile player — 2026-10-23

The reader headphones action opens a single compact footer containing previous sentence, Play/Pause, Stop, Stop and close listening, next sentence, and a speed button. Stop keeps the audio cursor; Stop and close ends playback and dismisses the footer. Speed changes only on tap, cycling 0.75 → 1 → 1.25 → 1.5 → 1.75 → 2 → 0.75×; the button shows the current value, including restored legacy values until the next tap. There is no speed slider. Changing speed while playing restarts the current sentence at the new rate and persists the existing workspace-local preference.

Reader Settings → Audio settings contains the global audio language, installed offline voice/engine package choice, native speech settings, retry/diagnostics, section selection, sleep timer and Follow passage. Opening these settings can prepare the local player without starting playback. Settings remain scrollable on short screens; playback diagnostics remain visible in the compact footer. The installed package is shown through the existing engine-qualified voice label. Language scope, existing voice/rate metadata, native transport, offline-only boundary, cursor/source locators and subscription behavior are unchanged. Margin changes rebuild the audio plan with the existing source projection.

Validation: widget/integration regressions cover the absence of inline sliders/settings, every speed step and wraparound, persistence, restarting active playback, Stop versus Stop and close, settings voice/section selection and a 320-pixel reader toolbar. Audible playback, installed OS packages, background behavior and native-device accessibility still require device acceptance.

Verification for this update: all 190 mobile tests passed; Flutter analysis reports no issues. This does not establish native-device acceptance.

## Interface language — 2026-10-30

Audio and dictation interface copy now shares the English/Italian/Catalan/Spanish app catalog, follows Settings → App language immediately, and remains independent of audio language and installed local voices/models. Existing local speech/permission contracts are unchanged. Catalan native notification/permission resources are bundled; OS UI follows platform language rules. See [interface language](interface-language.md) for tests and device-validation limitations.

## Remove user-facing voice debug panel — 2026-11-02

**Check detected voices** and its raw JSON dialog have been removed from the
global audio-language setting, including its use in reader settings. The picker
and manual language choice remain available. The unavailable-voice message no
longer directs users to the removed panel in English, Italian, Catalan or Spanish.
This supersedes earlier instructions in this document to open that panel.

Implementation: `DictationLanguageSetting` no longer calls `speechDiagnostics`.
The native diagnostic method remains compatible internally. No speech playback,
voice discovery, permissions, API/data contracts, UUIDs, source locators, stored
content or local-only transport behavior changes; no architectural decision is
introduced.

Validation: audio-language and local-speech regressions pass, including manual
language selection and absence of the debug action/JSON/native diagnostic call.
Flutter analysis passes. Native speech and device UI acceptance are unverified.
