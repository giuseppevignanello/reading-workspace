# 039 — Downloadable local reading voices

Date: 2026-11-02. Status: implemented; real-phone performance and native iOS acceptance pending.

## Decision

Add optional, app-managed Piper/VITS int8 voices for Italian (Paola), Spanish
(Dave), Catalan (Ona) and English US (LJ). The founder explicitly authorized
downloading language assets while keeping inference and all document/note text
local. This supersedes decision 017's no-model-download restriction for reading
voices only. There is no cloud inference, account, entitlement, telemetry,
background updater or fallback to a remote voice. Dictation remains the existing
dedicated OS on-device adapter and needs its own installed assets.

Start with one medium-quality voice per language rather than loading Kokoro and
Piper together. Each selected pack downloads about 21 MB and expands to about
36.6 MB. Models are not included in the APK/IPA; the pinned native runtime is a
one-time application dependency. Naturalness compared with a particular system
voice is an acceptance question, not an established result.

Use exactly `sherpa_onnx: 1.13.8` with matching locked platform packages. The 2.0.1
experiment failed real Piper synthesis because that version removes the bundled
eSpeak frontend; do not upgrade across that boundary without supplying and
testing a replacement phonemizer. Version 1.13.8 can generate all four selected
voices using their existing tokens and eSpeak data.

## Asset boundary

Bundle a static, curated catalog with opaque versioned voice IDs, HTTPS GitHub
release URLs, exact compressed byte counts, SHA-256 digests, model filenames and
attributions. There is no remotely fetched catalog or startup network probe.
Only the foreground **Download voice** action constructs the download client.
HTTPS redirects are restricted to GitHub and its known release-asset hosts;
requests contain public asset URLs and standard transport metadata, never
document text, source/workspace UUIDs, note content or app credentials. GitHub
necessarily sees normal download connection metadata, including IP address.

Stream to private staging storage, verify size and SHA-256, decompress to a
bounded temporary tar on a worker, then stream individual entries to disk.
Reject traversal, links, duplicate file names, foreign archive roots, more than
600 entries, expansion above 64 MiB and missing model/token/phoneme/model-card
files. Publish a complete directory with an atomic rename. Cancel, route close,
app backgrounding,
network failures and integrity failures never publish partial voices; retry
starts from the beginning. A crash's pending stage is removed on next inventory
load. Peak installation disk use is roughly 100 MB for one pack, including
download, intermediate tar and expanded files.

Installation-wide assets live in application support `voice-packs/v1/<pack-id>`;
they are not database records or custom workspace ZIP backup contents. An
`installed.json` marker records version, pinned hash, sizes and relative file
inventory. Restart checks file existence/length before exposing a voice.
Removal drains local audio/inference first and deletes only the chosen pack.
Source files, annotations, old workspaces, tombstones and recovery data remain
untouched. Pack IDs use a separate `local-piper:` namespace from OS engine IDs.

## Playback and bounded work

Preserve the existing reader, code-point projection, session tokens, saved audio
position, speed, sleep timer, follow mode and native lock-screen/media controls.
Use source-preserving segments with a 400 UTF-16-unit hard target (a surrogate
pair can extend the bound by one). Do not rewrite source text, use an LLM,
invent timestamps or promise word-level highlighting. Existing audio-position
metadata can resolve to a smaller segment containing its old source start.

One inference isolate loads one model with two CPU threads. Preparing and
generating audio happen away from the Flutter UI. The native media session starts
from the explicit user action before model loading. Keep current audio plus at
most two following segments, with at most one extra in-flight output during a
seek. Native playback accepts only bounded WAVs under our private temporary
`reading-voice-*` directories. Speech text never needs to enter the generated
audio platform messages. A missing segment requests generation and has a
30-second native timeout; initial reader preparation retains its existing
15-second timeout. Pause restarts the current segment on resume.

Stop/replace/completion/removal wait for in-flight native inference to finish
before freeing its model and deleting its temporary directory. No isolate is
forcibly killed inside FFI. A generation already running cannot be interrupted
mid-call, but cancelled results cannot start playback. Session/generation checks
isolate stale callbacks. Do not load a replacement model until the old one has
finished freeing. Old temporary audio after process death is removed on the next
local synthesis start.

Android reuses the existing private foreground service, MediaSession, focus,
sleep timer and bounded wake lock. Activity/engine detachment stops generated
playback because its inference worker belongs to Flutter; installed OS TTS keeps
its independent native-service behavior. iOS uses AVAudioPlayer, the existing
audio session/remote commands and bounded background preparation tasks. Actual
screen-off continuity and OS scheduling require device acceptance.

## Licensing and release constraints

Keep upstream MODEL_CARD files and visible per-voice provenance. Bundle
sherpa-onnx Apache-2.0, ONNX Runtime MIT and eSpeak NG GPLv3 notices and license
texts; expose them through **Open-source licenses**. Dataset attributions are
CC0 for Paola/Dave, CC BY-SA 3.0 ES for UPC Ona, and public domain for LJ Speech.
These descriptions do not relicense weights or remove component obligations.
The eSpeak-linked runtime carries GPL obligations: public binary distribution
requires a compatible licensing/corresponding-source arrangement. The license
screen is not that arrangement and this change does not certify store readiness.

## Validation and follow-up

Test explicit download authorization, host/size/hash checks, safe extraction,
atomic installation, cancellation/retry, inventory recovery, bounded lookahead,
seeking, stale events, cancellation during generation, serialized model lifetimes,
Unicode projection and the small-screen manager. Existing standalone tests must
continue to reject backend transport and retain original content/UUID contracts.

Test the four real hash-pinned archives without network and generate real WAVs
through the same worker on the host. The host benchmark is not a 4 GB phone
benchmark. Validate Android/iOS release builds, 30-minute 4 GB-device playback at
1x/2x, cold/warm latency, peak process RSS, thermal/battery behavior, storage
pressure, airplane mode and network-enabled egress before claiming performance.
Multiple voices per language, Kokoro, distillation, word alignment and persistent
chapter pre-generation remain follow-up work, not exposed capabilities.
