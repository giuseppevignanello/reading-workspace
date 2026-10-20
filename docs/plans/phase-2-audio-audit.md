# Phase 2.0 — Mobile audio technical audit and implementation sequence

Date: 20 October 2026. Status: **audit approved; local-only direction approved; native baseline implemented, device acceptance pending**.

Repository baseline: `025565d592a5de25a4ec9d00161b53d951776220` plus the existing working tree. This report describes inspected source, not deployed behavior or native acceptance. Scope authority: [audio specification](../../reading_workspace_phase_2_audio_codex_spec.md), [workspace instructions](../../AGENTS.md), [documentation index](../README.md), [design document](../../design-doc.md), and [Phase 1 transition audit](no-ai-transition-audit.md).

Only this new report is delivered. No application code, dependencies, models, billing products, configuration, database migrations or existing documents were changed. No models were downloaded, providers called, credentials inspected, or migrations executed. External documentation research is separate from application traffic.

## Founder decisions after audit — current scope

The founder approved the audit/task sequence and native-first local audio, then explicitly deferred **all cloud audio generation** for the current scope. This later instruction supersedes earlier provisional cloud approvals and the cloud implementation branches below.

- Active scope: free native/offline TTS and strictly on-device dictation; typed notes when verified local recognition is unavailable. Optional local neural models may be evaluated after native baselines, subject to device qualification and model/runtime/voice rights review.
- Deferred: Phase 2D and tasks A17–A20 in their entirety, including provider integration, cloud endpoints, speech consent records, character allowance ledger, cloud budgets, premium voice UI and cloud audio cache. Do not build dormant cloud infrastructure or add speech billing products now. Earlier allowance/cache/provider discussions are not activation authorization.
- The app is unpublished. Keep AI chat/summarization removed from the intended product; the audit findings about remaining source/backend generation are still accurate until retirement is implemented and verified. No public-customer transition rollout is required on the supplied facts; preserve existing data and unrelated uncommitted work.
- The founder will supply a Samsung Android for testing; exact model/OS and access are pending. No Android device acceptance is implied. iPhone tooling and actual-device coverage remain outstanding before iOS acceptance.
- No cloud-text transmission consent flow or speech-provider privacy terms are needed for the current local-only feature. Microphone permission, clear local-processing/no-recording copy, offline-engine verification, storage/egress checks and applicable permission/store disclosures remain part of local dictation. Saved transcript text follows existing note export/sync rules; this decision does not remove those existing boundaries.
- Next implementation sequence: A00–A13, then optional A14–A16 if qualified, and A21 limited to accepted local branches. Remove A17–A20 dependencies from the active release path. The cloud sections below are retained solely as historical feasibility research and deferred backlog, not current requirements.

## 1. Findings and scope boundary

The local reader, source provenance, durable SQLite notes, explicit editor saves and subscription boundary are suitable foundations. **No TTS, STT, speech player, audio session coordinator, speech allowance or speech consent implementation was found.** Phase 2A–2E are new work; none passes acceptance today.

Phase 1 is incomplete. Mobile's bottom AI destination has been replaced by Collections in the uncommitted work, but reader AI, settings consent, purchase promises, web AI and backend generation remain. Default-disabled provider configuration is not retirement. Resolve the Phase 1 generation/customer policy before presenting an audio release as the no-AI product. Speech must never depend on `GroundedAi`, `AiMeter`, `ai_consent`, AI routes or their enabled flag.

Native installed TTS is the first delivery candidate. Strictly on-device STT is capability-dependent, not universal across the current supported OS range. Optional neural models and Pro cloud TTS remain separately gated enhancements. Free speech is not a paywall feature. No microphone upload or recording retention is permitted, even for Pro. Web receives ordinary synced text notes only.

The €2.99/€29.99 prices, 20,000 characters, audio cache limits, model lineup and provider are proposals, not current contracts. The existing code has no committed price pair or anniversary-based speech allowance.

## 2. Existing architecture and exact integration map

Paths below are repository-relative. “Proposed” modules do not exist yet.

