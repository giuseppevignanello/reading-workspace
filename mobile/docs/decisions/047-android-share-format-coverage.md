# 047 — Cover Android browser share formats with native regressions

Date: 2026-11-14

## Context

The user still reports the app opening without saving an article, including
returning to the document already being read. Decision 041 normalized only
`ACTION_SEND`, registered only `text/plain`, and did not recover HTML anchor
destinations or intent data. Mocked Dart streams cannot validate Android share
resolution or the actual plugin delivery. The exact failing phone payload remains
unknown. On a local Android emulator, three new framework tests reproduced
missing HTML resolution, lost `EXTRA_HTML_TEXT` anchors and lost ClipData HTML
anchors before this change. A Dart regression reproduced an invalid first URL
masking a later valid article link.

## Decision

Retain the existing sharing plugin and local durable inbox. Register textual
single/multiple shares and XHTML. Normalize recognized text-based multiple shares
to the single-link plugin contract. Inspect formatted text, parsed HTML URL spans,
ClipData text/URI/HTML and intent data. Use the Android HTML parser with no image
getter; never coerce ClipData through a content provider. Preserve explicit plain
text priority and remove a preview stream only after a web link is recognized.
Scan successive Dart URL candidates instead of stopping at the first invalid URL.

Add Android instrumentation tests for framework resolution/normalization and
real MainActivity cold/warm delivery through the unmocked plugin, Dart inbox and
SQLite. Test dependencies apply only to the instrumentation APK. Keep Flutter
reader/share, deduplication, preservation and blocked-backend tests.

## Contracts and limits

No installed identity, database path/schema, pending-share serialization, UUID,
annotation, source-original, code-point locator, HTTP API or subscription change.
Source URL safety and extraction limits still apply; receiver recognition does
not authorize an unsafe download. Multiple article/file batch import is not added.
No backend, telemetry, billing, inference or background transport is introduced.
Emulator tests do not establish the user's phone/browser payload, signed release
acceptance, website extraction success or iOS share-sheet acceptance.
