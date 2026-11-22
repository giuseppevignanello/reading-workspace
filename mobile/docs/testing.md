# Mobile validation

## Outgoing document download/share — 2026-11-19

```sh
flutter test test/document_export_test.dart test/save_document_export_test.dart test/share_document_export_test.dart test/document_export_dialog_test.dart test/reader_controls_test.dart test/selection_header_actions_test.dart test/local_first_test.dart test/external_source_test.dart
flutter analyze
flutter build apk --debug
```

The targeted Flutter run passed all 58 tests; analysis reported no issues.
The debug Android APK compiled successfully; `git diff --check` passed.
Adapter tests compare the exact attachment bytes, name and MIME for PDF, DOC,
TXT and Markdown, propagate platform errors, and accept native dismissal.
Widget coverage opens both destination choices in four languages at narrow
width/large text, then selects formats and cancels. Domain tests preserve local
notes, originals and source provenance with backend transport rejected.

Physical-device checks remain: from a source and a writing document, choose
Download, rename/save/reopen; choose Share, select PDF/DOC/TXT/MD, then receive
and open the attachment in email, WhatsApp and Drive where installed/compatible.
Check notes-only/references options, cancel at both dialogs and native sheet,
return to the app, compare saved source/notes, and test an iPad popover. Repeat
a share with the same filename to ensure an earlier receiver’s attachment is
not overwritten. Native destination availability/delivery and iOS build/store
acceptance are not established by the automated tests.

## Durable Android share receipt — 2026-11-14

The new `android_share_receiver_test.dart` exercises receipts delivered before
subscription, resume without a notification, failed durable writes, failed native
acknowledgement with deduplication, a second arrival during draining and rejected
receipt retention. The domain/inbox/preservation suites remain applicable:

```sh
flutter test --no-pub test/android_share_receiver_test.dart test/device_preferences_test.dart test/capture_flow_test.dart test/local_first_test.dart
flutter test --no-pub test/workspace_flow_test.dart --name 'share|shared|incoming cold|pasted URL'
flutter analyze --no-pub
cd android
./gradlew :app:assembleDebug :app:assembleDebugAndroidTest --offline
adb install -r ../build/app/outputs/apk/debug/app-debug.apk
adb install -r ../build/app/outputs/apk/androidTest/debug/app-debug-androidTest.apk
adb shell am instrument -w -r -e package com.quolivra.app com.quolivra.app.test/androidx.test.runner.AndroidJUnitRunner
```

Use a disposable emulator. Activity tests add `example.com` source records and
may attempt source extraction; they do not erase existing workspaces or establish
website readability. Native queue unit cases use separate test preferences under
the target UID, not the production receipt store. The real receiver tests now
target ShareActivity, exercise cold/warm delivery and two rapid NEW_TASK shares,
and invoke the Android system chooser with a package-scoped target. The chooser
test accepts selection through accessibility or Android's automatic dispatch to
its only candidate; this is not a test of Chrome's menu or a phone's OEM chooser.

The rapid-share regression initially lost the second delivery with the receiver's
standard launch mode, and still failed with only a new-intent callback/resume
handoff. It passed after configuring singleTask. The existing plugin's transient
listener gap is documented from installed native source, not a captured user
intent. Test output must end in `OK`; adb exit status alone is insufficient.

Final verification: all 13 native instrumentation cases passed on the Android
37.2 ARM64 emulator, including the package-scoped system chooser, cold/warm
ShareActivity-to-SQLite delivery and both rapid shares. All 32 receiver/domain
tests and 6 workspace/share tests passed (38 Flutter tests total). Flutter
analysis reported no issues, both debug APKs compiled, and `git diff --check`
passed. These are targeted results, not a claim that the entire app suite passed.
The debug application APK was copied to
`build/app/outputs/flutter-apk/reading-workspace-share-inbox-2026-11-14-debug.apk`.
It is a development artifact; updating an existing installation still requires
its matching signing identity. Concurrent reader-selection edits were retained.

Earlier format-only verification below applies to its dated implementation.
The prior broader-suite teardown failures are recorded there and are not claimed
fixed by this change. Native signed-device/iOS acceptance, the user's browser
payload and actual article extraction remain separate checks.

