# Reading Workspace Mobile

Independent Flutter application for Android/iOS. This folder can become a separate repository. Builds and tests require only this folder and Flutter; no backend, web project, API URL, account or subscription is required.

```sh
flutter pub get
flutter run
flutter analyze
flutter test
flutter build apk --debug
```

Keep the package/bundle identity and signing identity when updating an installed application, so the OS retains its existing databases and files. This change moves source directories; it does not rename installed SQLite databases, app groups, packages or bundles.

The app reads and annotates local PDF/EPUB/TXT sources, captures articles directly from their original websites, organizes notes and collections, and exports workspace data/originals. Local audio uses installed offline platform capabilities. Importing links requires the source website; there are no backend, AI, telemetry or billing calls.

Startup reopens the previous active SQLite workspace, forces local mode and cancels old background sync tasks. Account metadata is retained solely to find previous local caches. Files, annotations, stable identities, checkpoints, outbox and interrupted migration snapshots are preserved. Cloud settings, login, purchases and account deletion are removed from the UI. The old API adapter always rejects transport, even if a stored entitlement or flag says cloud is enabled.

A future integration must supply an explicit API adapter and account/entitlement flow, retain local originals and annotations, and activate synchronization only after complete acknowledgement. No feature flag enables it in this release.

Android requires the platform SDK matching `android/app/build.gradle.kts`. iOS requires Xcode, signing and the app group for Runner/ShareExtension. `configure-ios-share.rb` resolves its own project directory. Native signing, real-device speech/share behavior and store acceptance must be checked separately.

[Standalone architecture](docs/standalone.md), [local reading](docs/features/local-first.md), [reader](docs/features/reading.md), [notes](docs/features/annotations.md), [audio](docs/features/audio.md).
