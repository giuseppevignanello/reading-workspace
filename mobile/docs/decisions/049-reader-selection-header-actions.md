# 049 — Reader selection actions in the header

Date: 2026-11-14

Use the existing reader AppBar action slots for highlight, written note and
locally dictated note while an extracted-text selection is nonempty. Restore the
general actions when it clears. This keeps frequent annotations directly reachable
without traversing platform selection-menu overflow, using the same shared Flutter
implementation on Android and iOS. Keep platform selection-menu actions available.

Share annotation callbacks between both entry points and capture the quotation
and source locator when building them, before a tap transfers focus. Preserve the
existing highlight toggle, note editor and local dictation/review/save semantics,
including Unicode code-point bounds, hashes, original bytes and stable identities.
Use icon-only buttons with localized tooltips and semantic labels. No schema,
network adapter, dependency or cross-project contract is introduced.

Widget tests cover both platform variants and all three selectable reading modes;
physical-device selection, accessibility and microphone acceptance remain manual.
