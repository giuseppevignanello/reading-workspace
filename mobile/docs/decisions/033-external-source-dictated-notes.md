# 033 — Direct dictated notes for external source notebooks

Date: 2026-10-30

Expose Speak note directly in the external-source notebook, alongside New note. Reuse the reader's existing inline `DictationDialog` capture and editable review flow, global audio-language preference and offline native transport. Accept persists through `createNote(documentId:)` with `voiceNoteBody` so speech punctuation remains literal authored prose. Discard creates no note; save errors retain the review for retry.

External sources have no extracted passages. Their dictated notes retain the ordinary external bibliography and stable UUID provenance, without invented source text, hashes or character locators. Optional page/chapter information remains editable through the saved note editor. No schema, HTTP, entitlement, synchronization or audio-retention change is needed; mobile remains anonymous and local.

SQLite/widget regressions cover capture, review, discard, provenance and retry. They simulate native events and do not establish Android/iOS device recognition acceptance. The existing editor microphone remains available for inserting reviewed text into an explicitly saved note buffer.
