# 005 — Passage checkpoints and a contextual note drawer

Date: 2026-10-16

Reader notes use a small floating action and an editor opening from the right on web and mobile. The reading column remains available at full width while the editor is closed. An explicit selection anchors a note; without one the current extracted passage anchors it (a maximum 20,000-code-point prefix is quoted). Freeze that anchor while writing. Checkpoints group notes by existing passage ID, and offer both creating another note and editing any existing note there.

Keep source notebooks as derived views of `document_id` annotations, as in decision 004. Destination writing documents receive saved-note snapshots through the existing append operation; they do not move annotations away from their source. No new annotation schema or backend routes are needed. Existing version conflicts, entitlement/ownership checks, local-only operation and migration acknowledgement remain unchanged.

The slider represents the viewed passage, independently of persisted explicit reading bookmarks. Navigating or opening the drawer requires no new network operation. Retain unsaved editor state while opening/closing within a reader session; explicit switching asks before discarding it. PDF checkpoints refer to extracted passages; visual coordinate anchoring remains outside this change.
