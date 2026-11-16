# 051 — Native selection, explicit highlights and persistent colors

Date: 2026-11-16

Supersedes ADR 049's header composition. Keep Flutter's platform selection
recognizers/handles, but update only header listeners as the range changes.
Rebuilding the reader replaces rich SelectableText controllers and loses native
selection during a drag. Persist only on an explicit Highlight click; selection,
drag release, Copy, note creation and choosing a future color never create a mark.

Use five header buttons: Copy, Highlight (Remove highlight on saved ranges), written
note, dictated note, and palette. The title yields its width while selected so these
commands and Back fit a 320-pixel screen. Keep native context-menu commands.
Freeze exact quotations/code-point locators before focus moves to another action.
Serialize writes and defer repainting saved spans until native selection clears.

Persist the palette name in workspace metadata reader_highlight_color. Reuse the
existing highlight color field; no migration is necessary. Unknown stored values
fall back to yellow for display only. Palette edits recolor all intersected saved
marks and remember the color in one local transaction. Removal tombstones entire
intersected marks, preserving identities and independent note references. Creation
is idempotent and validates the source range/hash; edits use current stored versions.
No automatic splitting, source rewriting, UUID replacement or transport is added.

Android/iOS widget gestures, persistence/reopen and preservation tests validate
these contracts; they do not establish real-device or store acceptance.
