Reading Workspace — Phase 2: Mobile Audio
Codex technical specification and implementation plan
Status: Proposed implementation plan; not a claim that functionality is already shipped
Prepared: 20 October 2026
Primary platforms: Flutter on Android and iOS
Languages: English (en), Spanish (es), Italian (it)
Prerequisite: Preserve the Phase 1 direction: a local-first reading/annotation/writing product, without generic in-app generative AI or AI chat.
Codex instruction: Inspect the repository and perform Phase 2.0 (audit and benchmark plan) only on the first run. Do not immediately install models, modify subscription products, run migrations, or delete existing code. The code and current product decisions are authoritative where this specification uses illustrative names. Report deviations and request approval at the explicit gates.

1. Executive product decision
Phase 2 adds two independent but integrated capabilities:
1. Listen to documents (text-to-speech / TTS): The user can listen to locally extracted text while following the corresponding passage in the reader. Native system voices are the universal baseline. On devices that can run a suitable neural model efficiently, an optional downloadable local model can improve quality. Workspace Pro can additionally use higher-quality cloud TTS, subject to an included, hard-capped monthly character allowance.
2. Speak notes (speech-to-text / STT): The user dictates an annotation or note. Recognition is strictly on-device for Free and Pro. The user edits the resulting transcript and saves it as an ordinary canonical text note linked to the source passage, document, or draft. Never upload microphone audio for transcription. Never store original recordings.
The product should not be marketed as an AI assistant. Speech ML is an implementation detail. Local-first and data portability remain the product identity.
Fixed decisions from founder
Decision	Required behavior
Free users	No cloud AI inference; native/offline TTS and genuinely on-device STT where supported
Local neural speech	Available to all users on compatible devices, not a paid feature
Pro cloud TTS	Included in existing Workspace Pro subscription, with a limited allowance
Voice notes	Transcript only; no persistent original audio
Cloud STT	Not allowed for any user or tier
Launch locales	English, Spanish, Italian; use locale-appropriate voices/models
Latency	Start speech and show dictation results as soon as practical; incremental pipelines
Subscription	Existing Workspace Pro; no separate AI plan or generic AI credits
Web	Not in Phase 2; maintain compatibility with synced text notes


Proposed operational defaults (not immutable product facts)
- Workspace Pro public price remains €2.99/month or €29.99/year, pending existing billing decisions.
- Include 20,000 billable TTS characters per allowance period in Pro. Roughly 20–25 minutes depending on prose and rate; the entitlement is in characters, not guaranteed minutes.
- No automatic overages and no top-up sales in Phase 2.
- When the allowance is exhausted, continue listening locally without interruption where possible, and show a clear explanation. Do not disable reading or notes.
- For annual subscribers, replenish the allowance monthly within the annual term, not all at once.
- Local model downloads are optional, Wi-Fi preferred by default, removable, versioned, and never required for app startup.
- The user must explicitly select/approve cloud speech before document text is transmitted. Choosing Pro is not itself content-transmission consent.
- Prefer short-lived cloud audio buffers. Do not persistently archive an entire narrated book or share a synthesized audio library by default.
2. Existing project constraints to verify in repository
The October 19 technical brief describes:
- Flutter mobile with SQLite (sqflite), WorkspaceRepository, LocalStore, LocalContent, WorkspaceApi, extracted passages and saved originals.
- Anonymous local use with backend transport off by default; distinct anonymous/account-bound databases.
- PDF, EPUB, article and UTF-8 TXT extraction; reflow and optional repeated-header/footer filtering.
- Highlights with passage IDs, Unicode code-point start/end offsets, exact selected quotations and content hashes. Native/web text selection APIs may use UTF-16 offsets.
- Reader checkpoints and synchronized reading progress are distinct concepts.
- Source notebooks, canonical notes (note_key), writing documents (metadata_json.kind = draft), and reusable note references.
- FastAPI 13 backend, PostgreSQL tenant controls, database-backed sessions, Stripe/RevenueCat verification, web Pro entitlement.
- Local anonymous mode has no backend telemetry. Account-bound telemetry, if any, is content-free.
- Source originals and extraction may be incomplete or malformed; scanned PDFs are not guaranteed to contain readable text.
Audit these facts rather than assuming the file paths or API shapes remain unchanged. If Phase 1's no-AI transition is incomplete, explicitly identify dependency conflicts before Phase 2 implementation. Speech features must not accidentally reactivate removed AI chat/summarization functionality.
3. Scope and exclusions
In scope
- Native TTS with user-selectable installed voices.
- Speech playback synchronized with text positions; navigation, speed, background audio, lock-screen controls and interruptions.
- On-device voice dictation with partial/final transcript where supported.
- Voice note integration with existing note model and source locators.
- Optional local neural TTS (and, if necessary, local STT fallback) after real-device validation.
- Pro cloud TTS with strict server authorization, privacy controls, allowance accounting and spend safeguards.
- EN/ES/IT localization and accessible UI.
- Tests, benchmarks, documentation and staged rollout.
Explicitly out of scope
- Cloud transcription, server-side microphone processing, speech diarization, voice cloning, voice-chat bots, LLM summaries, translation, text rewriting, OCR, scanned-document transcription, podcast publishing, export of narrated copyrighted books, full audiobooks generated in advance, and desktop/web audio.
- A new AI subscription tier, consumable AI credits, unmetered cloud TTS or pay-as-you-go cloud overages.
- Claiming perfect word-by-word synchronization for every engine: sentence/passage synchronization is the fallback when exact timing metadata is unavailable.
- Persisting original voice-note audio, including in cloud backup or debug logs.
4. High-level architecture
Flutter Reader / Note Editor
       |
       +--> AudioCoordinator (state machine, audio focus, queue, position)
       |       |
       |       +--> TextSegmenter / SpeechTextNormalizer
       |       |      \--> PassageMap: spoken chunk <-> exact source offsets
       |       |
       |       +--> TtsEngineRegistry
       |       |      +--> NativeTtsEngine (AVSpeechSynthesizer / Android TTS)
       |       |      +--> LocalNeuralTtsEngine (optional ONNX model)
       |       |      \--> CloudTtsEngine (Pro only, explicit opt-in)
       |       |
       |       +--> AudioQueue / Playback / OS MediaSession
       |       \--> LocalAudioCache (bounded, removable)
       |
       +--> VoiceNoteCoordinator
       |       +--> OnDeviceSttEngineRegistry
       |       |      +--> Apple local Speech framework
       |       |      +--> Android on-device SpeechRecognizer
       |       |      \--> Optional local model fallback (no network inference)
       |       +--> Volatile microphone PCM buffers
       |       \--> Existing canonical text note repository
       |
       \--> WorkspaceRepository / local reading progress / optional sync

