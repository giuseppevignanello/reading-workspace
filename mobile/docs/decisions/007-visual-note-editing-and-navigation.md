# 007 — Visual editing and contextual note actions

Date: 2026-10-16

This supersedes the marker-visible Write/Preview editing decision in 006. The user requires formatting directly inside the editable text. Use mature visual editing engines (Tiptap/ProseMirror on web, Flutter Quill on native) while keeping the existing string body and portable Markdown storage. Parse the supported subset explicitly into safe text/style documents: never load user HTML, images or links as active content. Opening content is read-only with respect to persistence; only intentional edits/saves serialize it. Source originals, quoted references, locator offsets and migration entities remain unchanged.

The floating action starts a new note at the current passage/selection and lists existing notes for explicit editing. A saved note is not a default new-note buffer. Scope unfinished buffers by anchor or edited note ID so navigation does not silently reuse another passage's draft. These are reader-session buffers, not a new autosave promise.

A destination can be selected or created inside the note flow. Save the note, then create a destination if needed, then append through the existing versioned contract. Retain a created destination if append fails; let the user retry it rather than creating duplicates or deleting durable content. No combined new API or schema is necessary.

Source notebooks are views of all annotations with the source document ID, as in 004. Their UI contains note bodies and direct passage actions, without replaying the stored quotation/full source text. Preserve all hidden provenance. Explicit navigation hints override bookmarks for that opening only and do not persist reading progress. Legacy missing locators open the source; do not fabricate an exact location.
