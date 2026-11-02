# Deferred ai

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
