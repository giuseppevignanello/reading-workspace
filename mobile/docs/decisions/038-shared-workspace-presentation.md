# 038 — Shared workspace presentation

Date: 2026-11-02

Home's tonal gradient header, rounded bordered surfaces and section hierarchy are the visual reference for the mobile workspace. Documents, Search, Collections, Library, Settings and external-source bibliography reuse small presentation widgets in `workspace_style.dart`; Home consumes the same widgets. Colors come from the active Material color scheme in both themes. Actions remain owned by their existing screens.

This keeps destination styling aligned without introducing storage, navigation, dependencies or network behavior. Specialized reading and keyboard-aware editing layouts keep their content-specific structure. Existing local records, original files, annotations, stable UUIDs and code-point locators remain unchanged.

Validate with Flutter analysis and Home/workspace/notebook/editor regression suites. Automated checks do not establish native-device appearance or platform acceptance.
