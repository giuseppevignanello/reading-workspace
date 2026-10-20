# Testing and verification

The approved tier boundary is [free local mobile](features/local-first.md) versus [subscribed cloud/web](features/subscriptions.md). Accounts alone do not grant cloud access. [Migration](features/local-cloud-migration.md) documents UUID snapshots, exact files/passages, atomic acknowledgement, conflicts and limits. The [tier decision](decisions/003-local-free-cloud-subscription.md) supersedes earlier account-required/cache-only assumptions.


## Automated commands

```sh
(cd backend && php artisan test)
(cd apps/web && npm run build && npm run lint && npm test)
(cd apps/mobile && flutter analyze && flutter test)
php scripts/verify-postgres.php
```

The PHPUnit suite uses in-memory SQLite and mocked remote extraction/provider calls. It covers account/token creation, authorization, durable queues, duplicates, failed extraction, retries, locators, conflicts, idempotency, tombstones, collection ownership, encrypted uploads, search isolation, AI consent/citations/usage, export, and account deletion. `SecurityTest` tests unsafe protocols/IPs, untrusted imported content, and fabricated quotes.

`verify-postgres.php` uses the configured restricted runtime identity and rolls back temporary fixtures. It checks non-superuser/non-BYPASSRLS credentials, missing context, tenant read/write isolation, and the actual PostgreSQL FTS expression. SQLite tests alone do not verify RLS or PostgreSQL SQL syntax.

Web Vitest tests cover a failed sign-in, immediate queued capture, Unicode highlight offsets, suppression of stale highlight ranges, and removal of private reader/annotation state when changing accounts. TypeScript/Vite build and lint validate the frontend. Browser verification uses the local demonstration source, never the user's private content.

Flutter tests use SQLite FFI with real FTS and a fake HTTP client. They prove atomic staging, offline durability, Unicode local search, remapping dependent operations, retained conflicts, and stable operation IDs. They do not prove native plugin behavior, OS background execution, platform encryption, or PDF visual rendering.

## Manual release scenarios

Run on Android and iOS: cold/warm share from browsers; sharing before login and across a process restart; capture offline and reconnect; annotate a downloaded source offline; view/download PDF; resume a saved passage across web/mobile; conflict a note/progress on two devices; resolve without losing either draft; expire/revoke a token; export/delete account; confirm cached content cannot leak to a different signed-in user.

Run on web desktop/tablet/phone: navigation collapse, capture dialog, queued/failed/partial reader states, text selection/highlight, note edit conflict, collection/tag assignment, search retention across polling, pagination, consent, and AI disabled/error/citation behavior. Use a controlled provider fixture before credentialed integration.

Security release review must include DNS rebinding and redirected private hosts under controlled network tests, upload/PDF parser resource exhaustion, queue retry/worker termination, stored XSS attempts, and isolated account access. Run dependency audits and provider/infrastructure checks before launch. Existing unit checks are evidence, not a complete penetration test.

## Current recorded evidence

See [status](status.md) for the final counts. Browser screenshots: [desktop reader](screenshots/web-reader-desktop.jpg), [mobile reader](screenshots/web-reader-mobile.jpg). These display only a local original welcome fixture and demonstration annotations.

## Local-first pivot coverage

`SubscriptionMigrationTest` exercises account-versus-subscription denial, paid/trial/promo expiry and renewal cancellation, migration manifests/files/relationships, exact source preservation, idempotency, tenant boundaries, conflict and full rollback. `BillingProviderTest` exercises fixed server price/customer, signed Stripe events, current-state verification, RevenueCat subscriber identity/expiry/revocation and blocking account deletion while external renewal remains active. PHP EPUB checks cover spine order, script removal and invalid archives.