Pro cloud TTS only:
Flutter (authorized Pro, consented chunk text)
       --> Python FastAPI API (verify subscription + allowance + rate limits)
       --> Approved TTS provider (server-held credentials)
       --> Short-lived audio stream or chunk response
       --> Flutter audio playback
Separation of responsibilities
- AudioCoordinator owns playback state and progress; it must not own note persistence.
- TtsEngine selects and synthesizes or plays speech; native TTS is an OS-managed playback engine, not necessarily an audio-byte generator.
- OnDeviceSttEngine owns recognition; it has no network-capable fallback.
- SpeechTextNormalizer produces speakable text plus a reversible mapping to the exact original source, preserving provenance.
- WorkspaceRepository remains authoritative for document identity, notes and saved progress.
- The backend only handles Pro cloud TTS, never voice-note microphone data.
Suggested Flutter interfaces (illustrative)
abstract interface class TtsEngine {
  String get id;
  Future<EngineAvailability> probe(SpeechLocale locale);
  Future<void> prepare(SpeechVoice voice);
  Future<SpeechSession> start(SpeechChunk chunk, SpeechOptions options);
  Future<void> dispose();
}

abstract interface class SpeechSession {
  Stream<SpeechEvent> get events; // started, progress, completed, failed
  Future<void> pause();
  Future<void> resume();
  Future<void> stop();
}

abstract interface class OnDeviceSttEngine {
  Future<EngineAvailability> probe(SpeechLocale locale);
  Stream<TranscriptEvent> recognize(MicrophoneSession session);
  Future<void> stop();
  Future<void> dispose();
}

