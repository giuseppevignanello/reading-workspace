# Deferred offline sync

This standalone mobile release has no cloud account, billing, AI or synchronization flow. Historical local snapshot and UUID/version formats are preserved for recovery and future explicit API integration. Nothing is uploaded; original files and annotations remain on device. See [current standalone behavior and validation](../standalone.md). Future integration must be separately implemented, preserve all local content and enable sync only after full acknowledgement.

## iOS Workmanager compile compatibility — 2026-11-13

The retained native Workmanager registration passes its 900-second interval as
`NSNumber(value: 15 * 60)`, matching the plugin's `NSNumber?` parameter. Passing
the arithmetic expression directly produces an `Int` and fails Swift compilation.
Startup still cancels retained tasks and the Dart background callback remains a
no-op. No sync, network behavior, API/data contract, identifier or stored content
changes. Validation and signed-build limitations are recorded in
[testing](../testing.md#ios-workmanager-compile-compatibility--2026-11-13).
