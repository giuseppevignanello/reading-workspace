# Quolivra Mobile

The share icon in sources, notes and writing documents now offers **Download document**
or **Share document**. Both retain PDF/DOC/TXT/Markdown and reference options.
Sharing opens the phone’s native destination chooser; see
[document sharing and device limits](docs/features/document-export.md#download-or-share--2026-11-19).

**Open with Quolivra** now imports local PDF/EPUB/MOBI/TXT documents through
Android document intents and iOS file URLs. Original-file imports allow up to
100 MiB. See [capture behavior and device-verification limits](docs/features/capture.md#open-with-local-documents-and-larger-imports--2026-11-18).

Local translation is available from the reader's translation icon, using
Mozilla Marian/Bergamot sentence models for English, Italian, Catalan and
Spanish. Translation appears progressively; the original remains accessible
and annotations keep their original source anchors. Missing models download
only after explicit action. Android API 28+ is required. Native batch limits have been corrected to prevent
a process abort at model load. Android refuses translation under detected memory
pressure; interrupted native attempts show a warning before a manual retry.
See [crash correction and limits](docs/decisions/056-translation-native-batch-safety.md).
The 4 GB RAM target
and translation quality still require physical-device acceptance. See
[translation behavior](docs/features/ai.md#local-translation--2026-11-16).

Audio waits now appear in a contrasting bordered panel above the player controls,
with animated progress for offline voice discovery and playback preparation. The
panel reserves space below the text so reading stays available. See
[audio wait behavior and validation limits](docs/features/audio.md#prominent-nonmodal-audio-waits--2026-11-10).

Listening now follows the spoken sentence automatically, including within long
paragraphs and across reader pages. Disable **Follow passage** in Audio settings
to browse freely. See [audio follow behavior and limits](docs/features/audio.md#automatic-audio-follow--2026-11-03).

Android browser sharing accepts plain/formatted text, HTML anchor destinations,
ClipData links and text-based multiple-share intents, preserving the article URL
when a preview image accompanies it. Unsupported shared content shows a message.
Android receives shares through a dedicated native entry point and persists them
before opening Flutter; startup/resume recovers deliveries without relying on a
live plugin listener. See [capture behavior and verification limits](docs/features/capture.md#durable-android-share-receipt--2026-11-14).

Voice notes now distinguish microphone preparation from **Listening**. Wait for
**Listening** before speaking; Android startup is asynchronous. See
[dictation readiness](docs/features/audio.md#dictation-startup-readiness--2026-11-02).

Launcher artwork, regeneration and safe update guidance: [app icon](docs/features/app-icon.md).

PDF listening joins physical line wraps and split words without changing the
visible document or annotations, including previously imported PDFs. See
[PDF audio behavior and limits](docs/features/audio.md#pdf-speech-line-reflow--2026-11-02).

Piper preparation allows a longer bounded cold start, and synthesis failures now
retain an error/retry explanation instead of silently returning to Play. See
[audio startup behavior and limits](docs/features/audio.md#piper-startup-and-visible-failures--2026-11-03).

While a reading voice prepares audio, the reader shows a spinner and a localized
preparation message until playback starts. See [audio behavior](docs/features/audio.md).

Optional neural reading voices are available in **Settings → Offline reading
voices** and the reader's audio settings: Italian, Spanish, Catalan and English.
Each voice downloads about 21 MB only when requested and occupies about 37 MB
installed; allow roughly 100 MB free while installing. After installation,
inference and playback stay on the phone. Voices can be removed independently.
OS voices remain available; dictation assets are separate. See [audio behavior,
validation and limits](docs/features/audio.md) and [decision 039](docs/decisions/039-downloadable-local-reading-voices.md).

The optional Supertonic 3 int8 pack exposes the original numeric speaker
references (`sid 0` through `sid 9`) across the same four languages from one
shared roughly 129 MB archive. Four GB Android/iOS behavior remains a
device-validation target. See [numeric speaker references](docs/features/audio.md#supertonic-numeric-speaker-references--2026-11-16).

Document export filenames omit an existing source extension before adding the chosen output extension. Android verifies saved bytes and retries a mismatched write once; see [export behavior and limits](docs/features/document-export.md).

Independent Flutter application for Android/iOS. This folder can become a separate repository. Builds and tests require only this folder and Flutter; no backend, web project, API URL, account or subscription is required.

```sh
flutter pub get
flutter run
flutter analyze
flutter test
flutter build apk --debug
```

### Store build numbers

The next store upload uses `version: 1.0.0+4` in `pubspec.yaml` with visible
version `1.0.0` and Android `versionCode`/iOS `CFBundleVersion` `4`.
Increment the number after `+` before each new store upload,
using a number greater than all builds already uploaded to either store.
Codemagic must build the commit containing this change. If its workflow supplies
`--build-number`, that argument overrides `pubspec.yaml`. Set it to the new unused
number or remove the override. No Codemagic workflow file is stored here.

Validation: Android reads `flutter.versionCode`/`flutter.versionName`; iOS reads
`FLUTTER_BUILD_NUMBER`/`FLUTTER_BUILD_NAME`. This metadata change does not verify
signed compilation or store acceptance. The iOS share extension now declares
`CFBundleName` and uses the same generated Flutter version settings as Runner;
see [the upload correction and validation limits](docs/features/capture.md#ios-share-extension-store-metadata--2026-11-22).
Runner declares a localized photo-library purpose for build 4. See the
[ITMS-90683 correction and IPA checks](docs/features/capture.md#ios-photo-library-purpose--2026-11-23).

Keep the package/bundle identity and signing identity when updating an installed application, so the OS retains its existing databases and files. This change moves source directories; it does not rename installed SQLite databases, app groups, packages or bundles.

The app reads and annotates local PDF/EPUB/MOBI/TXT sources, captures articles directly from their original websites, organizes notes and collections, and exports workspace data/originals. Local audio uses installed offline platform capabilities. Importing links requires the source website; there are no backend, AI, telemetry or billing calls.

The interface supports English, Italian, Catalan and Spanish. It follows the phone’s preferred languages by default; Settings → App language offers a persistent local override and a return to the phone default. Home note cards show note content instead of “Untitled note”. See [interface language](docs/features/interface-language.md).

Reader appearance is saved locally across books: four text alignments (left, center, right and justified), three fonts, eight text sizes and six background choices, with a preview and shared controls in Settings and Reader settings. Original PDF pages keep their own appearance. See [reader settings](docs/features/reading.md).

Startup reopens the previous local SQLite workspace, including existing installations' retained data. Settings contains local reading preferences, **Export all local data**, **Import local backup**, and **Open a previous local workspace**. The app starts locally. Builds configured with an HTTPS cloud origin can connect an existing Premium account and synchronize the current workspace after a complete server acknowledgement. See [Premium configuration](docs/features/subscriptions.md) and [sync behavior](docs/features/offline-sync.md).

Backups include the active workspace's saved records, originals, annotations, stable identities, positions, recovery data, theme/audio preferences and pending shared links. Import opens a separate local workspace and preserves the previous one. Older v1 ZIP exports are supported with the data they originally contained. ZIPs are readable, limited to 256 MiB, and contain saved state only. See [local backup](docs/features/local-backup.md) for the format, checks and limitations. Previously retained workspaces can be exported separately.

Android and iOS require the platform toolchains and signing setup described in
the development documentation. Native signing, real-device speech/share
behavior and store acceptance must be checked separately.

For missing Android command-line tools, SDK licenses, Xcode or CocoaPods, see
[Mac development setup](docs/macos-setup.md). Package-update notices from
`flutter pub get` are informational; they do not mean dependency resolution failed.

[Standalone architecture](docs/standalone.md), [local reading](docs/features/local-first.md), [reader](docs/features/reading.md), [notes](docs/features/annotations.md), [audio](docs/features/audio.md).

Sources without files are supported: use **+ → Source without a file** to add a paper book or other bibliographic source with title, optional author and edition. Its notebook accepts formatted notes with optional page/chapter labels. **Save and add to document** combines these notes with uploaded-source notes through the same shared identities and export flow. See [external sources](docs/features/external-sources.md).

The source notebook also offers **Speak note**: dictate locally, review the transcription and accept to save it as a source note. Discard saves nothing; recordings are not retained.

New article captures keep hyperlinks on the original words and recover supported article introductions/author biographies. Article featured images and declared EPUB covers are saved offline. **Set featured image** in a source’s Library menu, Reader settings or external-source notebook lets you add/replace artwork for any source, including PDF/TXT and paper books. See [capture](docs/features/capture.md) and [decision 034](docs/decisions/034-inline-links-and-source-artwork.md).

MOBI imports support DRM-free legacy MOBI text with uncompressed or PalmDOC records (UTF-8/Windows-1252). KF8-only and HUFF/CDIC books are unsupported; originals remain available on failure. EPUB is already supported, including spine order and packaged images. See [ebook capture](docs/features/capture.md#local-ebook-formats--2026-10-30).

Home includes up to three recent writing documents with direct editor access, and recent note previews show the linked source title when available. The refreshed layout adds a tonal header, Library/Documents shortcuts and themed cards. See [Home behavior and limits](docs/features/organization-search.md#mobile-home-refresh--2026-11-02).

Writing keeps the active note above the keyboard with fixed save actions, a word count and a keyboard-dismiss control. Attached notes in writing documents open from a counted overview, leaving more room for authored text. See [keyboard-aware writing](docs/features/annotations.md#keyboard-aware-mobile-writing--2026-11-02).

Documents, Search, Collections, Library, Settings and source-without-file notebooks share Home's tonal headers and rounded panels in both themes. See [workspace presentation](docs/features/organization-search.md#shared-workspace-presentation--2026-11-02).