class SpeechChunk {
  final String documentKey;
  final String passageId;
  final int startCodePoint;
  final int endCodePointExclusive;
  final String sourceContentHash;
  final String spokenText;
  final List<SpeechSourceSpan> sourceMap;
  // Immutable; constructor/serialization omitted.
}
Use actual project conventions and native platform channels/FFI where needed. Do not force native OS speech through an API that requires raw audio bytes. For local/cloud generated PCM or compressed chunks, implement a separate audio-source adapter usable by just_audio or the chosen player.
5. TTS text extraction, segmentation and provenance
Source of truth
- Narrate the existing extracted text, not the raw PDF rendering layer. If extraction yields no reliable text, show a clear unsupported state; do not silently perform OCR.
- Preserve exact source text, passage identity, extraction version/content hash and source offsets. Never rewrite persisted source quotations for the sake of pronunciation.
- Ignore UI controls, markup tags, navigation chrome and repeated margins already filtered by the reader. The same visible-text filter should drive listening when possible.
- Respect paragraph and sentence boundaries; avoid arbitrary fixed-character splits inside words, abbreviations, numbers or citations.
Segmentation
- Produce small, stable initial chunks (suggestion: one or two sentences, with a provider-specific character ceiling) for fast first sound.
- Generate the next 1–2 chunks ahead while current audio plays; make prefetch adaptive to network, model speed and remaining allowance.
- Long paragraphs should be split into meaningful sentence groups. Very short sentences may be combined to avoid unnatural pauses.
- On a seek or document change, cancel queued work that is no longer relevant. Keep bounded cancellation-aware concurrency.
- Include a stable chunk_id = hash(document_key, content_hash, passage_id, source_range, voice_id, model_version, normalization_version) for cache/deduplication; never use title alone.
Text normalization
- Speak punctuation, numbers, dates, headings, footnotes, URLs and acronyms according to locale when practical; start with safe deterministic rules.
- Maintain a sourceMap from normalized spoken segments to original Unicode code-point offsets. Normalization may be many-to-one; the map must be able to point back to the original passage.
- Convert iOS NSRange (UTF-16) and Android callbacks to canonical offsets with tested Unicode utilities.
- Do not promise precise word highlighting from generated audio unless the engine supplies word boundaries/timestamps or a validated aligner.
- MVP highlighting: current passage/sentence; enhancement: current word for native engines where callbacks are trustworthy.
- When re-extraction changes a passage hash, mark cached chunks and offsets stale; retain user notes without reattaching them to guessed locations.
Languages
- Support en-US/en-GB, es-ES, and it-IT when voices/models are available; do not assume all variants exist on every device.
- Infer document language from reliable metadata or explicit user selection; let the user override it.
- Handle mixed-language passages gracefully; don't claim automatic code-switching without testing.
- If a model lacks the selected language, do not load it; offer installed native voice or another explicit choice.
6. Native TTS baseline — free for everyone
iOS
- Use AVSpeechSynthesizer, AVSpeechUtterance, AVSpeechSynthesisVoice through a maintained Flutter plugin or narrow Swift bridge.
- Apple documents on-device synthesis; use willSpeakRangeOfSpeechString for word highlighting where available.
- Inspect enhanced/premium installed system voices and let the user select among compatible options.
- Handle audio session category, spoken-audio interruptions, background playback and remote commands.
Android
- Use android.speech.tts.TextToSpeech via Flutter/plugin or narrow Kotlin bridge.
- Reject network-dependent TTS voices for the Free/offline path: check Voice.isNetworkConnectionRequired and voice data availability. A system TTS API is not proof that a selected voice is offline.
- Handle engine initialization, installed locale data, UtteranceProgressListener, Android audio focus and MediaSession/foreground playback service where required.
- For missing language packs, offer explicit system voice download/setup. Do not silently invoke online speech synthesis.
Flutter playback
- Evaluate audio_service for lock-screen/headset/media session controls and audio_session for focus/interruption policy.
- Use just_audio only for generated audio chunks; do not require it to play audio produced directly by native AVSpeechSynthesizer or Android TextToSpeech.
- Expose pause/resume, previous/next sentence or paragraph, rate control (0.75×–2.0× subject to engine), sleep timer, voice selection and progress display.
- Preserve reader checkpoints; audio listening position and visual scroll checkpoint are not identical. Record audio-specific position and reconcile only when the user chooses to follow audio or resumes a listening session.
- Screen-lock playback must be verified on real devices; OS background execution is constrained. Never promise uninterrupted background local neural inference without device testing.
Native TTS acceptance
- First sound starts promptly after tap on a warmed device.
- Works with airplane mode enabled after required voice packs are installed.
- Screen lock, Bluetooth headphones, call interruption and focus changes behave correctly.
- Reading position remains stable after stop/restart, reader reflow, rotation and app process restart.
- No HTTP request is made to the app backend for free/local playback.
7. On-device voice notes — free for everyone
User flow
1. Tap microphone in source notebook, highlight context or draft editor.
2. Show permission rationale, request microphone permission only when needed.
3. Pause TTS; remember playback position.
4. Start verified on-device recognition. Display interim transcription when supported.
5. Stop recording; finalize the best transcript and allow corrections before save.
6. Save only text as an ordinary note with existing note_key/source locator or draft context.
7. Offer resume playback from previous position.
iOS
- Prefer newer Apple Speech APIs (SpeechAnalyzer/SpeechTranscriber) on compatible OS versions, subject to locale support and installed assets.
- Use AssetInventory to determine and install required system-managed assets with explicit user awareness of downloads.
- For older iOS APIs, allow SFSpeechRecognizer only if on-device recognition is supported and requiresOnDeviceRecognition is enforced. Do not silently fall back to server recognition.
- Use AVAudioEngine only for ephemeral capture buffers; release buffers and engine resources when recording stops.
Android
- On API 31+ use SpeechRecognizer.isOnDeviceRecognitionAvailable and createOnDeviceSpeechRecognizer, plus support checks for requested locale where available.
- Do not substitute generic createSpeechRecognizer when the on-device recognizer is unavailable, because the default service may process speech remotely.
- On older/unsupported devices, offer an approved downloadable local recognizer model if benchmarked and licensed; otherwise show a clear unavailable state and offer typed notes.
- Expect vendor differences and recognition-session time limits. Restart or segment sessions only with a tested UX and without losing confirmed transcript.
Transcription privacy
- No microphone audio, PCM, compressed recording or voice-note file may leave the device.
- No original recording persists in SQLite, local files, cloud storage, crash reports, analytics or backups. Volatile buffers must be released promptly.
- A partially transcribed text draft may be stored locally if needed to avoid losing work; label it clearly as a draft. Do not store its audio.
- Once a transcript is saved as a text note, existing Pro synchronization may sync the text note under existing user consent. This does not constitute cloud transcription.
- On-device language-model assets may be downloaded from a trusted source; downloading a model is not remote inference. Make the distinction explicit in privacy copy.
- If local recognition is not available, do not offer cloud STT even to Pro users.
Note integrity
- If dictation starts from a highlight, preserve the selected exact quotation and passage offsets; the transcript is user-authored note text, not a new quotation from the source.
- If dictation starts in a draft, insert/append text only after explicit user confirmation; preserve editor's explicit-save behavior.
- Maintain canonical note identity, attachment reuse, tombstones and sync behavior.
- Stop recording before switching user accounts or app workspaces; never save a transcript into the wrong workspace.
8. Optional downloadable local neural models
This is an evaluated enhancement, not an unconditional launch requirement.
Candidates to benchmark
- sherpa-onnx Flutter/FFI examples for offline TTS and offline/streaming ASR.
- Lightweight Piper/VITS-family voices for EN/ES/IT if licensed and available.
- Kokoro-family voice models on sufficiently capable hardware, only if measured inference is fast enough and EN/ES/IT voice quality is acceptable.
- Lightweight offline STT fallback for unsupported native recognizers; validate locale-specific word error rate and memory separately.
Do not hardcode a winner from parameter count or marketing benchmarks. A model may have adequate RAM footprint but poor sustained real-time performance or incomplete Spanish/Italian support.
License and distribution gate
Before shipping each model/voice:
- Record upstream URL, version, exact model hash, license, voice/dataset license, commercial redistribution rights, attribution and download size.
- Verify the model weights and voices separately; an MIT/Apache inference runtime does not automatically license every model weight or voice for redistribution.
- Prefer HTTPS model download with manifest, SHA-256 verification and atomic install/rollback; avoid runtime code download.
- Store models outside backed-up user-document folders; show installed storage usage and Remove downloaded voices.
- Never make model download mandatory for anonymous local reading.
Device qualification
- Inspect supported CPU ABI, OS version, available memory, storage and model compatibility; do not rely on total RAM alone.
- Run a short on-device calibration benchmark after install (with local sample text) and compute real-time factor (RTF = synthesis_wall_seconds / produced_audio_seconds).
- Use the local model for continuous listening only if sustained RTF <= 0.5 in a representative warm run and startup is acceptable. Flag marginal results (0.5 < RTF <= 0.8) as experimental or choose native voice; reject RTF > 0.8 for default continuous playback.
- Observe peak resident memory, battery draw, thermal state, memory-pressure events and foreground/background behavior. Stop prefetching and fall back safely when pressure rises.
- Save capability/calibration metadata locally, versioned by device/OS/model, and invalidate after relevant upgrades.
- Let the user override automatic engine selection, but show warnings for unqualified models and preserve a native fallback.
FFI implementation notes
- Initialize ONNX/native bindings in every Dart isolate that uses them; don't block the UI isolate during inference.
- Limit parallel model sessions; memory duplication can be worse than sequential inference.
- Prefer streaming/partial audio output if the selected runtime truly supports it; otherwise synthesize short chunks and prefetch.
- On iOS, test background execution limitations. If generation cannot continue under screen lock, keep a short buffer, fall back to native voice where practical or explain the limitation.
9. Pro cloud TTS — consent, provider and UX
Access and consent
- Only authenticated users with server-verified active Workspace Pro entitlement may request cloud synthesis.
- Before first cloud use, explain that selected text is sent to an external speech provider and provide a Use premium cloud voice opt-in. Consent is revocable.
- The engine selector should always show System voice, Downloaded local voice (if available) and Premium cloud voice (Pro, allowance shown).
- For Free users, selecting premium cloud voice opens a Pro paywall; it must not send content or issue provider calls.
- Pro users can opt to use local voices exclusively, even when online.
- If a Pro user has a local-only document, allow an explicit ephemeral chunk-text transfer for TTS without forcing full cloud sync. Do not silently upload the original file or entire document. Backend must still authorize the account and meter the content.
Provider selection
- Use a provider adapter interface; do not commit to a vendor before real quality/latency/cost tests in EN/ES/IT.
- Candidate: Google Cloud Chirp 3 HD, whose published streaming synthesis is Preview and currently tied to that voice family. Preview status is a release risk, not a production guarantee.
- Candidate fallback: another provider with a stable low-latency streaming TTS API, or a reliable nonstreaming neural TTS API used with short chunks.
- Benchmark voice quality with a blind listening panel, not solely latency and price.
- Never put provider API keys or credentials in the Flutter bundle.
- If the premium provider is unavailable, offer native/local fallback. Do not silently switch to another cloud provider without covering it in consent/privacy terms.
Cloud playback pipeline
1. User selects cloud voice and sees remaining monthly character allowance.
2. App segments the text and submits only needed chunks (not the whole book).
3. Backend validates identity, entitlement, consent version, locale/voice, payload size, rate limits and remaining allowance.
4. Backend reserves budget atomically, calls provider, streams/returns playable audio and commits usage for successfully synthesized chunks.
5. Flutter starts playing when the first playable chunk is buffered; prefetches at most the configured number of next chunks.
6. On seek/stop, cancel requests where supported; release unused reservations and avoid synthesizing unnecessary future text.
7. On quota exhaustion, show Premium listening allowance used — continuing with an on-device voice and switch at a sentence boundary where feasible.
Cloud audio and cache
- Prefer streaming to client; avoid persistent backend audio objects.
- Use bounded, short-lived device audio cache only where provider terms permit. Cache key must include exact source content hash, voice, model version, locale and synthesis settings.
- Use app-private storage, safe file permissions and cache cleanup; no plaintext text or audio in analytics or URLs.
- Do not use a shared cross-account cache of private document chunks.
- Set a conservative configurable cap (e.g. 100 MiB) and TTL (e.g. 24 hours), pending provider license and UX testing. Cache is never part of cloud backup.
- Replaying a valid already-synthesized local chunk should not consume new provider allowance. Regenerating a chunk should consume allowance if it incurs new synthesis.
- If the provider forbids caching or reuse, disable caching and reflect the cost in the product allowance.
Latency notes
- Bidirectional streaming can reduce time-to-first-audio but may be Preview-only or model-limited. Implement a provider-independent chunk pipeline so the app still works with ordinary request/response synthesis.
- Word-level audio timestamps may not be available from every cloud provider. Use sentence/passage highlighting as the correct fallback.
10. Premium TTS usage and cost safeguards
Launch allowance
Proposal: premium_tts_characters_per_period = 20000, configured server-side, for all Workspace Pro subscribers. This is a hard character allowance, not a promised number of listening minutes. No overages or credit packs.
- Monthly subscribers: allowance refreshes with each monthly entitlement period.
- Annual subscribers: one 20,000-character allocation per monthly anniversary interval during the paid annual term.
- Period computation must be stable and UTC-based, anchored to the subscription's original start; handle month ends, leap days, pauses, reinstatements and plan changes explicitly.
- Do not let repeated restore-purchase, cancellation/resubscribe or delayed webhooks generate extra allowances.
- If subscription expires, cloud access ends (respecting approved grace/trial semantics); local TTS continues.
- Show remaining allowance as characters and an approximate minutes indicator clearly marked as an estimate.
Provider economics (illustrative, check again before launch)
Google Cloud publishes Chirp 3 HD at US$30 / 1,000,000 characters beyond applicable free allowance. At that rate:
Synthesized characters	Illustrative provider charge
5,000	$0.15
10,000	$0.30
20,000 (one Pro allowance)	$0.60
100,000	$3.00
1,000,000	$30.00