| Area | Inspected files/modules | Existing functionality and implication |
| --- | --- | --- |
| Mobile entry/lifecycle | `apps/mobile/lib/main.dart`: `main`, `backgroundSync`, workspace/account setup, `SourceReader` | Flutter app initializes Workmanager; background sync checks secure token/identity, restores workspace mode, and exits without transport when cloud is inactive. No audio background service. Reader owns substantial selection/navigation/editor state; keep new coordinators outside this large widget. |
| Reader source model | `apps/mobile/lib/data/local_content.dart`: `LocalContent`; `main.dart`: `SourceReader.passageDisplay` | TXT/PDF/EPUB/article extraction yields passage maps, text and document `content_hash`. Local import retains original bytes before extraction; failed/scanned extraction does not justify OCR. `passageDisplay` applies margin omission and PDF/TXT reflow except `pre`/`code`. Narrate the same transient view, not PDF pixels or reader chrome. |
| Unicode projection | `apps/mobile/lib/widgets/reader_text.dart`: `ReaderText.selection`, `displayRange`; `repeated_page_margins.dart`: `RepeatedPageMargins` | Display UTF-16 selections map to raw Unicode code-point ranges and exact quotes; omissions are UTF-16 source ranges. Reflow removes line divisions/soft hyphens without rewriting source. This is reusable projection logic, **not** a sentence segmenter, general normalization map or engine timing adapter. Compose mappings rather than using displayed indices as raw offsets. |
| Reader navigation | `main.dart`: `SourceReader`; `widgets/paged_reader.dart`; `widgets/reader_annotations.dart`, `reader_search.dart` | Lazy indexed passages, paged mode, selection annotations and source jumps already exist. Audio follow/jumps must work in both modes without forcing visual follow or creating bookmarks. PDF original-view coordinates are not passage offsets. |
| Device resume | `lib/data/reading_checkpoint.dart`: `ReadingCheckpoint`; `store.dart`: `readerPosition`, `saveReaderPosition`, `setActiveReader`; `reading_preferences.dart` | Device metadata `reader_position:<stable-document-uuid>` stores `passage_id`/fraction; scroll writes coalesce at 600 ms. Active reader and appearance/preferences are distinct from synchronized `reading_progress`. Audio needs its own versioned hash/range-based position, not a second writer of scroll fraction. |
| Persistence and identity | `lib/data/store.dart`: `LocalStore`; `repository.dart`: `WorkspaceRepository` | SQLite schema v2: JSON `records`, `identities`, FTS5 with FTS4 fallback, `files` BLOBs, `metadata`, `outbox`. Stable UUIDs survive temporary/local and cloud integer-ID mapping. No audio tables or encrypted SQLite. Use workspace/document UUIDs for audio keys, not temporary integer IDs alone. |
| Note domain | `lib/data/repository.dart`: `createNote`, `createDraft`, `updateNote`, `duplicateNote`; `shared_notes.dart` | Source notes retain exact quotation and `metadata_json.source_reference`; non-draft canonical UUID `note_key`, shared attachments, historical snapshots, conflict versions and tombstones already exist. Voice transcript becomes ordinary authored note text; it never replaces `selected_text`/quoted source. |
| Editing surfaces | `main.dart` source note drawer; `widgets/note_editor.dart`: visual Quill editor; `workspace_note_editor.dart`: `WorkspaceNoteEditor`; `source_notebook_entry.dart` | Explicit save, passage-scoped buffers, draft authored body and separately attached notes. Dictation must confirm insertion into the active editor buffer and preserve formatting/selection, undo, failures and version conflicts. Drafts are **notes** with `metadata_json.kind = draft`, not source-document records. |
| Local/network boundary | `lib/data/api.dart`: `WorkspaceApi`; `repository.dart`: `cloudActive`, `localOnly`, `upgrade`; `mode.dart`: `CloudEntitlement` | API transport defaults off and rejects before HTTP. Local/migrating/synced modes and an expiry lease gate cloud. `LocalContent` has a separate source-site HTTP client for explicitly fetched articles. Zero backend traffic does not imply zero network traffic during capture or asset installation. |
| Migration | `lib/data/migration.dart`: `WorkspaceMigrator`; backend `Services/WorkspaceMigration.php`, `Http/Controllers/MigrationController.php` | Frozen UUID snapshot, original hashes, complete acknowledgement and atomic SQLite remapping before synced mode. Upgrade drains article jobs and pauses editing. No audio-session drain exists. Stop dictation before snapshot/account switch; never bypass `editable()` or partially activate sync. Preserve originals, notes, snapshots and unacknowledged work on every failure. |
| Billing | mobile `lib/data/billing.dart`: `StoreBilling`; backend `BillingController.php`, `SubscriptionController.php`, `Services/SubscriptionAccess.php`, `Models/Subscription.php`, `config/workspace.php` | RevenueCat is configured from explicit store actions; subscriber ID `reading-user-<id>`. Server verifies provider state. Stripe selects one configured price. Entitlement is `active` plus paid/trial/promotional provenance, dates and status; RevenueCat default key is `premium`, not a `workspace_pro` schema value. Do not rename provider IDs or reset paid terms for speech. |
| Authorization/API | `backend/routes/api.php`, `bootstrap/app.php`, middleware `RequireSubscription.php`, `TenantContext.php` | `/api/v1` with Sanctum and tenant context; cloud content is under `premium` middleware. Inactive returns **402 `subscription_required`**, not the spec's illustrative 403 `PRO_REQUIRED`. Account recovery/export exceptions remain. New cloud synthesis/usage/voices routes must maintain subscription and owner checks. |
| Cloud content | `backend/app/Http/Controllers/WorkspaceController.php`, `Jobs/ExtractDocument.php`, `Services/ArticleExtractor.php`, `EpubExtractor.php`; `database/migrations/*` | Laravel extraction, sync, note validation, encrypted original storage and PostgreSQL RLS exist. SQLite backend tests cannot prove RLS. Neither application-key encrypted originals nor local app-private SQLite constitutes zero-access encryption. |
| Web compatibility | `apps/web/src/App.tsx`, `types.ts`, `SubscriptionGate.tsx`, `MultiSourceAi.tsx` | React/TypeScript, Tiptap Markdown notes, code-point locators, subscription-gated content. No web audio work required. Verify voice-created Markdown notes and references render with existing sync; do not introduce audio URLs into note bodies/types. |
| Privacy/metrics | `docs/features/privacy-data.md`, `decisions/001-privacy-architecture.md`, backend `Services/Metrics.php`, `config/workspace.php` | Content-free monthly HMAC usage aggregates; backend telemetry config defaults true. No application analytics/crash SDK integration found in inspected app manifests/declarations. Deployment logs, OS engines and transitive SDK behavior are not audited by that absence. No dedicated speech privacy notice/model manifest found. |

Relevant existing regression files: mobile `test/reader_text_test.dart`, `repeated_page_margins_test.dart`, `reading_checkpoint_test.dart`, `device_preferences_test.dart`, `reader_rendering_test.dart`, `paged_reader_test.dart`, `selection_notes_test.dart`, `note_editor_test.dart`, `note_drawer_test.dart`, `note_deletion_test.dart`, `repository_test.dart`, `local_first_test.dart`, `workspace_flow_test.dart`; web `src/App.test.tsx`; backend `tests/Feature/{WorkspaceTest,SubscriptionMigrationTest,BillingProviderTest}.php`, `tests/Unit/SecurityTest.php`; `fixtures/note-formatting.json`; `scripts/verify-postgres.php`.

Read before future edits: feature docs [reading](../features/reading.md), [annotations](../features/annotations.md), [local-first](../features/local-first.md), [migration](../features/local-cloud-migration.md), [sync](../features/offline-sync.md), [subscriptions](../features/subscriptions.md), [AI](../features/ai.md), [privacy](../features/privacy-data.md), [capture](../features/capture.md), plus the affected directory's `AGENTS.md` (including backend). Every behavior PR updates its feature docs with user behavior, API/data contracts, implementation, validation and limitations. Add `docs/features/audio.md` during implementation; do not describe proposals as shipped. Architectural choices below require approved ADRs then, not an approval claim in this audit.

## 3. Flutter/native support and feasibility constraints

### Current build facts

- `apps/mobile/pubspec.yaml`: Dart `^3.13.5`, Flutter; existing packages include `sqflite`, `http`, secure storage, `pdfrx`, `archive`, `reader_mode`, XML/crypto, file picker, sharing intent, positioned list, Workmanager, RevenueCat and Quill. No declared `flutter_tts`, `speech_to_text`, `audio_service`, `audio_session`, `just_audio`, recorder or ONNX runtime; no corresponding speech feature flags found.
- `apps/mobile/android/app/build.gradle.kts`: compile SDK **37**, Java/Kotlin JVM **17**, min/target delegated to Flutter. Local SDK path from `android/local.properties` resolves to `/opt/homebrew/share/flutter`; its cached version is **3.47.7 stable** and `FlutterExtension.kt` currently defines min **24**, target **36**. These are resolved local defaults, not repository-pinned numeric min/target values. Revalidate in future CI/build artifacts; do not increase minimum OS to avoid implementing unavailable states. Release signing is `null`.
- `android/app/src/main/AndroidManifest.xml`: Internet permission, `allowBackup=false`, SEND text intent, PROCESS_TEXT query. No microphone permission, TTS/recognizer service queries or audio foreground-service declaration. `MainActivity.kt` only extends `FlutterActivity`; no custom speech channel.
- `ios/Runner.xcodeproj/project.pbxproj`: Runner and ShareExtension target **iOS 15.0**, Swift build setting **5.0**. `Runner/Info.plist` has `fetch` background mode and sync task identifier, no audio background mode or microphone/speech usage descriptions. `AppDelegate.swift` registers Flutter plugins and periodic Workmanager sync. Share extension handles URLs, not microphone input. No app-defined speech bridge found.
- These settings do not prove all packages support these floors, a signed build succeeds, or background audio is accepted by a store. Plugin transitive native constraints must be checked before selection.