## Android share format coverage — 2026-11-14

Use a disposable Android emulator: the real Activity test adds distinct
`example.com` article records to its local workspace and may attempt extraction
from that source. It does not erase the workspace or assert website readability.
From the mobile project:

```sh
flutter test --no-pub test/device_preferences_test.dart test/capture_flow_test.dart test/local_first_test.dart
flutter test --no-pub test/workspace_flow_test.dart --name 'share|shared|incoming cold|pasted URL'
flutter analyze --no-pub
cd android
./gradlew :app:assembleDebug :app:assembleDebugAndroidTest --offline
adb install -r ../build/app/outputs/apk/debug/app-debug.apk
adb install -r ../build/app/outputs/apk/androidTest/debug/app-debug-androidTest.apk
adb shell am instrument -w -r -e class com.quolivra.app.ShareLinkIntentTest com.quolivra.app.test/androidx.test.runner.AndroidJUnitRunner
```

The direct instrumentation command avoids the uncached Gradle UTP host packages
required by `connectedDebugAndroidTest` in this environment. Inspect its final
`OK` result: adb can exit successfully even when instrumentation reports failures.

Before the fix, three native cases failed on the local Android 37.2 ARM64 emulator
(HTML resolution, EXTRA_HTML_TEXT and ClipData anchors), and the new invalid-first
URL Dart regression failed. After the fix, 26 domain/inbox/preservation tests and
6 workspace/share tests passed. All 9 Android instrumentation tests passed on
the Android 37.2 emulator, including real cold/warm Activity-to-SQLite delivery
and preservation of literal query parameters in an HTML share's plain fallback.
Both debug APKs compiled successfully; the standalone Java selection regression
and `git diff --check` passed. Coverage includes failed acknowledgement,
deduplication, source/annotation preservation, cold/warm/reader callbacks, reader
restoration priority and forbidden backend calls. Flutter analysis passed.

The broader four-suite run had an intermittent closed-SQLite exception during
reader-restoration teardown. A full workspace-only rerun instead had a pending
SQLite timer in the untouched backup-settings test; both runs passed the share
cases. These broader runs are not recorded as successful. Native Activity tests
verify actual initial/plugin-stream delivery through Dart to SQLite; Flutter
tests separately verify incoming shares dismiss a reader and show Home.
No user's phone payload, real Chrome share-sheet interaction, signed release,
iOS sharing or website extraction acceptance is claimed.

## iOS Workmanager compile compatibility — 2026-11-13

Confirmed the installed `workmanager_apple` 0.9.11 native signature accepts
`earliestBeginInSeconds: NSNumber?`. A temporary Foundation-only Swift probe
using that signature and the actual AppDelegate call reproduced the reported
`Int`/`NSNumber` compiler error before the fix and passed `swiftc -typecheck`
with `NSNumber(value: 15 * 60)`. This checks argument compatibility, not the
complete Flutter/iOS linkage. `swiftc -frontend -parse
ios/Runner/AppDelegate.swift` also passed.

`flutter test --no-pub test/local_first_test.dart --reporter compact` passed
all 15 tests, covering local data/UUID preservation, blocked backend transport
and subscription/migration denial. `git diff --check` passed. No behavior,
API/data contract or architecture change was introduced.

Full Xcode is unavailable locally (`xcodebuild -version` reports only Command
Line Tools). Rerun the signed IPA archive on Codemagic; no successful iOS
archive, device execution or store acceptance is claimed here.

## Mac toolchain diagnosis — 2026-11-09

`flutter analyze --no-pub` reported no issues. The complete
`flutter test --no-pub --reporter compact` suite passed 328 tests, with four
optional real-voice-archive checks skipped because `VOICE_PACK_EVAL_DIR` was not
provided. `git diff --check` passed. This confirms the supplied log's analyzer
and test results; dependency-update notices are not failures.

