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

Reader appearance is saved locally across books: three fonts, eight text sizes and six background choices, with a preview and shared controls in Settings and Reader settings. Original PDF pages keep their own appearance. See [reader settings](docs/features/reading.md).

Startup reopens the previous local SQLite workspace, including existing installations' retained data. Settings contains local reading preferences, **Export all local data**, **Import local backup**, and **Open a previous local workspace**. No account, upgrade or synchronization screen is exposed.

Backups include the active workspace's saved records, originals, annotations, stable identities, positions, recovery data, theme/audio preferences and pending shared links. Import opens a separate local workspace and preserves the previous one. Older v1 ZIP exports are supported with the data they originally contained. ZIPs are readable, limited to 256 MiB, and contain saved state only. See [local backup](docs/features/local-backup.md) for the format, checks and limitations. Previously retained workspaces can be exported separately.

Android requires the platform SDK matching `android/app/build.gradle.kts`. iOS requires Xcode, signing and the app group for Runner/ShareExtension. `configure-ios-share.rb` resolves its own project directory. Native signing, real-device speech/share behavior and store acceptance must be checked separately.

[Standalone architecture](docs/standalone.md), [local reading](docs/features/local-first.md), [reader](docs/features/reading.md), [notes](docs/features/annotations.md), [audio](docs/features/audio.md).