### Platform constraints and candidates

| Capability | Proposed first choice | Required constraints / fallback |
| --- | --- | --- |
| iOS native TTS | `AVSpeechSynthesizer`, installed `AVSpeechSynthesisVoice`, narrow Swift bridge or audited `flutter_tts` | Enumerate locale/installed assets, test airplane mode. Convert `NSRange` from utterance UTF-16 through normalized text to raw source offsets. Audio session, remote command and interruption integration are separate work. |
| Android native TTS | `TextToSpeech`, `Voice`, `UtteranceProgressListener`, Kotlin bridge or audited `flutter_tts` | Exclude `Voice.isNetworkConnectionRequired`, verify installed locale data, add package visibility queries. Android has no general native pause; callback-based restart must preserve an absolute chunk base. `flutter_tts` documents pause emulation using range callbacks on API 26+, leaving API 24–25 needing honest sentence restart. Do not promise word callbacks from every OEM engine. |
| iOS dictation | Native Speech APIs, availability-gated new `SpeechAnalyzer`/`SpeechTranscriber` and `AssetInventory`; older `SFSpeechRecognizer` only with verified on-device support and `requiresOnDeviceRecognition=true` | New APIs cannot be the unguarded iOS 15 baseline. Confirm exact SDK availability/hardware/locale on an Xcode-equipped host. Probe before capture, explain asset downloads, use only volatile capture. No remote fallback if support/permission/assets are absent. |
| Android dictation | API 31+ `isOnDeviceRecognitionAvailable` and `createOnDeviceSpeechRecognizer`; API 33+ locale support/download checks where available | API 24–30 has no equivalent dedicated platform path to assume safe. Generic `createSpeechRecognizer` or an offline preference flag alone is unacceptable. Typed notes until an approved local fallback qualifies. OEM locale/session limits require actual-device evidence. |
| Playback integration | Evaluate `audio_service` + `audio_session` or narrow native media/focus integration | Workmanager sync is not an audio service. Android media playback foreground service/notification/start restrictions and iOS active audio/background/remote commands need review against chosen target SDK. Stop mic capture on background by default; background dictation is not a promised feature. |
| Generated audio | Separate source adapter, evaluate `just_audio` | For local neural/cloud bytes only. Do not force OS-managed native speech through a byte-generating interface. Never use a synthesize-to-file path for dictation. |

`flutter_tts` is a candidate, not selected: inspect pinned native source for offline voice metadata, callbacks, lifecycle and pause behavior before adding it. `speech_to_text` is only an evaluation candidate: its package API/documentation alone does not prove dedicated on-device recognizer creation, locale asset handling or no remote fallback. Prefer a narrow bridge if those properties cannot be demonstrated. No package was installed or version selected.