Installed Google Android command-line tools revision 15859902 into the existing
SDK after checking the archive SHA-256 against Homebrew's package metadata;
installed CocoaPods 1.17.0 with Homebrew. A subsequent `flutter doctor -v`
recognizes both. After the user reviewed and accepted the Android SDK licenses,
another `flutter doctor -v` reported a healthy Android toolchain with all licenses
accepted. Only the Xcode category still reports an issue: full Xcode is absent
and iOS remains unavailable. No native
build, signing or device acceptance was performed for this setup-only change.
See [Mac setup](macos-setup.md). App behavior and API/data contracts are unchanged.

## Piper startup failures — 2026-11-03

The 55 focused tests passed:

```sh
flutter test --no-pub test/audio_startup_test.dart test/local_speech_test.dart test/downloaded_speech_test.dart test/local_speech_integration_test.dart
flutter analyze --no-pub
flutter build apk --debug --no-pub
```

Analysis reported no issues and the Android debug APK compiled. Swift syntax
parsing (`swiftc -frontend -parse ios/Runner/LocalSpeech.swift`) and
`git diff --check` passed. Existing workmanager Kotlin/Android SDK tool-version
warnings remain. Regressions cover delayed local startup past 15 seconds,
120-second local and 15-second OS deadlines, immediate error state during slow
cleanup, synchronous native Stop, stale callbacks, retry, terminal native errors
and model-loading failure through DownloadedSpeech/AudioCoordinator. Reader
integration retains local positions/source hashes and blocked backend behavior.

No Android device was connected in `adb devices`; no installation or audible
playback was tested. This establishes the silent-error defect and deadline
handling, not the original underlying synthesis error on the reported phone.
No iOS build, background scheduling or device acceptance is claimed. See
[decision 042](decisions/042-local-voice-startup-failures.md).

## Android browser sharing — 2026-11-02

From `mobile/`:

```sh
javac -d /tmp/reading-share-tests android/app/src/main/java/com/quolivra/app/ShareLinkText.java android/share-tests/ShareLinkTextTest.java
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
javac -d /tmp/reading-export-tests android/app/src/main/java/com/quolivra/app/ExportContent.java android/export-tests/ExportContentTest.java
java -cp /tmp/reading-export-tests ExportContentTest
flutter test test/save_document_export_test.dart test/document_export_test.dart test/document_export_dialog_test.dart
```

This covers complete bytes, close-before-read, one retry for silent empty writes, persistent mismatches and I/O errors, plus suggested filenames and existing renderer/dialog regressions. All 24 targeted Flutter tests and the Java regression passed, analysis reported no issues, and the debug Android APK compiled. Real document providers, process death and iOS destination persistence require device checks. No backend transport or source mutation is involved.

## Shared workspace presentation — 2026-11-02

Run `flutter analyze --no-pub` and `flutter test --no-pub test/workspace_home_test.dart test/workspace_flow_test.dart test/external_source_test.dart test/note_editor_test.dart`. These cover Home in both themes at narrow width/large text, local navigation, collection creation/visibility after scrolling, notebook actions, note editing, retained local data and zero backend calls. The new destination headers and panels reuse Home's theme colors. Native visual/accessibility acceptance remains pending device checks.

Verification: the four targeted suites passed all 37 tests; both additional destination-layout regressions passed at 360×800 logical pixels with 1.6× text scaling (light and dark). Those regressions navigate and scroll all four non-Home destinations, verify saved SQLite records and assert zero backend calls. `flutter analyze --no-pub` and `git diff --check` passed.

## Prominent audio waits — 2026-11-10

`test/local_speech_integration_test.dart` holds offline voice inventory pending,
then exercises Play and native-confirmed Pause in EN/IT/CA/ES, light/dark themes,
at 320×740 with 1.6× text. It checks animated/live status, a distinct bordered
surface above controls, no rendering overflow and more than 400px of unobscured
reading viewport. The rate control scales its label to available width while
retaining its touch target. Audio follow and reader-control navigation tests use
bounded frame pumping because voice discovery can now animate indefinitely in
fixtures without native services. Existing session, error, source preservation
and forbidden-backend tests remain authoritative. Real Android/iOS rendering,
screen-reader announcements and actual speech startup are not device-verified.

Verification: the complete `flutter test --no-pub` suite passed 336 tests with
4 skipped; `flutter analyze --no-pub` reported no issues and `git diff --check`
passed. These results include the eight new language/theme layout cases.