`local_first_test.dart` proves anonymous/expired zero backend calls, local TXT/EPUB/article processing, original-file ZIP export, stable identities and account entitlement denial. Migration tests cover stable restart snapshots, atomic relation/file mapping, incomplete/empty acknowledgements, concurrent local edits and retained progress versions. Legacy outbox tests explicitly arrange old outbox operations; new local edits use snapshot reconciliation.

Web tests include unpaid login without content requests. Provider/native SDK calls are not exercised by these tests. See [status](status.md) for final counts and [release checklist](release-checklist.md) for real device/billing acceptance. `verify-postgres.php` additionally tests subscription/migration tables under actual FORCE RLS.

Final migration race checks also cover newly added rows and changed original bytes after upload, and reject two local UUIDs mapping to the same cloud record.


## Source notebooks and drafts — 2026-10-15

The interaction update adds regression coverage for exact-range highlight toggling (including historical duplicates), Unicode passage-note creation, source notebooks, empty drafts, repeated versioned edits, copying notes into multiple writing documents, and independent reference snapshots. Backend checks cover foreign ownership, subscription denial, stale draft versions, source-selection rejection, reference retention after source-note deletion and annotation metadata migration. SQLite checks retain originals/linked notes after toggling and exclude inactive highlights from search without backend transport.

Validation for this update: full PHPUnit suite (58 tests), Vitest (10 tests), web production build and lint, Flutter analyzer and Flutter SQLite/unit suite (24 tests). The Flutter runner requires a localhost test socket; this is test infrastructure, not mobile application backend transport. Native device acceptance and real PostgreSQL RLS verification were not performed for this update.

## Reader note drawer — 2026-10-16

Verified: 14 web regression tests, production build and lint; 26 mobile tests; 41 focused backend tests in `WorkspaceTest`/`SubscriptionMigrationTest` (216 assertions). Checks include Unicode anchors, fallback to the visible passage, retention across drawer close/reopen, checkpoint navigation, consecutive versioned source-note edits, reuse in multiple writing documents, source notebook retention and existing ownership/subscription/migration rules. Flutter widget interactions use a repository double, complemented by the real SQLite/domain suite. No credentialed provider or device acceptance is implied.

A local browser preview with fictional content also verified the responsive drawer and checkpoint-to-existing-note flow: [note editor screenshot](screenshots/web-note-drawer.png). Native Android/iOS keyboard, selection and gesture acceptance remains required.

## Portable note formatting — 2026-10-16

Verified: 30 web tests, production build and lint; 42 Flutter tests and analyzer; 41 focused existing backend workspace/subscription/migration tests (216 assertions). Both platforms consume `fixtures/note-formatting.json` for identical Unicode selection, delimiter toggling, combined bold/italic, multiline inline formatting and block/list transformations. UI tests cover toolbar shortcuts, preview/write preservation and safe literal HTML; source-note requests retain the original exact locator, and real SQLite copies retain formatted bodies/reference snapshots in multiple destinations. Authorization contracts are unchanged and existing denial/conflict checks pass.

A fictional local browser preview verified rendered headings, bold/italic, bullets and quotations and returning to the complete editing buffer: [formatted note preview](screenshots/web-note-formatting.png). Native device keyboard, selection and undo behavior still require manual acceptance.

## Visual editor and note-flow corrections — 2026-10-16

Verified: 37 web tests, production build and lint; full 46-test mobile suite plus focused visual-reader tests after final lifecycle refinements, and Flutter analyzer; 41 existing backend workspace/subscription/migration tests (216 assertions). No backend route/schema or authorization changes were necessary. Vite reports a non-blocking advisory for the larger editor-containing main bundle.

Coverage now uses actual visual editing engines: styles are rendered directly in editable text, original bodies are not rewritten on mount, histories are isolated between notes, Unicode anchors survive saves, and the FAB opens an empty new note after saving. Separate unsaved buffers survive moving between passages. Source notebooks omit source quotes and navigate to existing locators. Create-and-add retains a newly created destination on append failure and retries without duplicate creation, including real SQLite title/returned-record checks. The shared formatting fixture now tests visual document parsing/readable content rather than the superseded marker-insertion implementation.

