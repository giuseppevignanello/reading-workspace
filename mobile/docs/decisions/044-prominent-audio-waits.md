# 044 — Prominent audio waits without a reading overlay

Date: 2026-11-10

The previous small, minimally separated footer made voice inventory checks and
playback preparation easy to miss. Share a bordered tonal panel with a spinner,
wrapping localized message and live-region semantics above the player controls.
Give the footer a distinct themed surface and top border. Use existing loading
and preparation states; inventory checking takes precedence if both are present.

Keep the panel in the footer layout so the text viewport shrinks instead of being
covered. Avoid dialogs, focus changes, auto-dismiss timers and invented progress
percentages. Remove the panel when the underlying wait ends. Preserve cancellation
controls and all playback, native channel, local-only, data and locator contracts.

Test delayed discovery and Play/Pause at narrow width with large text in all
supported languages and both themes; retain state-transition/local-only tests.
Native visual and accessibility acceptance remains a separate device check.
