# 029 — Local guided reading with transient sentence/line focus

Date: 2026-10-28

## Decision

Add `guided` as a fourth local `reader_mode`, independent of scrolling, page turning and one-word speed reading. Persist `reader_guided_unit` (`sentences` by default, or `lines`) and `reader_guided_wpm` (default 300, bounded 100–1000) separately from the one-word speed setting. Invalid metadata defaults/clamps; no schema migration, outbox operation or API change is required.

`GuidedReader` displays the full current extracted passage with the existing selectable annotation renderer. It loads and segments only the current passage. Sentence units reuse the conservative, bounded `speechChunks` splitter without invoking speech. Line units come from `TextPainter` at the actual available text width, font, direction and accessibility scale, excluding the annotation gutter. Layout changes remap the approximate display fraction and pause playback. Passage changes continue playback, skipping blank passages.

`ReaderAnnotations.focusRange` is a transient UTF-16 display range, painted blue (light `#B3E5FC`, dark `#075985`) with contrasting text. Focus takes visual precedence over saved yellow highlights/search within that range; moving the focus reveals the original yellow mark. It never creates or updates a stored highlight or annotation locator. Source offsets still go through `ReaderText.selection` into unchanged Unicode code-point locators.

A cancellable one-shot timer uses the segment's whitespace-delimited word count and requested words/minute, with a 200 ms minimum interval. Playback always opens paused, stops at the final unit, and pauses on lifecycle changes, user scrolling/selection, jumps, notes, settings/export, listening and mode changes. Manual previous/next works while paused. The reading viewport immediately follows each active range. Existing passage/fraction checkpoints retain progress; no separate synchronized progress writes are introduced. Starting guided playback closes local speech playback, and starting listening pauses guided playback.

## Consequences

This is an extracted-text presentation mode, not original PDF geometry, narration or an AI service. Each passage is shown in context; media and original PDF previews remain accessible in scrolling/page mode. Original text/bytes/hashes, stable IDs/UUIDs, notes/highlights, recovery data, synchronization and cloud entitlement gates remain unchanged. No cross-project import or network transport is added.

Sentence boundaries are heuristic (abbreviations/decimals and bounded long chunks follow the existing speech splitter). Languages without whitespace do not have accurate word-rate estimates. Very short segments use the minimum interval. Reflow after a font/width change and transfer among modes are approximate. Very long single passages still require measuring/selecting that passage; the whole document is never laid out by this mode. A sentence taller than the viewport starts at its beginning; manual scrolling pauses the guide. Native timing, accessibility, comfort and platform acceptance require real-device checks.

## Validation

Unit/widget regressions cover sentence/source Unicode mapping, wrapped line widths, blank lines, independent blue/yellow colors in both themes, word-count timing, blank-section transitions, completion/backward stepping, background pause, distant-position follow, layout remeasurement, persisted options/checkpoints and retained source/note data with no backend requests. See the feature document for execution results.
