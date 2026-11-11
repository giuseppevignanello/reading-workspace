# 045 — Reference-only notes and actual dictation capture readiness

Date: 2026-11-10

The user requests note references without automatic highlighting and preservation
of opening dictated words. Supersede ADR 043's yellow-note rule: retain the same
annotation/provenance model but paint only explicit highlights (plus transient
search/reading focus). Never migrate notes or delete independent highlights.

Extend ADR 041's readiness contract to iOS: engine startup is request acknowledgement;
the first appended input buffer signals `dictationReady`. Keep Android's native
`onReadyForSpeech` boundary and remove its per-capture inventory probe, which adds
up to 1.5 seconds without recording. Cached inventory is optional; dedicated local
recognizer errors and same-language fallback remain authoritative. Request a light
haptic cue only once when Flutter transitions to ready; unsupported feedback is
nonfatal. No sound cue, guessed warmup delay, PCM storage or network fallback.

Presentation-only plural terminology becomes Testi/Texts/Textos/Textos, retaining
lookup keys, data field names and authored content. No cross-project dependency,
UUID/Unicode locator, SQLite, subscription or remote API change is required.

Automated fixtures verify rendering, preservation, readiness/cancellation ordering,
complete transcript forwarding and haptic failure. Android compilation and Swift
syntax checks do not establish device recognition accuracy. The user's actual
missing-word report still needs repeated cold/warm phone acceptance after update.
