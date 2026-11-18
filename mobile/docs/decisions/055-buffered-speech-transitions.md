# 055 — Buffered speech transitions

Keep the bounded per-segment WAV pipeline and prepare one upcoming native player
while the current player runs. Promote only a ready player for the current index;
clear speculative state on pause, stop and seek. Keep the existing fallback when
the next file is unavailable. Limit only near-silent edge padding to 40 ms per
edge on the synthesis worker, preserving internal pauses and source locators.

This avoids rebuilding the audio architecture and bounds additional player
resources. It reduces boundary latency but is not a sample-accurate gapless
queue. Synthetic trimming and session tests plus native compilation/parsing are
the automated checks; audible Android/iOS acceptance remains necessary.