## Reader interaction fixes — 2026-11-10

All 46 tests passed in `reader_interaction_fixes_test.dart`,
`workspace_flow_test.dart`, `reader_rendering_test.dart`, `speed_reader_test.dart`
and `guided_reader_test.dart` using `flutter test --no-pub`. These cover exclusive
radio-mode selection/persistence, outside note-menu dismissal with retained text
and inside actions, and immediate draft editor navigation followed by a real
SQLite save with one draft and zero backend calls. Existing rendering, source
selection, navigation and local-only workspace regressions also pass. Targeted
Flutter analysis of `lib/main.dart` and those five tests reported no issues;
`git diff --check` passed. Native Android/iOS input and accessibility acceptance
have not been verified. Existing concurrent edits were retained.

## Text terminology, reference-only notes and dictation startup — 2026-11-10

The 80 focused tests passed with:

```sh
flutter test --no-pub test/dictation_capture_readiness_test.dart test/text_terminology_test.dart test/app_language_test.dart test/local_speech_test.dart test/selection_notes_test.dart test/reader_rendering_test.dart test/guided_reader_test.dart test/workspace_flow_test.dart
```

Coverage includes all four plural labels, preserved interpolated authored content,
no automatic note-range color in both themes/page-scroll readers, independent
highlights and note navigation, readiness before/after acknowledgement, missing
readiness timeout, stale/duplicate isolation, complete opening phrase forwarding,
one haptic cue per readiness transition and nonfatal unsupported feedback.
Existing SQLite/source/Unicode/blocked-backend regressions in that set passed.

`flutter analyze --no-pub` reported no issues. Android offline
`./gradlew :app:compileDebugKotlin --offline` succeeded (existing Gradle deprecation
warnings); `swiftc -frontend -parse ios/Runner/LocalSpeech.swift` and
`git diff --check` passed. No device was installed or microphone recognition
measured. Swift parsing is not an iOS SDK build. Repeated cold/warm Android/iPhone
capture must still verify the reported missing opening words after update; these
checks validate the repaired startup paths, not OEM speech accuracy.

## Open with local documents — 2026-11-18

Observed checks:

- `flutter test test/document_open_test.dart test/android_share_receiver_test.dart test/capture_flow_test.dart test/local_first_test.dart`: **31 passed**. Covers deferred file receipts, acknowledgement failure/replay, original/UUID/note/code-point highlight preservation, distinct new deliveries, a synthetic 21 MiB PDF, rejection above 100 MiB before SQLite insertion, link captures and forbidden backend transport including restored account state.
- Dart analysis: no issues. Android debug APK and Android instrumentation APK compile.
- `swiftc -frontend -parse ios/Runner/SceneDelegate.swift ios/Runner/AppDelegate.swift` and `plutil -lint ios/Runner/Info.plist`: pass. These are syntax/configuration checks, not an iOS build.
- Added native framework tests for supported content-URI MIME resolution, exclusion of browser URLs, private original copying and acknowledgement cleanup. No Android device/emulator is attached, so these tests were compiled but not executed.
- The additional `ebook_import_test.dart` run passed seven cases and failed `failed MOBI preserves original, UUID and notes on retry/export`: its attempted highlight has no extracted matching passage (`Selection does not match the source`). That fixture and highlight validation were not changed by this work; the broader ebook suite is not reported as passing.

Not verified: signed Android/iOS installation, actual Files/file-manager/provider
Open with delivery (cold and warm), provider grant expiry on hardware, queued
multiple file openings, iOS typechecking/linking, and real 100 MiB document memory
behavior. This machine has Command Line Tools but no full Xcode/simulator.
The large-file fixture uses an injected PDF extractor and does not measure PDFium.
Existing expanded EPUB/MOBI and workspace-backup limits remain independent.

Platform integration follows [Android common intents](https://developer.android.com/guide/components/intents-common)
and Apple's [file URL scene delivery](https://developer.apple.com/documentation/xcode/defining-a-custom-url-scheme-for-your-app)
and [document type declarations](https://developer.apple.com/documentation/bundleresources/information-property-list/cfbundledocumenttypes).