The price is in USD, while subscription revenue is in EUR; account for VAT, payment/app-store fees, exchange rate, server streaming/egress, failures and actual usage. Do not build the business case on provider free-tier allowances or assume every user consumes the full cap.

At €2.99 VAT-inclusive, 20,000 characters can consume a substantial fraction of contribution margin, especially for in-app purchases. Require a founder-approved unit economics spreadsheet or configuration note before enabling premium TTS for all Pro users.
Atomic usage accounting
Suggested tables (adapt to current FastAPI schema and billing model):
speech_allowance_periods
  id, user_id, entitlement_key, period_start_utc, period_end_utc,
  included_characters, reserved_characters, consumed_characters,
  status, created_at, updated_at
  UNIQUE(user_id, entitlement_key, period_start_utc)

speech_synthesis_requests
  id (UUID), user_id, allowance_period_id, idempotency_key,
  provider, voice_id, locale, request_character_count,
  reserved_character_count, charged_character_count,
  status (reserved|streaming|succeeded|failed|cancelled),
  provider_request_id, created_at, finalized_at
  UNIQUE(user_id, idempotency_key)
- Atomically reserve requested billable characters under row lock/transaction before provider work; invariant: consumed + reserved <= included.
- Count provider-billable characters using the provider's documented counting rule; define Unicode normalization/SSML overhead policy. Never bill based only on UI character count without reconciliation.
- Charge once for a successfully produced playable chunk; release reservations on clear pre-provider failures. Provider may bill partially even if the client disconnects: record those costs separately as platform overhead and limit exposure.
- Deduplicate concurrent retries by user-scoped idempotency key; never double-charge a chunk because the client retries after timeout.
- Stale reservations expire through a reconciliation job, not by silently creating extra allowance. Job must be idempotent and observable.
- Bound each chunk's characters, requests per minute, concurrent syntheses per account, daily provider spend, and global provider spend.
- Hard fail closed: if entitlement/allowance database is unavailable, do not call the provider.
- When user has fewer remaining characters than the next chunk, split at a sentence boundary or fall back to local. Never synthesize beyond allowance.
- Provider budget kill switch should disable only cloud TTS; native/local audio and all notes must keep working.
- Record content-free cost counters only; no original text, audio payloads or microphone data in request logs, traces or analytics.
Required alerting
- Per-account daily generation anomaly.
- Unexpected spike in failed/charged provider requests.
- Global daily cost threshold and monthly projected cost.
- Reservation reconciliation backlog.
- Provider latency/error-rate threshold.
- Quota invariant violation (page operator, disable cloud path).
11. Proposed backend API (illustrative)
Adapt naming/versioning to actual routes and authentication conventions. No STT endpoint is permitted.
GET /api/v1/speech/entitlement
Authenticated; returns authoritative capability and current usage. Example:
{
  "cloud_tts": {
    "available": true,
    "requires_explicit_consent": true,
    "consent_accepted": false,
    "period_start": "2026-10-20T00:00:00Z",
    "period_end": "2026-11-20T00:00:00Z",
    "included_characters": 20000,
    "consumed_characters": 0,
    "reserved_characters": 0,
    "remaining_characters": 20000
  },
  "supported_locales": ["en-US", "en-GB", "es-ES", "it-IT"]
}
Dates are examples only. If unavailable to a Free user, return available:false with no usable synthesis authorization.
POST /api/v1/speech/consent
Record explicit opt-in/withdrawal to external provider processing with privacy policy version, timestamp and user ID. Never infer consent from subscription purchase.
GET /api/v1/speech/voices
Return curated, enabled cloud voices and locale support. Never expose provider credentials or unapproved model IDs.
POST /api/v1/speech/synthesize
Example request:
{
  "idempotency_key": "uuid-v4",
  "voice_id": "approved_voice_key",
  "locale": "it-IT",
  "format": "opus",
  "source": {
    "document_key": "client-document-uuid",
    "passage_id": "p7",
    "start_code_point": 18,
    "end_code_point_exclusive": 176,
    "content_hash": "sha256-of-source-text"
  },
  "text": "Only the passage text needed for this audio chunk"
}
- Accept explicit ephemeral text for local-only documents only under a documented and consented path. If document is server-backed, optionally fetch and authorize passage server-side instead.
- Validate maximum chunk length, Unicode, locale, voice and content type; refuse unreasonably large/empty inputs.
- Response may be a streamed binary audio response with metering headers, or an authorized short-lived streaming session; choose after provider feasibility tests.
- The user-facing client must not infer entitlement from response headers alone; backend is authoritative.
- Never return a public URL containing document text or permanent public audio objects.
Suggested stable errors
HTTP	Error code	UX
401	AUTH_REQUIRED	Sign in / use local voice
403	PRO_REQUIRED	Upgrade / use local voice
403	SPEECH_CONSENT_REQUIRED	Explain and request opt-in
409	SPEECH_PERIOD_CHANGED	Refresh allowance and retry safely
422	SPEECH_UNSUPPORTED_LOCALE	Choose another installed voice
429	SPEECH_ALLOWANCE_EXHAUSTED	Switch to local voice
429	SPEECH_RATE_LIMITED	Retry after backoff; use local voice
503	SPEECH_PROVIDER_UNAVAILABLE	Switch to local voice