A fictional browser preview additionally verified typing visibly bold text, save-and-create-and-add, reopening a blank note, explicit re-editing, note-only notebooks, and jumping from a notebook note to passage 2. Evidence: [visual editor and new destination](screenshots/web-visual-note-editor.png), [note-only source notebook](screenshots/web-source-notes-only.png). Native Android/iOS keyboard, accessibility, clipboard, plugin build and IME acceptance remain unverified; rebuild the app for the new editor bridge.


## Application preferences, session resume and capture — 2026-10-19

Verified: Flutter analyzer with no issues; 105 mobile tests; 47 web tests plus production build/lint; 46 backend WorkspaceTest/SubscriptionMigrationTest tests (264 assertions); `git diff --check`. The web bundle-size advisory remains non-blocking.

New mobile tests cover real SQLite and mocked source HTTP from pasted URL/initial share/live share through visible source and opened reader, immediate durable confirmation during delayed extraction, organization retention on failure/retry, redirect/media-type handling, duplicate share reuse, serialized pending acknowledgements, original URL punctuation, interrupted extraction recovery, timestamp ordering, active reader startup/share precedence and global theme navigation. Preference tests verify persistence, invalid defaults, rapid writes and failed-write recovery. SQLite reopen and full migration mapping tests assert stable active-document identity without changing originals, progress or source text. The extraction/migration race regression verifies that a snapshot contains completed local extraction and no automatic sync starts while upgrade is waiting.

Web tests cover startup/global theme persistence, off-page active-document loading, StrictMode restoration, passage fraction flush without synchronized progress writes, deleted targets, corrupt checkpoints, storage write failure and subscription/account isolation. Real Android/iOS share-sheet delivery and termination behavior, native PDF viewing and live site-specific restrictions remain device/integration acceptance work.

## Local mobile audio baseline — 2026-10-20

Implemented native offline TTS and strict local dictation through app-owned platform channels, without new package/model/backend/billing changes. See [audio](features/audio.md) and [ADR 017](decisions/017-local-native-audio.md). Validation: full mobile suite **138 tests passed**; Android offline debug APK build passed; Swift syntax parsing and iOS project/plist/EN/ES/IT permission-resource validation passed. Dart analysis passed with no issues. A final focused speech/editor rerun (30 tests) also passed after dialog cancellation safeguards. The Android build uses the existing Android Studio JBR because the shell default Java 8 cannot run Gradle 9.3.1. Existing Gradle/plugin deprecation warnings remain; dependencies were not changed to address them.

New unit/widget tests cover immutable reflowed source projection, Unicode sentence bounds, stale callback isolation, no progress from queued text, failed position writes, unsupported recognizers, revised partial transcripts and microphone cancellation on background. Real SQLite/Quill tests verify explicit transcript confirmation and note save, exact quotations/canonical note identity, migration capture denial, narrow-screen player, separate visual/audio metadata and source-hash-validated resume. Backend transport is forbidden in these fixtures.

Reproduction (existing dependencies/toolchain):

```sh
cd apps/mobile
flutter test --no-pub
dart analyze lib test/local_speech_test.dart test/local_speech_integration_test.dart
cd android
env JAVA_HOME='/Applications/Android Studio.app/Contents/jbr/Contents/Home' ./gradlew :app:assembleDebug --offline
```

A build or mocked bridge does not verify OS engine privacy, installed language packs, background/lock/headset behavior, permission sheets, WER/latency/thermal performance or store acceptance. Samsung model/OS/device access remains pending. This host has only active Xcode CommandLineTools: iOS source syntax/resources were checked, **no iOS compilation or device acceptance**. Local neural evaluation remains gated on hardware/licensing/measurements; cloud audio is deferred. Follow the [audit protocol](plans/phase-2-audio-audit.md) and audio device checklist before release. No model/provider/billing calls or production migrations were used.

