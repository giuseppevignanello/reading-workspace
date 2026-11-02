# 041 — Visible local voice preparation

Date: 2026-11-02

The reader must explain silence while a local reading voice initializes or
synthesizes a segment. Reuse `ListeningState.preparing` for a localized footer
spinner and live status message. Keep playback controls available during waits.

Map the existing native `audioRequest` event to a session/index-scoped Dart
`preparing` event in `DownloadedSpeech`; only native `playing` establishes that
audio has started. Keep native channels and stored data unchanged. This avoids
estimating preparation from timers and supports both initial and later waits.

Widget and transport tests cover readiness, terminal transitions and stale
sessions. Device timing, accessibility announcements and native audio acceptance
remain separate checks. All inference stays local.