Never include document text, secret tokens or provider stack traces in error messages.
12. Playback and recording state machines
Playback
idle -> preparing -> buffering -> playing <-> paused
                              |         |
                              +-> seeking
                              +-> switching_engine
                              +-> completed
                              +-> failed -> local_fallback / idle
Requirements:
- Each session has a monotonically increasing session token; stale asynchronous callbacks must not mutate the current reader after document/voice/account changes.
- Voice switch preserves canonical passage position; switch at a sentence boundary where feasible.
- On phone calls/audio-focus loss, pause; resume only according to platform policy and user preference.
- Bluetooth route change must not start two audio engines simultaneously.
- Background mode requires a real playing session; avoid prohibited background CPU tasks or fake silent playback hacks.
- Sleep timer must stop playback and cancel pending provider requests.
- Preserve last successfully spoken source offset; avoid advancing progress merely because chunks were prefetched.
Dictation
idle -> requesting_permission -> preparing_local_engine -> listening
                                               |             |
                                               |       partial_transcript
                                               |             |
                                               +----------> finalizing
                                                             |
                                                       editing_transcript
                                                             |
                                                      saved / discarded
Requirements:
- Dictation and TTS playback are mutually exclusive in the same audio session.
- Cancel/permission denied/no model/microphone busy must leave existing notes intact.
- Interim results can be revised; do not append partials repeatedly as duplicates.
- Save is an explicit action. Stopping the mic is not automatically saving a note.
- On process death, preserve any text-only draft that was already safely persisted, not raw audio.
13. UX specification
Reader controls
- Add a visible Listen action in extracted-text reading mode.
- Show compact player: play/pause, back/forward sentence, voice, speed, progress, sleep timer and Follow text toggle.
- Highlight current sentence or word (if accurate timing is available). Avoid excessive auto-scrolling when user is manually exploring a different passage.
- Show current engine with understandable labels: Device voice, Downloaded voice, Premium voice.
- Provide an unobtrusive Download improved offline voice option only when a qualified model exists for the device and language.
- On exhausted premium allowance, show a single clear notice and fall back without modal interruption.
- If extraction has no readable text, say No readable text available for listening rather than promising OCR.
Voice note controls
- Microphone icon in highlight/note editor and draft editor.
- During capture: prominent Listening on this device indicator, elapsed time, partial text and stop/cancel.
- After capture: editable transcript, explicit Save note, Try again, Discard.
- Never show a Cloud transcription choice.
- For unsupported on-device recognition, explain that typed notes still work and optionally offer a vetted local-model download.
Permissions and privacy copy
- Microphone permission is just-in-time.
- Cloud TTS opt-in is separate from mic permission and from Pro purchase.
- The privacy screen distinguishes Voice note audio stays on your phone from Premium listening sends the selected document text to a speech provider.
- If a local voice requires a model download, state approximate download/storage size and that inference occurs offline after installation.
Accessibility and localization
- EN/ES/IT translations for all new controls, error states, paywall text, consent and voice names where appropriate.
- Semantic button labels, large tap targets, screen-reader announcements and reduced-motion-friendly highlighting.
- Respect OS audio focus and accessibility speech settings; avoid speaking over VoiceOver/TalkBack without a tested policy.
14. Performance benchmarks and release gates
These are engineering targets, not promises to users. Report p50, p95, failure rate and device model. Benchmark in airplane mode where relevant.
Metric	Candidate gate	Measurement
Native TTS warm time to first audible sound	p95 < 0.75 s	Tap-to-audio; EN/ES/IT
Local neural TTS first audible sound	p95 < 2.5 s on qualified devices	Cold/warm separately
Cloud TTS first audible sound	p95 < 2.5 s on stable Wi-Fi; p95 < 4 s on good cellular	Includes auth, network, first playable chunk
Local neural synthesis throughput	Sustained RTF <= 0.5 for default selection	10+ min equivalent test
Local TTS audio gaps	< 1 audible gap per 30 min in qualified foreground test	Instrument buffer underruns + listening QA
Native dictation partial transcript	p95 < 1.5 s where partials supported	Mic start to first nonempty partial
Final transcript after stop	p95 < 2.0 s on qualified engine	Stop to final text
Transcription quality	Target WER <= 15% for quiet, clear read speech in each launch language	Representative corpus; measure accented/noisy separately
UI smoothness	No sustained UI frame jank from inference	Flutter frame timing
Memory safety	No OS memory kill in 30-min playback + 10-min dictation tests	Peak RSS, thermal and memory warnings
Offline guarantee	100% of free/local test paths work without network after assets installed	Airplane mode and network interception
Cloud allowance	Zero provider calls when Free, nonconsented, expired or exhausted	Backend mocks + provider call spy
Cross-user isolation	Zero successful unauthorized cloud synth/usage reads	Authorization and RLS tests