Primary research checked 20 October 2026: [Android recognizer](https://developer.android.com/reference/android/speech/SpeechRecognizer), [Android voice network flag](https://developer.android.com/reference/android/speech/tts/Voice), [Apple on-device request](https://developer.apple.com/documentation/speech/sfspeechrecognitionrequest/requiresondevicerecognition), [Apple SpeechAnalyzer](https://developer.apple.com/documentation/speech/speechanalyzer), [Apple WWDC Speech integration](https://developer.apple.com/videos/play/wwdc2025/277/), [flutter_tts](https://pub.dev/packages/flutter_tts), [speech_to_text](https://pub.dev/packages/speech_to_text), [audio_service](https://pub.dev/packages/audio_service). Apple API pages returned limited dynamic content; exact new-API deployment availability must be verified in the selected SDK. Apple's sample includes recording persistence and generative title examples: neither belongs in this product.

## 4. Phase 1 conflicts and proposed contract decisions

1. **Retirement is incomplete.** `main.dart` retains source AI calls (`ai/ask`, `ai/summarize`), AI settings and “Cloud sync & AI subscription” copy; `lib/multi_source_ai.dart` remains. Web retains AI assistant navigation, reader AI and `ai_consent`. `backend/routes/api.php`, `AiController`, `GroundedAi`, `AiMeter`, models, conversation export and schema remain. `docs/features/ai.md` explicitly acknowledges partial navigation removal. Keep existing records/history, originals and encryption keys. Coordinate with Phase 1 T00–T03 retirement/customer policy; optional later cleanup is not an audio dependency. Do not remove routes/tables or change flags in this audit.
2. **Documentation still conflicts.** `design-doc.md`, subscription/privacy docs and current purchase UI still describe AI as a paid benefit. The Phase 1 audit is a proposal with a stop gate, not proof all tasks ran. Reconcile product promises before rollout; speech ML does not authorize generic AI generation. Local engineering can be isolated once approved, but a no-AI release requires verified retirement evidence and existing-customer policy.
3. **Meter/consent cannot be repurposed.** `AiMeter` uses calendar `Y-m`, requests/tokens, independent PostgreSQL transaction and no speech idempotency/reservation ledger. `ai_consent` is one Boolean for existing generation. New versioned, revocable speech consent and character accounting must be independent; no migration from old consent, counters or conversations.
4. **Subscription semantics differ.** Existing verified paid/trial/promotional access, legacy price IDs and `premium` entitlement remain authoritative. Decide speech eligibility for trials/promotions, stacked subscriptions, restore, upgrades and grace periods explicitly. Current snapshot has no stable speech anniversary lineage; deriving periods from the latest webhook row or its `ends_at` risks duplicate/reset allowances. Require canonical original anchor and stable entitlement lineage without changing existing paid access.
5. **API names/errors are illustrative.** Proposed `/api/v1/speech/*` can follow current routing, but do not change shared 402 middleware to match a spec example. Use current inactive error; define speech-specific consent/quota/period/provider errors in `docs/api.md`. Synthesis, usage and curated cloud voice reads remain subscribed and owner-authorized. Consent withdrawal can be authenticated outside `premium`, like recovery, so expiry cannot prevent revocation. No STT/upload-microphone endpoint.
6. **Local-only Pro cloud speech is unresolved.** Today `localOnly()` disables backend transport and upgrade performs full migration. A paid account must not silently enable transport/migrate its library to narrate a local document. Safe initial default: cloud speech only in an explicitly enabled subscribed cloud workspace; local mode always uses installed/local engines. An ephemeral local-document cloud-speech mode requires a separately approved scoped transport/consent design, not flipping `backendEnabled` or forcing migration.
7. **Source identity and cache IDs need extension.** Use workspace UUID + document UUID + source hash + passage/range + locale + voice/engine/model revision + normalization and filter versions + synthesis settings in cache identity. The illustrative spec hash omits some of these dimensions. Keep provider retry idempotency distinct from cache identity: repeated playback of existing bytes is free, a genuinely new synthesis is accounted. Don't store plaintext source text or private cross-account caches.
8. **Draft context differs from a source.** A writing document is a `notes` record, sometimes with shared attachments and historical snapshots. Dictation into it updates only the chosen authored buffer after confirmation; never fabricate `document_id`, create quotation text from a transcript, or fan out attachment copies.

## 5. Privacy and integrity risk register

| Risk | Required control / independently observable evidence |
| --- | --- |
| OS/plugin recognition silently contacts a server | Dedicated on-device creation/enforcement; unavailable on any ambiguous path. Inspect pinned native code and test both network-enabled interception and airplane mode per locale/device. A successful offline run alone cannot prove the online path stays offline. Include OS speech-service traffic where observable; app HTTP spies are insufficient. |
| Recording survives in temp files, backup, SDK diagnostics or crashes | Volatile buffers only; no recorder-file API. Review OS API/provider guarantees, app container/temp/SQLite/WAL/export/backup snapshots before/after stop, cancel, denial, crash and process kill. Inspect logs/crash tooling. Document limitations of observing OS-owned storage; do not claim byte-zeroing of managed memory or universal proof from a proxy. |
| Transcript or source leakage through diagnostics/media controls | Content-free counters, redacted request/response tracing; no bodies, transcript drafts, signed URLs or text in exception/analytics logs. Decide whether lock-screen title/artwork must be generic to avoid private source titles. |
| Speaking source changes canonical text or range | Immutable raw passages/hash; compose display → normalization → engine mapping. Validate exact quote/code-point bounds, hidden-only ranges and stale hashes; stop/invalidate speech on extraction change, preserve notes without guessed reattachment. |
| Wrong account/workspace receives transcript or cached audio | Session generation token + captured workspace UUID, document/note key and revision; cancel and release mic before account/mode/migration transitions. Confirm user buffer recovery in its originating workspace only. Partition caches/positions; no shared source cache. |
| Audio playback corrupts reading state | Separate audio metadata; advance only on confirmed spoken progress, never prefetch completion. Follow is explicit. Rotation/reflow/paged mode/process restart cannot overwrite bookmark or visual checkpoint. |
| Consent revocation races with prefetch | Versioned consent; recheck before each outbound provider request, cancel queued work, close stream on revocation. Already transmitted text cannot be recalled; explain this accurately. No automatic alternate cloud vendor. |
| Exhaustion/concurrency or ambiguous provider failure overspends | Atomic character reservations plus account/global budget reservations before calls, user-scoped idempotency, reconciliation. Unknown/possibly billed outcomes retain exposure until reconciled, not immediate reservation release and retry. Fail closed on database/budget failure. |
| Cache/export/model cleanup deletes user work | Models/audio outside originals and note storage, excluded from backups and normal export, bounded TTL/size and removable. Account/migration invalidation never deletes source originals, notes or recovery snapshots. |
| New download/SDK breaks anonymous startup | Lazy engine/asset initialization, explicit download choice/size/network policy; no remote flag fetch, SDK configuration, telemetry or model acquisition at launch. Model download is network activity, not remote inference; communicate both facts. |
| Cloud/model terms unsuitable | Per-provider processor, retention/training, region and content-use review; per-model/voice/dataset redistribution evidence. No zero-access or store-acceptance claims. |

Current Android backup is disabled; that does not prove iOS cache exclusions or future plugin temp behavior. Existing local ZIP contains readable records/originals; transcripts saved as notes will be included like any note. Saved text may sync under existing Pro consent, while microphone audio must never sync. Existing 90-day cloud recovery policy does not define generated audio TTL or model storage policy.

## 6. Candidate shortlist; no selection or installation

| Candidate | Role / evaluation order | Disqualifiers or unresolved evidence |
| --- | --- | --- |
| Installed OS voices | Default TTS for all users, first benchmark baseline | Missing/offline-ineligible language pack or OEM network requirement; do not imply EN/ES/IT voice parity on every phone. |
| Native on-device recognizers | First STT choice where verified supported | Unsupported OS/hardware/locale/assets; typed fallback. Test partial revision behavior and recognition timeouts. |
| [sherpa-onnx](https://github.com/k2-fsa/sherpa-onnx) | Offline TTS/streaming ASR runtime and Flutter/FFI candidate | Runtime examples are not redistributable EN/ES/IT voice guarantees. Pin runtime/ABI and each model separately; measure isolate/native threading, cancellation, memory and thermal behavior. |
| Piper/VITS-family voice assets | Lightweight local TTS candidates per language | Current [OHF Piper runtime](https://github.com/OHF-Voice/piper1-gpl) is a GPL-family distribution consideration, not an assumed permissive dependency. Model-card, dataset/voice and runtime obligations need separate review. A VITS model via another runtime still needs its own rights audit. |
| Kokoro-family | Optional quality/latency experiment on capable hardware | Exact release, EN/ES/IT voice coverage, licenses and mobile sustained speed remain unverified. No support or quality claim; eliminate if any launch locale lacks acceptable output. |
| Lightweight sherpa-compatible local ASR | Optional fallback for unsupported native STT | Independently qualify EN/ES/IT WER, streaming latency and memory; no automatic bundling or download. |
| Google Cloud Chirp 3 HD | First cloud quality/cost benchmark candidate, Phase 2D only | [Streaming quickstart](https://docs.cloud.google.com/text-to-speech/docs/create-audio-text-streaming) still labels bidirectional streaming Preview; retain short request/response chunks as a feasibility alternative. [Pricing](https://cloud.google.com/text-to-speech/pricing) lists $30/million characters beyond applicable free usage: 20,000 × $30/1,000,000 = **$0.60**, excluding retries/egress/taxes/fees. No margin claim or dependence on free tiers. |
| Azure neural TTS | Comparison candidate for supported EN/ES/IT voices and short-chunk delivery | [Official overview](https://learn.microsoft.com/en-us/azure/ai-services/speech-service/text-to-speech) establishes a TTS offering, not our selected voice/region, current price, retention agreement or latency. Collect these before a paid benchmark. |

Model evidence sheet, required before any distribution: upstream URL/commit, runtime version/license, model and voice filenames/version/SHA-256, locale coverage, weight/voice/dataset licenses and commercial redistribution permission, attribution, compressed/installed size, ABI/CPU requirements, trusted HTTPS source, signature/hash verification, atomic install/rollback and backup exclusions. No candidate is approved by this report.

## 7. Reproducible benchmark and acceptance protocol

**Not run in Phase 2.0.** This is a protocol to approve and implement, with no fabricated measurements.

### Corpus, equipment and method

1. Version a nonprivate, redistribution-permitted corpus manifest: at least **30 passages per EN/ES/IT language** (90 total), balanced across article/EPUB/extracted PDF/TXT. Preserve exact raw text, source hash, passage/range, expected displayed/spoken text and normalization version. Include dates, numbers, abbreviations, citations, headings, footnotes, URLs, very long paragraphs, hyphens/margins, combining accents, emoji/surrogates and RTL offset fixtures. A scanned PDF must report unavailable without OCR.
2. STT corpus: consented speakers reading reference notes plus conversational notes, accented English/Spanish/Italian, quiet/noisy rooms and route changes. Research recordings/reference audio, if used, live in a separate approved QA harness with participant rights; the **application itself never records them to disk**. Include live microphone dictation. Freeze WER normalization (case/punctuation/tokenization) and report punctuation separately; do not normalize away meaningful numbers or names.
3. Devices: real older low-memory Android covering API 24–30 fallback, midrange API 31/32, recent API 33+ Android; oldest app-supported iPhone/iOS combination and recent iPhone supporting the new APIs. Record actual model, OS/build, RAM/free space, CPU/ABI, engine/voice/model hashes/assets, locale, output route, battery, power/thermal state, app commit/build/profile-release mode, runtime versions and corpus hash. Do not replace absent devices with emulator results. Availability and locale failures are results, not exclusions from the report.
4. For each eligible device × engine × locale, collect **30 cold and 30 warm trials** with a fixed seeded sample/order; disclose all failures/timeouts and denominators. Cold means fresh process/unloaded engine; model-download time is reported separately. Warm means prepared engine after a fixed warmup. Use monotonic timestamps, measure first **audible** sound with calibrated loopback/external capture, not merely a start callback. Capture tap → request → first bytes → first sound separately for cloud.
5. Run sustained neural synthesis for ≥10 minutes of output, foreground playback for 30 minutes, dictation for 10 minutes (record native time-limit segmentation), then lock screen, Bluetooth/wired/speaker, call/focus loss, low battery and heat/memory pressure scenarios. Measure frame timings, peak process RSS plus available system-engine metrics, thermal warnings, battery change and underruns. RTF = synthesis wall time / produced audio duration; report cold startup separately.
6. Offline test after explicitly installing assets: airplane mode plus verified Wi-Fi/cellular disabled. Also test with networking enabled and controlled proxy/device-level capture, observing app and speech-service behavior where possible. No backend calls for anonymous speech, no microphone egress for Free **or Pro**, no persisted audio after stop/cancel/crash. Record visibility limits; TLS opacity cannot establish payload absence by itself.
7. Cloud tests only after provider/cost/consent approval, using synthetic public text, capped sandbox credentials and bounded concurrency. Record stable Wi-Fi/cellular RTT/jitter/loss and actual billable character rules. Test first-chunk/continuous audio, disconnects, partial provider billing, cancellation, retries, consent revocation and exhausted/expired/free states. Measure a counterfactual provider-call spy: forbidden states must produce **zero** calls.
8. Blind randomized TTS ratings by native speakers per locale (proposed ≥5 raters) for intelligibility, pronunciation, naturalness, prosody and fatigue, 1–5 with a fixed rubric. Compare against installed native baseline, disclose rater count and disagreement. Approval must define the quality-improvement threshold before neural auto-selection. No automatic mixed-language quality claim.
9. Store sanitized results as CSV/JSON plus a report: run ID, corpus ID/hash (not text), device/build, engine/voice revision, locale, cold/warm, duration, latency, RTF, memory/thermal/frame metrics, errors, WER and rating summaries. Include scripts/harness commit, exact reproduction commands, timestamps and network conditions; keep private audio/text/credentials out of Git. Report p50, nearest-rank p95 and failure rate per cell, never hide slow phones in a pooled mean.

### Candidate engineering gates from the spec

| Measurement | Proposed gate / action |
| --- | --- |
| Native warm first audible sound | p95 < 0.75 s per eligible locale/device |
| Local neural first sound | p95 < 2.5 s on qualified devices; cold/warm separated |
| Neural throughput | sustained RTF ≤ 0.5; otherwise retain native default |
| Cloud first sound | p95 < 2.5 s stable Wi-Fi; < 4 s good cellular, network conditions reported |
| Playback gaps | fewer than 1 audible gap per 30-minute qualified foreground run; report underruns and human listening |
| STT first partial / final after stop | p95 < 1.5 s where partials supported / < 2.0 s final |
| STT quality | WER ≤ 15% quiet clear read speech **per language**; accent/noise/conversational results separately |
| Resources | no OS memory kill in 30-minute playback + 10-minute dictation; no sustained inference jank; measured thermal/battery results |
| Privacy and authorization | no backend requests for anonymous speech; no microphone egress/persistence; zero provider calls for inactive/free, nonconsented, exhausted or kill-switched requests; zero cross-user reads/synthesis |

Resource caps and thermal auto-selection thresholds need numeric device-specific approval after baseline data. Missing results mean unqualified, not passed. Poor voice quality or speed keeps native TTS as default; unsupported STT keeps typing. Phase 2D can be deferred without blocking accepted free features.

## 8. Independently testable implementation tasks

The founder approved the local sequence after this audit: A00–A13, optional evaluation A14–A16, and local-only A21. A17–A20 are **deferred and not authorized**. Task details remain implementation plans, not completed work. IDs are audio-specific `Axx`, separate from Phase 1 `Txx`. Each task is a bounded PR; if both platforms do not fit one review, split native work by platform while keeping the same contract fixtures. Every PR records changed files, schema impact, commands/results, device evidence, privacy implications, rollout/deployment and rollback. Features default off using local/static configuration, with no anonymous remote flag fetch.

Dependency graph:

```text
A00 review/ADRs ─ A01 contract fixtures ─ A02 source mapping ─ A03 coordinator/position
                          │                                  ├─ A04 Android TTS ─┐
                          │                                  └─ A05 iOS TTS ─────┤
                          └─ A06 localization/UI foundation ─────────────────────┴─ A07 reader controls
A04/A05 + A03 ─ A08 media/background ─ A09 free-TTS device gate (2A)
A01 ─ A10 Android STT ─┐
A01 ─ A11 iOS STT ─────┴─ A12 dictation/note integration + A03/A06 ─ A13 STT privacy gate (2B)
A09/A13 ─ A14 model/license evaluation ─ A15 model manager ─ A16 neural adapter/qualification (2C)
A00 + Phase 1 policy + provider approval ─ A17 cloud API/consent ─ A18 allowance ledger
A18 + budgets/provider terms ─ A19 provider adapter ─ A20 generated audio/cloud client (2D)
accepted free branch + any accepted optional branches ─ A21 release evidence (2E)
```

Free TTS and STT can be developed independently against shared contracts. Optional 2C does not block 2D, nor does either block a free release. Phase 1 server/UI retirement and customer-policy evidence gate a no-AI release and cloud activation, not deletion of history or completion of every unrelated Phase 1 export/storage task.

### A00 — Approve audit boundaries and architectural decisions

- Scope/files: this plan; proposed `docs/decisions/017-mobile-speech-boundaries.md` (check next available ADR number), eventual audio feature doc; reconcile Phase 1 policy references. Decide engine lifecycle, separate positions, unavailable behavior, local-only cloud default and OS compatibility. No schema/dependencies.
- Test/exit: reviewer accepts platform matrix, data-flow/threat model and Phase 1 dependency; operator establishes customer/deployment status without putting private content in Git.
- Rollout/rollback: documentation only; defer disputed optional branches without changing existing behavior.

### A01 — Immutable speech contracts and reusable fixtures

- Scope: proposed `apps/mobile/lib/audio/speech_types.dart`, fake engines and test fixtures; source/session identifiers, source spans, availability reasons and bounded event contracts. Keep native direct playback distinct from generated audio. No schema/native dependency.
- Tests: code-point/UTF-16 fixtures, stable identity, unknown engine/locale, immutable ranges, fake callbacks including cancellation. Existing notes/API unchanged. Update `docs/features/audio.md` proposed contracts.
- Rollback: remove unused consumer-free modules; no stored data affected.

### A02 — Shared visible-text projection and sentence segmentation

- Scope: `widgets/reader_text.dart`, `repeated_page_margins.dart` only if needed; proposed `audio/speech_text.dart`, fixtures and focused tests. Extend reusable projection without changing source extraction or visual semantics. No schema.
- Tests: EN/ES/IT boundaries/abbreviations, long paragraphs, omissions/line joins, emoji/combining/RTL, quote parity, source-map coverage and stale hash rejection. Regression existing reflow/selection/paged tests.
- Rollback: disable speech mapper; persisted passages/annotations remain byte-identical.

### A03 — Playback coordinator and separate local audio position

- Scope: proposed `audio/audio_coordinator.dart`, `data/audio_position.dart`, existing store metadata adapter, fake-engine tests. Session tokens, bounded queue/prefetch, seek/voice switch/sleep timer, stop on workspace changes. Add versioned workspace/document-UUID/hash/range audio metadata; no SQLite schema version bump expected, no synced progress fields.
- Tests: late events, stop/seek races, errors, restart, UUID remap, stale extraction, clock-independent timer, prefetched-but-unspoken position, local/migrating/synced/expired transitions. Verify unchanged visual checkpoint/bookmark and zero HTTP.
- Rollback: disable coordinator and ignore new metadata; retain it safely, never rewrite source or old resume state.

### A04 — Android offline native TTS adapter

- Scope: proposed Kotlin/channel adapter or approved pinned plugin, `MainActivity.kt`, manifest TTS query, Dart adapter, platform tests. Package/lock changes only after review in this future PR. No data migration.
- Tests: init/locale/voice failures, network voice exclusion, missing pack, API 24–25 sentence restart, 26+ range rebasing, pause/stop/dispose and stale callbacks. Device airplane-mode EN/ES/IT baseline.
- Rollout/rollback: Android local flag off until A09; hide controls/dispose engine, retain audio metadata and reader behavior.

### A05 — iOS native TTS adapter

- Scope: Swift/channel or approved plugin adapter and build integration; availability/voice enumeration/callback conversion. No speech-recognition permission needed for listening. No data migration.
- Tests: installed voice/locale unavailable, UTF-16 range projection, pause/resume/dispose and stale callbacks. iOS device airplane-mode baseline. Test adapter independently with A03 fake controller.
- Rollout/rollback: same as A04 per platform; no unsupported background promise before A08/A09.

### A06 — Localized accessible speech UI foundation

- Scope: mobile localization resources/wiring (no `.arb` speech catalogs found today), voice/availability/permission/consent copy and semantics; coordinate with Phase 1 localization work rather than introducing two systems. No remote config or schema.
- Tests: EN/ES/IT fallback/long strings, semantic controls, reduced motion and text scaling. Manual language review; do not promise untranslated existing app screens are localized.
- Rollback: hide unused controls; preserve locale preferences and typed-note access.

### A07 — Reader listening controls and follow behavior

- Scope: `main.dart` `SourceReader`, paged reader interfaces and proposed controls; voice/rate/start-from-selection, previous/next sentence, explicit follow and resume. Data: A03 metadata only.
- Tests: both reading modes, selection/raw offsets, missing readable text/scanned PDF, reflow/margin settings, rotation, unopened distant passage, stop/reopen and no unsolicited bookmark/sync writes. Widget plus A04/A05 device integration.
- Rollback: hide player behind local flag; reading, annotations and stored audio position survive.

### A08 — Media session, focus, interruptions and background

- Scope: approved audio-service/session dependency or native service, Android manifest/service/media notification, iOS audio mode/remote commands/session and coordinator integration. Review chosen target SDK requirements; no fake silent playback or Workmanager inference loop.
- Tests: headset/lock controls, calls, focus/route changes, process/background transitions, timer, mic arbitration, no duplicate engines and lock-screen metadata privacy. Actual Android/iOS required.
- Rollback: disable background/remote integration or audio flag; foreground reader unaffected. No forced OS minimum change.

### A09 — Native TTS acceptance harness and 2A gate

- Scope: proposed device integration harness and benchmark/result docs from section 7; feature reading/local-first docs and status. No production telemetry or schema.
- Tests: complete offline/network-enabled baseline, latency/device matrix and A07/A08 scenarios, migration/account races, accessibility/VoiceOver/TalkBack coexistence. Record unavailable packs honestly.
- Rollback: keep per-platform rollout off on failed cells; do not silently use network voices.

### A10 — Strict Android on-device dictation adapter

- Scope: dedicated recognizer Kotlin/channel, microphone permission and recognizer visibility queries; availability/locale/asset state machine. Do not start a background microphone service. No database or recorder files.
- Tests: API 24–30 unavailable, 31+ missing service, 33+ locale checks, denied/revoked permission, assets missing, partial revisions, native timeout, stop/dispose, and assertion that generic recognizer creation is never used. Network-enabled and airplane-mode device QA.
- Rollback: disable adapter and show typing; release mic/buffers, retain confirmed text in its own workspace.

### A11 — Strict iOS on-device dictation adapter

- Scope: Swift bridge, just-in-time microphone/speech rationale as required by chosen APIs, supported old/new API branches and explicit system asset download state. No recording file or database schema.
- Tests: on-device support false, forced on-device request, locale/hardware/asset failure, denial/revocation, volatile/final replacement, stop/dispose. Compile minimum-OS branch and verify supported iPhones in both network states.
- Rollback: disable dictation; typing remains; never fall back to remote recognition.

### A12 — Dictation preview and canonical note/draft integration

- Scope: proposed `audio/voice_note_coordinator.dart`, source drawer/notebook and Quill editor insertion actions; use repository note methods and existing explicit save. No new note type, audio column or sync API.
- Tests: pause TTS and offer explicit resume; transcript edits/cancel/retry; incremental replacement without duplication; confirm insert at editor selection with formatting/undo; source quotation unchanged; `note_key`, attachment reuse, tombstones and conflicts retained. Transition to migration/account switch stops recognition before target changes; no save to another workspace. Web renders synced transcript as ordinary text/Markdown.
- Rollback: hide mic action; retain saved text/unsaved user buffer under original rules; no note conversion or cleanup.

### A13 — STT privacy and 2B acceptance gate

- Scope: QA inspection harness/report, audio/annotation/privacy docs. No recorder or analytics dependency.
- Tests: section 7 latency/WER per locale, app storage/WAL/temp/export/log/crash and egress inspection, no cloud STT route, permission and interrupted session recovery, background/lock stop policy, source/draft integration. Document OS visibility limits.
- Rollback: disable dictation by unsupported locale/device or globally; keep typing and saved notes.

### A14 — Local neural candidate/license benchmark gate

- Scope: separate evaluation branch/harness, exact manifests and report; no default production model/dependency until accepted. Requires A09/A13 baselines, rights review and approved test devices/downloads.
- Tests: every candidate's version/hash/rights evidence and EN/ES/IT quality, first sound/RTF, 30-minute memory/thermal/battery. Test STT fallback separately if proposed. Reject candidates on inadequate rights or performance.
- Rollback: discard evaluation assets outside source/user-data storage; native engines remain the product baseline.

### A15 — Optional verified model manager

- Scope: proposed `audio/models/*`, downloader/registry/storage settings and approved dependency/FFI packaging; app-private nonbackup model directory. Manifest versions only; no source-schema migration.
- Tests: opt-in/Wi-Fi preference, low space, interrupted download, SHA mismatch, atomic install/revert, corrupt/unsupported model, remove active model and restart. No startup fetch or user-original deletion.
- Rollback: disable downloads/select native; retain removable verified assets until explicit removal, no forced model download at upgrade.

### A16 — Neural adapter and device qualification

- Scope: approved runtime/voices, background worker/isolate, generated audio adapter as needed, calibration/thermal fallback and settings. Keep local neural free. No cloud schema.
- Tests: section 7 sustained gates, stale callbacks/cancellation, off-UI inference, memory pressure, all qualified locales and fallback. STT model is a separately qualified subtask, not implied by TTS acceptance.
- Rollback: select native and stop inference/unload models; user may remove assets without deleting notes/originals.

### A17 — Cloud speech capability and separate consent contract (disabled)

- Scope: proposed backend speech controller/policy/consent service/routes, `docs/api.md`, audio/subscription/privacy docs; additive consent record migration with owner/RLS if needed. Preserve `premium`/402, existing billing identifiers and AI retirement. Decide cloud-only workspace transport boundary before client work.
- Tests: unauthenticated/inactive/cross-user access, consent version/withdrawal on expired account, no inference capability without explicit consent, no legacy `ai_consent` inheritance, old clients/recovery unaffected. No provider adapter invoked.
- Rollout/rollback: backend first, cloud flag false; disabling endpoints retains consent audit/history and existing subscriptions. Never roll back by dropping user data.

### A18 — Anniversary allowance and idempotent reservation ledger

- Scope: separate speech period/request/consumed/reserved and cost-exposure services, new additive migrations/indexes/RLS; reconcile command, immutable entitlement anchor/provenance. No edit to historical migrations or AI counters. Final allowance/eligibility/counting policy approved first.
- Tests: UTC original-anchor monthly boundaries, Jan 29–31, leap years, annual monthly refresh, trials/promotions, renewal/restore/replayed/delayed webhooks, cancel/resubscribe, plan changes and concurrent subscriptions. PostgreSQL parallel requests/retries obey `consumed + reserved <= included`; account/global budgets and ambiguous outcomes cannot overspend. Idempotency reused with different payload is rejected using a nonplaintext fingerprint.
- Rollout/rollback: schema/service before synthesis, disabled/report-only until validated; stop new reservations/provider calls, retain ledger/anchors and reconcile in-flight requests, no destructive down migration.

### A19 — Approved cloud provider adapter and operational safeguards

- Scope: backend adapter, request limits/timeouts/binary validation, bounded streaming/chunks, global kill switch, cost budgets/reconciliation and content-free alerts. Credentials only in secret management; no new billing product.
- Tests: spy proves zero calls for Free/inactive/nonconsented/exhausted/kill-switch/database failure; tenant authorization for server document/hash/ranges. Pre-provider failures release reservation; timeouts/partial streams/disconnects track possible charge without duplicate retry. Limit response/audio sizes, concurrency and account/global monetary exposure. Approved capped real-provider sandbox validates counting and partial-billing assumptions.
- Rollout/rollback: A17/A18 deployed first; limited canary after founder approvals. Kill new cloud work, cancel where safe, reconcile charges, preserve local playback and ledgers.

### A20 — Premium generated audio client and local fallback

- Scope: scoped authorized API/binary transport, proposed cloud engine/byte player and curated voice/consent/allowance UI, optional explicitly approved bounded cache. No microphone endpoint or forced workspace migration. Backend support before client flag.
- Tests: only selected chunks transmitted after consent, max 1–2 ahead, voice/locale/format allowlist, cache identity/settings/isolation/TTL/exclusions, valid replay without another synthesis, seek/stop cancellation, revoke/expire/period-change/retry, exhausted fallback at confirmed sentence boundary with no skips/duplicates. Local-only/anonymous never enable backend for listening. Device cellular/Wi-Fi benchmarks and intercepted privacy QA.
- Rollback: cloud flag off; local voice remains available. Purge only generated cache if policy requires; keep all sources/notes and allowance accounting. No paywall promise before end-to-end acceptance.

### A21 — Release hardening, documentation and staged rollout

- Scope: approved free/optional branches only; audio and affected feature docs, `docs/{status,testing,release-checklist,architecture,deployment}.md`, user help, privacy/processor declarations, native permission/store disclosures and Phase 1 copy reconciliation. No billing product change implied.
- Tests: selected branch full suites, actual PostgreSQL RLS/concurrency on approved test DB, real device/locale/network/background/accessibility matrix, privacy/log audit, release signing and rollout/kill-switch rehearsal. Record exact evidence/builds and remaining unavailable device cases; mocks do not establish platform/store/provider acceptance.
- Rollback: disable only failed audio branch or return to accepted client; preserve schema/metadata/notes/originals/history. Never enable retired generation as rollback.

## 9. Validation performed and environment limits

This Phase 2.0 delivery used read-only source/configuration searches, manifest/package inspection, public primary documentation, tool-path checks and content-hash preservation checks. All 390 preexisting tracked/untracked files in the inventory retained identical SHA-256 hashes; the only added file is this report. The new report also passed whitespace validation. **No application tests or benchmarks were run**, avoiding migration-backed backend test setup and unnecessary generated-file changes for a documentation-only audit. Existing test counts in feature docs/Phase 1 audit are historical evidence, not rerun results here.

- Flutter/Dart, PHP, Node and Android `adb` are present. `adb version` reports platform-tools 37.0.1. No daemon was started, phone inventory queried or device performance inferred.
- `xcode-select -p` points to `/Library/Developer/CommandLineTools`; `xcodebuild -version` fails because the active developer directory is not Xcode. iOS build/device validation is unavailable with the active toolchain; whether another Xcode installation or test phone exists is unknown. Do not change developer selection without a subsequent implementation need.
- The Flutter SDK is outside writable workspace roots; the earlier Phase 1 audit records SDK-cache permission failure. This audit read cached version/defaults without invoking Flutter or changing SDK state. Future execution needs a writable/approved toolchain.
- No checked-in GitHub/GitLab CI configuration or mobile device integration-test harness was found. Existing mobile unit/widget/SQLite FFI tests and mocked backend/web suites are useful but cannot certify native audio/privacy/background behavior. Actual phone availability and release infrastructure remain to be established.
- Future commands, **not executed here**: `cd apps/mobile && flutter analyze --no-pub` and focused `flutter test --no-pub test/<affected_test>.dart`, then full mobile suite; web build/lint/tests for note compatibility; backend focused authorization/domain tests then full suite using isolated test storage/database. Tests may run schema setup in a disposable database: this does not authorize production migrations. `php scripts/verify-postgres.php` only with an approved test instance/restricted runtime role; add speech tables to verification after their approved schema PR.

Preexisting modified files: mobile `lib/main.dart`, `test/workspace_flow_test.dart`; web `src/App.css`, `src/App.test.tsx`, `src/App.tsx`; feature docs `ai.md`, `capture.md`, `local-first.md`, `organization-search.md`. Preexisting untracked content: `apps/mobile/lib/widgets/workspace_home.dart`, `apps/mobile/test/workspace_home_test.dart`, `docs/plans/no-ai-transition-audit.md`, `docs/screenshots/web-home-desktop.png`, `docs/screenshots/web-home-narrow-dark.png`, and the supplied audio spec. These are baseline evidence and must not be reverted or absorbed into an audio implementation by assumption.

## 10. Approval gates and open decisions

The Phase 2.0 review gate was satisfied by founder approval. The subsequent local-only scope decision governs future work: proceed with the approved local sequence; do not implement or activate cloud speech. This documentation update performs no application implementation, dependency/model installation, migration, billing change or data cleanup.

Native-first contracts and typed fallback on unsupported devices are approved. Remaining implementation work: choose bridge versus audited plugin after native source inspection; establish actual Android/iPhone QA access and usable Xcode/Flutter tooling; coordinate Phase 1 retirement/customer/history policy and localization ownership. Model/runtime/voice rights and measured qualification need separate approval before 2C distribution.

Phase 2D is deferred in full. Only if the founder later reopens cloud development would approval need to cover:

1. Provider/region/voice lineup, tested latency/quality, processor/training/retention terms and imported-content use rights.
2. Character allowance, provider counting rules, monthly/annual UTC anchor, trials/promotions/grace/multiple-subscription policy and existing-Pro benefit eligibility. No price/product/legacy-entitlement change by default.
3. Unit economics in EUR/USD including tax, store/payment fees, retry/partial synthesis, streaming/egress and operational costs; per-user/global cost caps, alerts, owner and kill-switch procedure.
4. Versioned cloud-text consent wording, revocation/in-flight behavior, privacy/store declarations and whether a separately consented local-document transport is allowed. Purchase and old AI consent do not authorize transmission.
5. Whether any generated audio cache is permitted, exact size/TTL/backup exclusion, provider reuse rights and quota treatment. No full-book archive/export or cross-account sharing.
6. Verified backend entitlement, ledger concurrency/RLS, privacy and real-provider canary evidence before any paywall advertises premium listening.

Fixed requirements need no reopening: no cloud STT, no retained microphone recordings, free compatible local speech, EN/ES/IT scope, no generic generative AI revival, no automatic overages/top-ups and preservation of originals/annotations/full migration acknowledgement. Unresolved optional decisions defer the corresponding branch rather than weakening these boundaries.

## Implementation update — 20 October 2026

The subsequent implementation delivers shared source/sentence mapping, session coordination, separate audio position/settings, Kotlin/Swift native TTS, direct media controls, strict on-device dictation and explicit-save editor integration. See [audio feature](../features/audio.md) and [ADR 017](../decisions/017-local-native-audio.md). A09/A13 real-device gates remain open; A14–A16 optional model evaluation has not started. A17–A20 remain deferred. The historical Phase 2.0 validation/source inventory above describes the audit delivery, not the now-expanded implementation diff. No cloud/billing/model/dependency/schema work is included.
