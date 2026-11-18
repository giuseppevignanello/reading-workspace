# Deferred ai

## Translation crash and memory admission — 2026-11-18

Model loading previously violated Bergamot's required batch capacity (256 input
break × default output factor 3 > 256 batch tokens), triggering native process
termination independently of RAM. The corrected compact profile uses a 64-token
break, explicit factor 3, 256 batch tokens and the existing 64 MiB workspace.
Long sentences are wrapped internally; original sentence anchors are retained.

Android now checks available system memory before native work and displays an
Italian/English/Catalan/Spanish error instead of starting when Android reports
low memory or less than max(system low-memory threshold, 384 MiB) available.
Close other apps before retrying. A content-free local pending marker detects
abruptly interrupted native work: the next attempt warns once about possible
memory/engine failure; a further explicit attempt retries. Ordinary errors and
success clear the marker. Originals, notes and completed cache entries remain.

Contracts: additive local marker and Android-only `translation_resources` channel
(`lowMemory` → boolean), no database/API/source-locator changes or inference
transport. Models stay the released int8 base-memory packs; no larger pack or
cloud fallback is used. For English–Italian the current catalog has no released
tiny alternative. Memory admission is a heuristic, not a peak-memory guarantee;
iOS lacks this admission check. Device logs and physical 4 GB acceptance remain
necessary. See [decision 056](../decisions/056-translation-native-batch-safety.md)
for native evidence, preservation, validation and limitations.

## Local translation — 2026-11-16

Reader translation now uses released Mozilla Marian/Bergamot `base-memory`
models on complete sentences for English, Italian, Catalan and Spanish. Tap the
translation icon to choose languages and explicitly authorize missing model
downloads. Progress and failures appear below the reader toolbar; reading starts
as soon as a sentence is ready. The original/translation switch stays visible.
Notes and highlights on translations reference original sentence ranges, using
Unicode code-point locators and original quotations. Word-level alignment is
not provided. Results persist locally and installed models need no network.

The model is selected for a 4 GB memory target; quality and peak memory on real
Android/iOS devices are still unverified. The native runtime requires Android
API 28+. See [decision 054](../decisions/054-local-sentence-translation.md) for
model contracts, licenses, tests and limitations.

The native shortlist configuration now uses Marian's default integrity check,
and reuses its idle service while releasing model weights between sentences.
Settings remains the rightmost reader header action even while selecting text.
Native crash-log acceptance still requires a connected affected device.

## Local neural reading — 2026-11-02

The mobile app now supports explicit installation of compact Piper reading voices
for Italian, Spanish, Catalan and English. Synthesis stays entirely on device.
Only the user-requested download of a public voice pack contacts GitHub; no
document/note/audio inference transport, account, billing or telemetry is added.
See [audio behavior, contracts, validation and limits](audio.md) and
[decision 039](../decisions/039-downloadable-local-reading-voices.md). General AI
generation, cloud inference and synchronization remain deferred. Historical
"no AI" wording below refers to the earlier release and cloud feature boundary.

This standalone mobile release has no cloud account, billing, AI or synchronization flow. Historical local snapshot and UUID/version formats are preserved for recovery and future explicit API integration. Nothing is uploaded; original files and annotations remain on device. See [current standalone behavior and validation](../standalone.md). Future integration must be separately implemented, preserve all local content and enable sync only after full acknowledgement.
