# Mobile validation

## Android browser sharing — 2026-11-02

From `mobile/`:

```sh
javac -d /tmp/reading-share-tests android/app/src/main/java/com/readingworkspace/mobile/ShareLinkText.java android/share-tests/ShareLinkTextTest.java
java -cp /tmp/reading-share-tests ShareLinkTextTest
flutter test --no-pub test/workspace_flow_test.dart test/device_preferences_test.dart test/capture_flow_test.dart
flutter analyze --no-pub
flutter build apk --debug --no-pub
```

Java regressions passed for CharSequence/caption/query preservation, link
candidate fallback, local attachments, malformed links and credentials.
All 24 targeted Flutter tests passed: cold/warm share-to-reader delivery,
unsupported cold/warm payload messages surviving local resume, durable queue
acknowledgement/reopen, duplicate reuse and annotation/organization preservation,
interrupted extraction recovery and zero backend calls. Analysis and
`git diff --check` passed, and the Android debug APK compiled. The build retains
the existing workmanager Kotlin plugin future-compatibility warning.

There was no connected phone/emulator. Java tests cover text selection;
Flutter tests simulate plugin delivery. They do not establish Chrome's actual
intent fields, native ClipData handling at runtime, OS cold/warm delivery,
release signing or installation over the user's current app. No iOS acceptance
is claimed. See [capture](features/capture.md#android-browser-share-reception--2026-11-02)
and [decision 041](decisions/041-android-browser-share-links.md).

## Dictation startup readiness — 2026-11-02

All 48 focused tests passed:

```sh
flutter test --no-pub test/local_speech_test.dart test/voice_note_flow_test.dart test/local_speech_integration_test.dart
flutter analyze --no-pub
```

Analysis reported no issues. Readiness regressions simulate delayed and
before-reply callbacks, stale/duplicate callbacks, a missing-ready timeout and
complete opening phrases through partial/final recognition. Existing tests check
permission/background cancellation, source/UUID preservation, review/acceptance,
failed-save retry and forbidden backend transport. These are Flutter/native
transport doubles, not actual microphone/OEM acceptance. See
[audio](features/audio.md#dictation-startup-readiness--2026-11-02).

Android `./gradlew :app:assembleDebug --offline` also passed, including Kotlin
compilation (42 seconds). Existing Gradle/Kotlin deprecation warnings remain.
`git diff --check` passed. No device installation or audible phone test was
performed; no iOS native code changed or iOS acceptance is claimed.

## PDF speech formatting — 2026-11-02

All 55 tests passed in the focused set:

```sh
flutter test --no-pub test/local_speech_test.dart test/local_speech_integration_test.dart test/reader_whitespace_test.dart test/downloaded_speech_test.dart
```

Coverage includes LF/CRLF/CR/Unicode line wraps, printed/PDFium division markers,
paragraph boundaries, emoji and original code-point quotation mapping after
margin filtering. Reader tests check literal visual text versus PDF-only speech
reflow in scrolling and page mode, retaining TXT/EPUB/MOBI behavior. Existing
integration checks cover backend rejection, unchanged content, separate local
positions, source-hash validation and native/downloaded speech session behavior.
Flutter analysis and `git diff --check` passed after the final lint correction.
No user-provided PDF, actual audible phone playback, column/table reconstruction
or signed native acceptance was verified. See [audio](features/audio.md#pdf-speech-line-reflow--2026-11-02).

## Downloaded local voices — 2026-11-02

Verification for [decision 039](decisions/039-downloadable-local-reading-voices.md):
the complete Flutter suite passed 290 tests with the optional real-asset checks
enabled. Additional final focused tests cover the small-screen manager and
explicit install action, approved HTTPS redirects and truncated/oversized
responses. The final focused set contains 22 tests across `downloaded_speech`,
`voice_pack_store`, `voice_download` and `voice_pack_manager`.

```sh
flutter test test/voice_pack_store_test.dart test/downloaded_speech_test.dart test/voice_download_test.dart test/voice_pack_manager_test.dart
flutter test test/voice_pack_assets_test.dart --dart-define=VOICE_PACK_EVAL_DIR=/path/to/already-downloaded-archives
dart run tool/voice_benchmark.dart /path/to/already-extracted-packs
```

The four real upstream archives were checked against catalog SHA-256 digests,
installed, reopened and removed using the actual installer. The benchmark tool
generated nonempty local WAVs for Italian, Spanish, Catalan and English through
the same two-thread inference worker, with `sherpa_onnx` and its native packages
pinned to 1.13.8. macOS smoke measurements were around 0.19–0.27 real-time factor
for the fixed sample passages; this is not a controlled comparison or a phone
benchmark. There is no network access in those tests/tools; assets were fetched
separately into temporary storage outside the repository.

Android debug APK compilation and Swift syntax parsing succeeded. The APK has
no bundled ONNX weights; it includes four license/notice text assets. Its new
sherpa C/C++ shared libraries have ELF load-segment alignment of at least 16 KiB;
that inspection is not full store/device compatibility acceptance. The local
machine has Command Line Tools, not a configured full Xcode, so iOS compilation,
signing and real iPhone operation remain unverified.

Before accepting the 4 GB-device requirement, measure cold/warm time to audible
speech, peak whole-process RSS, RTF at 1x/2x, sentence gaps, a 30-minute thermal
and battery run, screen lock/background/headset/focus/seek behavior, explicit
download cancellation and storage pressure. Repeat in airplane mode and inspect
network-enabled egress separately. No text, note, audio or restored-session
metadata may leave during synthesis. A generation already in FFI drains before
cleanup. Verify source/annotation/UUID/position preservation after install/remove
and workspace changes. Public distribution also requires the licensing/source
arrangement described in decision 039; debug compilation does not establish it.

From this project's root: `flutter pub get`, `flutter analyze`, `flutter test`. Verification on 2026-10-23: analyzer clean, 178 tests passed. Tests and portable-note fixtures are inside this repository; no shared parent or cloud checkout is needed. Real SQLite tests prove old active sessions cannot enable transport and existing notes/snapshots/originals survive. Reader, annotation, export, capture, audio bridge and widget regressions remain covered. Native Android/iOS builds, actual voices/dictation, share extension provisioning and OS egress/storage acceptance remain separate device checks.

Verification on 2026-10-30 for sources without files: all 240 mobile tests passed and Flutter analysis reported no issues. New real SQLite/widget coverage verifies bibliographic sources, manual page references, mixed-source documents, UUID-preserving backup restore, original/history preservation after deletion, input/version/migration guards, zero backend/source transport, Italian source creation, Home/Documents navigation before the first note, attachment retry without duplication, unsaved edit protection and narrow layouts with 1.6× text and keyboard insets. No signed Android/iOS device acceptance is implied. See [external sources](features/external-sources.md).

Verification on 2026-10-30 for direct dictated notes in external notebooks: all **242 mobile tests passed**, including the 12 focused audio/external-source tests; Flutter analysis reported no issues. Added coverage checks immediate capture with the global language, editable review, literal punctuation/Unicode, external bibliography and stable source/note identity without fake locators, capture/review discard and failed-save retry without duplicate notes. Backend transport is forbidden by the test client. Speech events are simulated; real-device microphone permissions, recognition, accessibility and Android/iOS acceptance remain unverified.

## Inline hyperlinks, artwork and article headers — 2026-10-30

The complete mobile suite passed 248 tests after this update. The final six-test inline-link/artwork suite was rerun after strengthening full-backup restoration and corrupt-image rejection checks; it passed. Flutter analysis reported no issues, and `git diff --check` passed.

New coverage verifies Unicode code-point anchor bounds through normalized HTML, repeated labels and page fragments; legacy labels and unsafe schemes; selectable linked text composed with highlights and explicit external URL opening; metadata-only article artwork and deduplicated header biography/subtitle; declared EPUB 2/3 covers outside the spine with source transport forbidden; manual cover persistence, original bytes, stable UUIDs, notes, recovery snapshots, full backup/restore, retry override and invalid/oversized image rejection. Existing scrolling/page-reader media tests now verify inline links and image-only media sheets.

A temporary test parsed the downloaded HTML of the supplied Tascabile article and recovered 41 passages, including biography/subtitle, plus its featured image URL. Downloaded HTML and the temporary probe are excluded from the repository. This does not establish phone image download, browser handoff, native file-picker/share behavior, signing or Android/iOS acceptance; these remain device checks. No cloud tests or cloud behavior changes are claimed by this mobile update.

## Local MOBI/EPUB — 2026-10-30

`ebook_import_test.dart` adds eight tests covering legacy MOBI header/record bounds, UTF-8 across records, Windows-1252, PalmDOC literal/space/back-reference decoding, trailing data, unsupported DRM/KF8/HUFF variants, Unicode link ranges and local SQLite import/retry/annotation/original ZIP export for both EPUB and MOBI. Source and backend HTTP clients throw on use. Failed MOBI retries retain originals, stable UUIDs, notes and highlights. `reader_whitespace_test.dart` now also exercises MOBI in scrolling and page-turning readers.

Verification: the complete mobile suite passed 256 tests before the final two MOBI reader cases were added; the final targeted ebook/whitespace suites passed all 19 tests, including those cases and the additional failed-retry highlight assertion. Final `flutter analyze --no-pub` reported no issues; `git diff --check` passed. These automated fixture checks do not establish Android/iOS native picker, release signing or device acceptance. No cloud/web behavior changed or was newly validated. See [capture](features/capture.md#local-ebook-formats--2026-10-30) for limits.

## Home refresh — 2026-11-02

`test/workspace_home_test.dart` checks the recent writing-document section, source references in note previews (live and retained titles), local creation ordering, three-item section limits, exact-record callbacks and unchanged source records. It also exercises four-language note fallbacks and both themes at 360px/1.6× text scale. `test/workspace_flow_test.dart` covers the SQLite navigation/capture/session flows and forbidden backend transport. Native-device UI/accessibility acceptance remains outstanding.

Verification: all 14 Home/workspace-flow tests passed with `flutter test --no-pub test/workspace_home_test.dart test/workspace_flow_test.dart`; `flutter analyze` reported no issues and `git diff --check` passed.

## Keyboard-aware writing — 2026-11-02

`flutter analyze --no-pub` reported no issues and the complete `flutter test --no-pub` suite passed all 259 tests. `git diff --check` passed. Reader drawer regressions now simulate a 320-pixel keyboard on a 390×844 viewport in light/dark and page/scroll modes: the editor and Save remain above the keyboard, controller/selection/body survive resizing, notebook previews return on dismissal, and saving preserves references without transport. Writing-document regressions verify available writing height with an attached note, retained unsaved prose, the counted attachment sheet, source-reference navigation and shared-edit refresh. Existing preservation, local authorization/blocked transport, formatting, dictation, deletion, export and backup suites passed. Native keyboard/IME animations, accessibility and Android/iOS device acceptance remain unverified.

## Export format selector — 2026-11-02

`test/document_export_dialog_test.dart` reproduces the former horizontal overflow and verifies the dialog, open format menu, selected DOC label and cancellation in all four supported languages at 320px and 1.0×/1.6× text. All eight widget cases pass. Export rendering and save-adapter regressions are checked separately; widget tests do not establish native Android/iOS UI or destination acceptance.

Verification: `flutter analyze --no-pub` reported no issues; `flutter test --no-pub test/document_export_dialog_test.dart test/document_export_test.dart test/save_document_export_test.dart` passed all 23 tests; `git diff --check` passed.

## Android export verification — 2026-11-02

From `mobile/`, run the isolated provider-stream regression without Android services:

```sh
javac -d /tmp/reading-export-tests android/app/src/main/java/com/readingworkspace/mobile/ExportContent.java android/export-tests/ExportContentTest.java
java -cp /tmp/reading-export-tests ExportContentTest
flutter test test/save_document_export_test.dart test/document_export_test.dart test/document_export_dialog_test.dart
```

This covers complete bytes, close-before-read, one retry for silent empty writes, persistent mismatches and I/O errors, plus suggested filenames and existing renderer/dialog regressions. All 24 targeted Flutter tests and the Java regression passed, analysis reported no issues, and the debug Android APK compiled. Real document providers, process death and iOS destination persistence require device checks. No backend transport or source mutation is involved.

## Shared workspace presentation — 2026-11-02

Run `flutter analyze --no-pub` and `flutter test --no-pub test/workspace_home_test.dart test/workspace_flow_test.dart test/external_source_test.dart test/note_editor_test.dart`. These cover Home in both themes at narrow width/large text, local navigation, collection creation/visibility after scrolling, notebook actions, note editing, retained local data and zero backend calls. The new destination headers and panels reuse Home's theme colors. Native visual/accessibility acceptance remains pending device checks.

Verification: the four targeted suites passed all 37 tests; both additional destination-layout regressions passed at 360×800 logical pixels with 1.6× text scaling (light and dark). Those regressions navigate and scroll all four non-Home destinations, verify saved SQLite records and assert zero backend calls. `flutter analyze --no-pub` and `git diff --check` passed.
