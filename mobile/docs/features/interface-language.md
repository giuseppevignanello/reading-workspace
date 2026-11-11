# Mobile interface language — 2026-10-30

## Text terminology — 2026-11-10

Plural library terminology now reads **Testi** (Italian), **Texts** (English),
and **Textos** (Catalan/Spanish), including notebook headings, search, saved-item
summaries, help and deletion copy. Grammatical articles/adjectives follow the new
nouns. Literal lookup keys remain stable; English has explicit display overrides
rather than changing identifiers throughout active reader work. User-authored
content, singular bibliographic references, open-source licensing copy, persisted
records and API/storage names are unchanged. No migration or transport is added.

Validation: `text_terminology_test.dart` checks all four headings and summaries,
absence of the old plural terms in translations, and verbatim interpolated user
content. Existing placeholder, language preference and workspace tests still apply.
Native localization/accessibility acceptance requires device verification.


## Behavior

The complete Flutter interface has bundled English, Italian, Catalan and Spanish copy: navigation, Settings, capture, collections, source notebooks, note/document editors, reader controls, appearance, search, deletion/export/backup dialogs and local audio/dictation messages. Flutter Material/Cupertino controls and the rich-text editor use the resolved locale too.

Settings → App language defaults to Use phone language. The resolver scans the phone's preferred locales in order, matches supported language codes regardless of region (for example es-MX and ca-ES), and falls back to English if none match. A manual selection takes effect immediately, including open Settings and retained routes. Use phone language restores automatic selection and follows subsequent OS locale changes. Names in the picker are English, Italiano, Català and Español so that users can recover from an unfamiliar interface.

Recent notes on Home display a compact plain-text preview of their body, never a fabricated note title. Empty/whitespace-only bodies display the translated Empty note label. Writing documents retain their titles and appear in Documents rather than the recent-note list. Existing legacy note titles remain stored.

## Contracts and implementation

`AppLanguage` stores `system|en|it|ca|es` in installation secure storage under `app_language`. Missing/invalid values use `system`. Writes are serialized; a failed write preserves the session selection and permits later retries. A late startup read cannot overwrite a newer manual selection. Preference read failures are isolated from theme/audio loading.

The preference is independent of workspace/account/database identity and of audio language, text-language detection, installed voices and dictation packs. It is retained across workspace changes and backup imports; existing ZIP v1/v2 backup contracts are unchanged and do not include this installation preference. It requires no network, subscription or backend. Existing restored sessions/background no-ops remain local.

`MaterialApp` supplies Flutter's bundled localization delegates and four supported locales. `tr(context, literalTemplate, arguments)` registers a Localizations dependency for each UI consumer. `messages.dart` keeps Italian, Catalan and Spanish translations keyed by English literals. Placeholder replacement runs once, leaving interpolated user text (including braces, emoji, URLs and UUIDs) untouched. Fixed persisted enum/status labels and known domain-error messages are translated only at presentation. SpeechCopy uses this same catalog and the current UI preference; audio locale remains separately configurable. Save dialogs receive a translated title without importing UI dependencies into data code.

No source text, note body/title, database schema, API, stable UUID, tombstone, source locator, stored status, recovery snapshot or original file changes. New writing documents receive a localized default title only when created. Existing titles are never renamed.

iOS declares all four supported app languages and includes localized microphone/speech permission descriptions. Android includes Catalan offline playback notification resources alongside existing English/Italian/Spanish resources. OS-owned permission prompts, notifications, file pickers and share surfaces follow platform language rules, independently of the in-app picker.

## Validation

Unit tests cover preferred-language order, regional matching, fallback, persisted selection/reload, invalid storage, stale reads, retry after write failure, all translation placeholders and safe interpolation. Widget/SQLite regressions switch through all four languages in open Settings, verify audio UI labels, return to automatic Catalan after a phone locale change, and compare exact retained note records with zero backend traffic. Home checks verify empty/body previews and narrow large-text layouts in all four languages; heading actions wrap within the available width. Existing domain/reader/capture/backup/audio tests remain applicable.

Verification on 2026-10-30: `flutter analyze --no-pub` reported no issues; `flutter test --no-pub` passed all 234 tests. `git diff --check` and plist/Xcode-project syntax checks passed. All 396 bundled app-copy entries retain matching placeholders across languages.

## Limitations

User content is never automatically translated. Generated document-export structural headings retain their existing English format; this interface change does not revise export contracts. OS/engine diagnostic identifiers and unknown third-party errors can retain their original text. Native localization/permission, keyboard, screen-reader, notification and store acceptance require device validation; analyzer and widget tests do not establish platform acceptance.