Benchmark corpus
- At least 30 representative passages per language across articles, EPUBs, extracted PDFs and TXT.
- Include short sentences, long paragraphs, punctuation, numbers, dates, abbreviations, quoted material, headings, footnotes and mixed-language snippets.
- Include Unicode combining characters, emoji, surrogate pairs and right-to-left snippets to verify offset mapping even if not supported for spoken output.
- STT: quiet dictation, normal conversational notes, accented Spanish/Italian/English, background noise and microphone route changes. Track WER and perceived punctuation quality separately.
- Use human blind ratings for TTS naturalness, intelligibility, pronunciation, prosody and voice fatigue (e.g. 1–5 rubric). A faster but noticeably worse local model should not be auto-selected as the best experience.
Device matrix
Test at least:
1. Older supported Android device with limited memory.
2. Mid-range Android device.
3. Recent high-end Android device.
4. Oldest supported iPhone.
5. Recent iPhone.
For each: OS version, available RAM/storage, installed speech assets, Bluetooth/wired speakers, screen lock, airplane mode, low battery and thermal throttling. Real-device testing is mandatory; simulator/emulator is insufficient for audio performance claims.
Gate logic
- If a local neural voice misses latency/RTF/thermal targets, do not default to it. Retain system voice.
- If a language has poor local voice quality, ship system TTS for that locale rather than pretending parity.
- If a cloud provider misses latency or economics, delay Phase 2D while shipping 2A–2C.
- If a device has no verified offline STT, do not use cloud recognition; show typed-note fallback.
15. Security, privacy, legal and operational controls
- Enforce Free/Pro access on server for every cloud synthesis call; client flags are advisory only.
- Never embed provider keys, admin tokens or server credentials in the app.
- No microphone audio egress or persistent recording; inspect SDK behavior, crash tools and platform plugins.
- Local note text may sync under existing Pro sync rules; clarify this in UI.
- Do not send entire documents to cloud TTS when only a few sentences are needed.
- Require explicit opt-in before cloud text transmission, with revocation support.
- Do not log source text, synthesized audio, transcripts, voice-note drafts or signed audio URLs.
- Use TLS and scoped authentication; validate provider callbacks/response formats and limit decompression/audio size.
- Respect user ownership of cloud documents; server-side fetches must be tenant-authorized. Ephemeral client-supplied chunks must be length/rate/quota bounded.
- Confirm content and provider terms permit sending imported text for private speech synthesis; do not bypass DRM or source paywalls.
- Review rights to redistribute every model, voice and audio asset. Do not assume inference-engine licenses cover models.
- Update privacy policy, processor list, retention description, app-store data declarations and permission copy before shipping cloud TTS.
- Anonymous local usage must not introduce backend analytics. Any Pro telemetry should be content-free and privacy-reviewed.
- Have a global cloud TTS kill switch and configurable per-user/global spend caps.
16. Phased implementation plan for Codex
Phase 2.0 — Repository audit and feasibility plan (FIRST TASK; NO APP CODE CHANGES)
Deliverable: docs/plans/phase-2-audio-audit.md

