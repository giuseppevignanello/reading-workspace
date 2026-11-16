# 052 — Supertonic numeric speaker references

Date: 2026-11-16. Status: implemented; device memory, audio quality and store
acceptance remain pending.

## Decision

Add the hash-pinned Supertonic 3 int8 archive as one shared, optional local
reading pack for Italian, Spanish, Catalan and English. Expose the original
numeric Supertonic speaker references `sid 0` through `sid 9`; do not assign
editorial or emotional meanings to them. Piper remains available when the pack
is absent or unavailable.

The existing pack installer, temporary WAV pipeline, session tokens, native
media service, source-preserving chunks and local preference metadata are
reused. The synthesizer adds the Supertonic model configuration and forwards
the BCP-47 base language plus style speaker ID. Only one model engine is
loaded at a time; replacement waits for inference cleanup.

The native Android and iOS file-playback gates explicitly accept the
`local-supertonic:` namespace as well as Piper's `local-piper:` namespace.
Without this bridge allowance, every Supertonic session was rejected before
model loading, regardless of language or numeric speaker reference.

Audio configuration is available both from global Settings and from the
reader's settings sheet. The selected language and numeric voice reference are
persisted locally. The reader entry waits for the SpeechPlayer state to mount
before opening its sheet.

## Asset and memory boundary

The catalog pins the official GitHub archive size (128,774,318 bytes) and
SHA-256
`82fa96f91c4ef8abaae3a14a3f4153facf88bed821d1f7331cec2700f432c427`.
Supertonic requires duration predictor, text encoder, vector estimator,
vocoder, JSON/indexer, voice styles and license files. Its expanded allowance
is 256 MiB; the existing Piper allowance remains 64 MiB. The pack is never
included in workspace backups or database records.

Four GB devices are a compatibility target only. Acceptance must measure real
Android/iOS peak RSS, cold/warm preparation, lookahead generation, long
passages, background/lock-screen transitions, thermal behavior and memory
pressure. Until that evidence exists, the app must not promise a specific
latency, real-time factor or universal 4 GB guarantee.

## Limitations and follow-up

The numeric speaker references have no upstream editorial descriptions in the
application. Separate language-specific emotion checkpoints and automatic
style selection remain future work. Source content, annotations, stable UUIDs,
Unicode code-point locators and cloud contracts are unchanged.