## Speech language fixes, direct spoken notes and background playback — 2026-10-20

Full Flutter regression suite: **151 tests passed**. The native JVM locale helper passed **16 assertions**, including English/Italian/Spanish ISO-3 and underscore variants, exact/generic recognizer assets and rejection of unrelated languages. Android `:app:assembleDebug --offline` passed with the existing JBR/Gradle cache; no dependencies were added. iOS Swift syntax parse passed; no iOS typechecked build or phone acceptance is claimed. Final static analysis and whitespace checks accompany this update.

New tests verify persisted installation-wide dictation locale (including restart, write/read failures and stale reads), actual chosen voice locale, clear missing-asset errors, two-action Text note/Speak note FAB, selected exact quotation, no editable transcript/language picker before direct voice save, later edits retaining canonical identity/source provenance, failed-save retry and no stop on reader background/screen-lock lifecycle events. Existing note/drawer/selection tests now choose Text note after opening the action menu. Real SQLite tests forbid backend transport. Native platform calls remain test doubles in Flutter, so physical speech/permissions, power behavior and actual media buttons remain device acceptance work.

Native normalization check, without a test library installation:

```sh
'/Applications/Android Studio.app/Contents/jbr/Contents/Home/bin/javac' -d /tmp/reading-speech-locale-tests apps/mobile/android/app/src/main/java/com/readingworkspace/mobile/SpeechLocales.java apps/mobile/android/speech-tests/SpeechLocalesTest.java
'/Applications/Android Studio.app/Contents/jbr/Contents/Home/bin/java' -cp /tmp/reading-speech-locale-tests SpeechLocalesTest
```

`adb devices -l` returned no attached devices during this update. Install the updated debug APK over the existing app, then verify EN/ES/IT installed assets, Settings → Dictation language, direct selected-text speech-note save, later note editing, headphone controls and audible 30-minute screen-off/background playback on the Samsung. Run the equivalent iPhone matrix with Xcode before claiming platform acceptance. All cloud audio/model/provider/billing work remains deferred.

## Immediate voice-note capture and language follow-up — 2026-10-20

- Full mobile regression: `flutter test --no-pub` — **157 passed**. New coverage starts inline dictation once for global en-US/en-GB/it-IT/es-ES, checks no initial modal, Finish/final-result timeout with partial text, cancellation, stale final isolation, unavailable-service diagnostics, editable Accept, failed-save retry and exact selected source anchors. Local SQLite/HTTP-denial integration continues to verify canonical note persistence only on acceptance and no backend traffic.
- Native locale helper: bundled JDK compile and `SpeechLocalesTest` — **16 assertions passed** against production normalization/TTS matching. Obsolete recognition-inventory matching was removed because recognition now starts directly through the dedicated local service. This JVM check does not exercise Android services or multiple installed engines.
- Android `:app:assembleDebug --offline` — **passed** with existing cached dependencies/JBR; rebuilt APK includes multi-engine offline TTS inventory, selected-engine playback, removal of the STT support-inventory gate and local-only device/OS diagnostics after capture failures.
- Dart analysis of `lib` and changed speech tests — clean after correcting a test-style finding. `git diff --check` passed. No dependency/model/billing changes.
- One intermediate regression run caught missing rendering of the local diagnostic line; corrected and the full 157-test suite passed afterward.
- No physical Android device connected. User reports Italian voices installed under both Samsung and Google, possible Galaxy A20 (uncertain model/Android version), and the old missing-offline-pack dictation error. The final build distinguishes recognition packs from TTS voices and shows device/OS locally on failure. Italian listening, dictation availability/quality and physical background playback remain hardware acceptance gates. API <31 or devices without a dedicated local recognition service remain unsupported for dictation; no generic/server fallback was added. No new iOS native code was changed in this follow-up; prior syntax validation remains distinct from an iOS build/device acceptance.