Inspect:
- Reader text model, passages, offsets, progress/checkpoints, reflow and existing note editor actions.
- Existing Flutter packages, Android/iOS minimum SDK/OS, app permissions, platform channels and background services.
- Any preexisting audio/TTS/STT modules and feature flags.
- Billing/entitlement/RevenueCat/Stripe current state and Phase 1 transition status.
- Privacy policy, analytics, local database and cloud sync boundaries.
- Device testing capability and CI environment.
Output:
- Exact file/module map; what exists vs new work.
- Technical risks and open platform constraints.
- Model/provider candidates and a reproducible benchmark protocol.
- PR-sized implementation tasks, dependency graph, tests and rollback plans.
- Founder approvals required before premium billing/consent/provider activation.
Stop for approval.
Phase 2A — Native TTS MVP (Free)
Deliverables:
- Shared source-to-speech chunk mapper with stable source offsets.
- iOS/Android native TTS adapters, offline voice eligibility checks.
- AudioCoordinator, player controls, pause/resume, seek and basic highlighting.
- Audio focus, background/lock-screen controls and persistent audio position.
- EN/ES/IT voice selection and local settings.
- Unit, widget, integration and real-device tests.
Acceptance: Imported extracted document can be listened to in airplane mode using an installed offline voice, with correct passage navigation, no server call and no loss of reader state.
Phase 2B — On-device dictation (Free)
Deliverables:
- Strict on-device iOS/Android STT adapters with availability probes and language-asset handling.
- Mic permission and transcript preview/edit/save UX.
- Text-only canonical note persistence, source linkage and draft integration.
- No-recording/privacy tests and typed-note fallback on unsupported devices.
- Pause/resume integration with TTS and audio session management.
Acceptance: User can dictate an Italian, Spanish or English note offline (on a device with supported local recognizer/assets), edit it and save it; only note text persists and sync behavior remains unchanged.
Phase 2C — Local neural enhancement (Free)
Deliverables:
- Local model/voice registry and secure downloader.
- Model license/redistribution manifest and storage management.
- ONNX runtime integration off UI thread, device qualification and calibration.
- Auto-selection with native fallback, thermal/memory handling.
- Real-device voice quality and sustained RTF benchmark report per locale.
Acceptance: On qualified devices, local neural TTS meets performance/quality gates and plays offline; on unqualified devices, the native engine remains stable. A local STT fallback may be included only if separately benchmarked.
Phase 2D — Pro cloud TTS (Paid)
Deliverables:
- Provider comparison and founder-approved vendor, prices and privacy terms.
- Server entitlement/consent/voices/synthesis API.
- Transaction-safe 20,000-character monthly allowance, annual-plan monthly replenishment, idempotency, reservations and reconciliation.
- Flutter premium voice selection, low-latency streaming/chunk playback and seamless local fallback.
- Provider kill switch, per-account/global spend caps, content-free monitoring and cost dashboard.
- Billing/consent/privacy copy and real-provider sandbox/limited-production tests.
Acceptance: Free users, expired Pro, nonconsented Pro and exhausted Pro never trigger billable provider calls. Active, consenting Pro users can play premium speech up to allowance; exceeding it switches to local speech without disabling notes/reading.
Phase 2E — Release hardening and documentation
- Device/locale matrix and accessibility review.
- Battery, memory, thermal, background playback and network-loss testing.
- Crash/telemetry audit to ensure no microphone or document content leaks.
- EN/ES/IT copy review and app-store permission declarations.
- Feature flags, staged rollout and rollback rehearsal.
- Update product docs, user help and release checklist; document known device limitations.
17. PR and rollout order
1. docs: audit audio feasibility and benchmarks — no code.
2. feat(mobile): speech text mapping and playback state machine — behind flag.
3. feat(mobile): native offline TTS and media controls.
4. feat(mobile): offline dictation into canonical notes.
5. feat(mobile): optional neural model manager and benchmarks.
6. feat(backend): Pro speech consent and entitlement — disabled by default.
7. feat(backend): cloud TTS allowance and provider adapter — disabled by default.
8. feat(mobile): premium cloud TTS and local fallback.
9. test/docs: device validation, privacy and staged release.
Every PR must include: changed files, data migrations, test commands/results, manual device QA, privacy implications, rollout order and rollback strategy. Backend support must deploy before client activation. Never ship a paywall promising premium voices before provider, billing and allowance tests pass.
18. Testing requirements
Unit/property tests
- Unicode code-point ↔ UTF-16 mapping, emoji, combining marks, surrogate pairs and stale locators.
- Sentence segmentation, abbreviations, quoted punctuation, multilingual text, headings and footnotes.
- Audio session state transitions and stale async callbacks.
- Correct canonical note creation and attachment semantics.
- Partial transcript revisions without duplicated words.
- Monthly allowance boundaries, leap years, subscription anniversary and annual monthly refresh.
- Idempotent reservations, concurrent requests, rollback on provider errors and stale reservation cleanup.
- Cache key isolation across document/voice/model/account and invalidation after extraction changes.
Integration tests
- Native TTS installed voice detection and offline-only selection.
- OS mic permission denied, restricted and revoked.
- Apple/Android on-device STT absence and asset downloads.
- No createSpeechRecognizer generic fallback for local-only dictation.
- Native TTS pause when recording begins, resume after explicit user action.
- Lock-screen controls, headset buttons, audio focus, call interruptions and route changes.
- Cloud consent flow, server Pro gate and revoked consent.
- Cloud provider errors, partial streaming, retries, cancellation, provider timeout and allowance exhaustion.
- Migration/login/account switch while a listening or dictation session exists.
Privacy/network tests
- Free listening in airplane mode and with network proxy capturing all outgoing calls.
- Dictation for Free and Pro with network interception: zero microphone audio egress.
- Cloud TTS only after explicit consent; send only selected chunk text, not full source file.
- No text/audio/transcripts in logs, crash breadcrumbs, analytics or public URLs.
- Anonymous local session works with backend offline.
Billing/cost tests
- Free account spoofing Pro in Flutter cannot call provider.
- Client retries and simultaneous requests cannot overspend allowance.
- Exhausted user does not generate any new provider charge.
- Failed pre-provider request releases reservation; partial provider cost remains tracked.
- Annual subscriber receives monthly, not annual lump-sum allowance.
- Subscription expires/renews/restores; webhook replay does not duplicate allowance.
- Global kill switch stops new provider calls but preserves native audio.
Manual acceptance scenarios
1. English EPUB: start, follow text, lock screen, Bluetooth, seek, stop, reopen at last spoken passage.
2. Spanish article: highlight a sentence, start listening from selection, dictate note, edit, save, resume playback.
3. Italian PDF with extracted text: local narration, change reading mode, confirm source mapping and notes.
4. Scanned PDF: honest No readable text state, no OCR claim.
5. Low-memory Android: neural model unavailable/fallback, no crash.
6. New iPhone: installed system voice and on-device dictation assets, airplane mode.
7. Free user taps Pro cloud voice: paywall only, no text sent.
8. Pro user opts into cloud, consumes allowance, falls back to local at boundary.
9. Pro user withdraws cloud consent: no subsequent provider calls.
10. Account switch during dictation: transcript not attached to another user's notes.
19. Observability and measurement
Local anonymous: No backend telemetry. Local-only debug counters may be inspected by the user/developer during opt-in QA, but never transmitted by default.

