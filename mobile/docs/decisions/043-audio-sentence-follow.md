# 043 — Follow local narration at sentence positions

Date: 2026-11-03. Status: accepted.

## Context

Follow was disabled by default and forwarded only passage IDs. Enabling it could
navigate to a new passage but could not reveal later sentences in long passages
or select a later reader page within that same passage.

## Decision

Enable follow for each new player. Send the existing `SpeechChunk` through the
internal follow callback while actually playing, and immediately when follow is
re-enabled during playback. Map the chunk's original Unicode code-point bounds
through the visual `ReaderText`; never reuse speech UTF-16 bounds directly for
PDF visual text. Scrolling materializes distant items and shares search's text
measurement, moving the first spoken line into the upper quarter only when it
leaves the reading band. Page/guided/speed readers use existing display-fraction
navigation. Superseded asynchronous scroll requests are discarded after layout.

## Consequences and validation

No native event/API, database, identity, original or annotation migration. Audio
resume remains separate from visual checkpoints and synchronized progress.
Follow is optional in Audio settings. Existing events identify sentences/bounded
segments, not timed words; a very large segment may span more than one viewport.
The original PDF viewer is outside extracted-text follow.

Reader geometry regressions check forward/backward seeks within a long paragraph,
emoji offsets, distant passages and page mode. Native-event integration checks
default follow, source-range forwarding, toggle/re-enable and state/stale-event
gating. The 52 focused tests and Flutter analysis passed. Phone rendering and
audible synchronization remain unverified by these automated checks.
