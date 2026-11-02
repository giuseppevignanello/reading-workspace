# 041 — Dictation readiness follows microphone startup

Date: 2026-11-02

The reported missing opening words exposed an Android timing defect:
`SpeechRecognizer.startListening` returns before `onReadyForSpeech`, but Flutter
already advertised Listening. Request acknowledgement and capture readiness must
be separate in the local channel contract.

Android advertises `awaitsReady: true` on the method result and emits a
session-tagged `dictationReady` only from its active recognizer callback. Flutter
shows preparation instructions until that event, accepts either callback/reply
ordering, ignores stale/duplicate readiness and bounds the post-reply readiness
wait to 45 seconds. The existing two-minute recording bound starts at readiness.
An absent flag preserves iOS/legacy synchronous acknowledgement semantics; iOS
already replies after its audio engine starts.

This uses native readiness rather than a guessed startup delay. No PCM prebuffer,
audio persistence, remote recognizer or new model is introduced. Notes, originals,
UUIDs, code-point source references and review/acceptance remain unchanged.

Injected Flutter regressions validate state ordering, timeout cancellation and
whole opening phrases in partial/final events. They cannot measure real device
recognition or prove this is the sole cause of lost words. Device testing must
start speaking at Listening and verify the first phrase survives repeatedly.