Pro cloud (content-free, privacy-reviewed):
- Provider request count, success/failure, model/voice key, locale, billed character count, estimated USD cost.
- p50/p95 first audio latency and synthesis latency.
- Client buffer underrun count and engine fallback reason, if privacy-approved.
- Allowance consumption distribution and fraction of Pro users hitting the cap.
- Monthly provider spend, revenue contribution and refund/error overhead.
Product questions to validate:
- Do users regularly listen to long-form material or only short passages?
- Does free native TTS already satisfy most demand?
- Does the premium voice meaningfully improve retention/conversion?
- Is 20,000 characters sufficient to demonstrate value without consuming Pro margin?
- Is dictation faster than typing for source-linked annotations?
Do not expand the allowance or increase subscription pricing based solely on intuition; measure cost and demand first.
20. Open approvals and nonblocking defaults
Fixed: No cloud STT, no audio recording retention, EN/ES/IT, free local speech, limited Pro cloud TTS.

Founder approval required before Phase 2D activation:
1. Final cloud provider and voice lineup after benchmarks.
2. Final included allowance (default proposal: 20,000 provider-billable characters per month).
3. Cost ceilings, budget alerts and maximum acceptable provider cost per paying user.
4. Final consent/privacy wording and third-party processor terms.
5. Whether to retain any short-lived generated-audio cache, subject to provider license.
6. Whether existing Pro customers receive the allowance automatically (default yes, no price change, after cost validation).
Nonblocking defaults for earlier phases:
- Start with system TTS and native on-device STT.
- No voice recordings or server dictation endpoints.
- Use sentence/passage highlighting until precise timing is available.
- If local neural inference is slower or lower quality than system TTS, don't ship it as default.
- If premium provider readiness fails, ship Free audio features without cloud TTS.
21. Source references and implementation research
These are external reference points, not evidence that the project's current repository already implements them. Recheck versions, licenses and pricing when implementing.
- Apple AVSpeechSynthesizer: https://developer.apple.com/documentation/avfaudio/avspeechsynthesizer
- Apple TTS spoken-word callback: https://developer.apple.com/documentation/avfaudio/avspeechsynthesizerdelegate/speechsynthesizer(_:willspeakrangeofspeechstring:utterance:)
- Apple speech synthesis on-device behavior: https://developer.apple.com/documentation/avfoundation/speech-synthesis
- Apple SpeechAnalyzer and model assets: https://developer.apple.com/documentation/Speech/SpeechAnalyzer and https://developer.apple.com/documentation/speech/assetinventory
- Android SpeechRecognizer on-device API: https://developer.android.com/reference/android/speech/SpeechRecognizer
- Android TextToSpeech / Voice APIs: https://developer.android.com/reference/android/speech/tts/TextToSpeech and https://developer.android.com/reference/android/speech/tts/Voice
- Flutter audio_service: https://pub.dev/packages/audio_service
- Flutter just_audio: https://pub.dev/packages/just_audio
- sherpa-onnx Flutter examples: https://github.com/k2-fsa/sherpa-onnx/tree/master/flutter-examples
- Google Cloud TTS pricing: https://cloud.google.com/text-to-speech/pricing
- Google Cloud streaming TTS (Preview; verify availability): https://docs.cloud.google.com/text-to-speech/docs/create-audio-text-streaming
22. First Codex prompt (copy verbatim)
Read reading_workspace_phase_2_audio_codex_spec.md and inspect the repository. Perform Phase 2.0 only. Do not modify application code, install models, add dependencies, change billing products or run migrations. Create docs/plans/phase-2-audio-audit.md with the exact current Flutter/native/backend architecture, conflicts with the Phase 1 no-AI transition, OS/device support, TTS/STT candidates, privacy risks, reproducible performance benchmark plan and PR-sized implementation sequence. Mark existing versus proposed functionality. Preserve all uncommitted changes. Stop after the audit and request approval.

23. Definition of done
Phase 2 is complete only when:
- A Free user can listen to readable extracted text offline through an installed device voice and create editable source-linked text notes by speaking where verified on-device STT is available.
- No Free user can invoke cloud speech inference; no user can invoke cloud transcription.
- Optional local neural TTS is used only where it improves actual experience and meets resource/quality gates.
- A consenting Pro user can access premium cloud TTS within an enforced monthly allowance; exhausting it falls back to local listening.
- All speech modes preserve source provenance, canonical note identity and reading position semantics.
- No microphone audio is stored or transmitted; transcripts are editable text and may sync only under existing Pro rules.
- EN/ES/IT, real-device latency, memory, thermal, background, accessibility and privacy tests pass.
- Subscription, consent, provider cost and error safeguards are deployed and tested before cloud TTS is enabled.