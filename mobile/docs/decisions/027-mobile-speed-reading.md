# 027 — Local speed-reading mode

Date: 2026-10-28

## Decision

Add `speed` alongside the existing `scroll` and `pages` values of local SQLite metadata `reader_mode`. Reader settings present three mutually exclusive choices; switching off page/speed mode returns to scrolling. A separate `reader_speed_wpm` stores an installation-local integer (default 300, range 100–1000). Invalid modes fall back to scrolling; invalid rates default or clamp to that range. Neither preference produces an outbox operation or needs a database migration.

`SpeedReader` presents one whitespace-delimited display token at a time, tokenizing only the current passage. Tokens retain their UTF-16 display boundaries and use the same passage/fraction device checkpoint contract as scrolling and pagination. This fraction is presentation metadata, never an annotation code-point locator. Existing `ReaderText` handles optional margin omission; underlying source strings, IDs, hashes, UUIDs, originals and annotation offsets are untouched. Blank passages are skipped. Sentence-ending punctuation receives 1.6 times the ordinary word interval.

Playback always opens paused. A cancellable one-shot timer advances across passages; the final token pauses playback. Manual previous/next and position/search/note jumps pause. App lifecycle changes, reader overlays/settings, mode changes and disposal stop visual playback. Entering speed mode closes local speech playback; opening listening pauses visual playback. Reopening/resuming the app never starts the timer automatically.

## Consequences

No backend, AI, telemetry, subscription or cloud transport is added. Web and cloud authorization are unaffected; this implements the existing mobile mode selector only. No cross-project imports are introduced. Mode changes retain approximate passage/fraction positions. Speed reading uses extracted text, not PDF page geometry or saved images. Text selections and range editing remain in scrolling/page modes; contextual notes in speed mode use the current passage. This is whitespace tokenization, not language-specific segmentation or a promise of improved comprehension. Native accessibility, visual comfort and actual timer cadence require device acceptance.

## Validation

Automated tests cover Unicode token offsets, whitespace, explicit playback, punctuation delay, passage transitions, completion, backward stepping, lifecycle pause, local preferences/checkpoints, switching modes and reopening with no backend requests. Run the mobile suite and analyzer; see the dated feature entry for execution results.
