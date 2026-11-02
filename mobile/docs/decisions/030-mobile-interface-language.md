# 030 — Bundled mobile interface languages

Date: 2026-10-30

Use an installation-local interface-language setting with phone-language selection by default, English fallback, and explicit English/Italian/Catalan/Spanish overrides. Keep it separate from workspace data and audio/dictation language. This prevents a UI-language change from changing source interpretation or installed speech capabilities.

Use Flutter's locale/delegate mechanism for framework controls and a bundled literal-template catalog for app copy, including existing speech messages. Context-dependent lookups rebuild retained dialogs/routes without resetting their editing state. Interpolate arguments in a single pass and translate storage enums only at display boundaries; never translate user-authored text or migrate stored content.

Retain existing ZIP backup formats; the new preference belongs to the installation and survives opening other workspaces. OS-owned UI follows native language selection. Preserve native application identity, source locators, stable UUIDs, originals, note bodies and historical legacy titles. Home note cards show body previews instead of a title field that notes do not have.

Consequences: all four catalogs ship offline, translations need placeholder checks, and new user-facing literals must be added to the catalog. Unknown native/library diagnostics and existing generated export headings are outside this interface catalog. See [interface language](../features/interface-language.md) for behavior, validation and limitations.
