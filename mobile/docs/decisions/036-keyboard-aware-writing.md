# 036 — Keep writing separate from notebook navigation

Date: 2026-11-02

The source-note editor owns a bounded expanding viewport. Notebook previews have their own scroll area and collapse during keyboard input. Save and attachment actions remain outside the editor scroll area. This prevents notebook content from displacing the active editor when the keyboard reduces available height. The source title and current edit mode retain context; dismissing the keyboard restores the notebook overview.

Writing documents expose attached notes through a counted overview sheet instead of reserving a fixed-height attachment list. Existing reference, edit and duplicate actions stay available. Controller, undo stack and explicit-save behavior survive overview/keyboard changes. Scaffold consumes the standalone screen's keyboard inset once; its keyboard visibility is passed separately to the reusable editor. The drawer consumes its own inset.

This is a presentation change only. Local-only operation, body serialization, stable note UUIDs, source code-point locators, versions, originals, annotations and shared attachment identity remain unchanged. There is no autosave or network integration. Widget tests simulate insets; native IME/device acceptance is separate.
