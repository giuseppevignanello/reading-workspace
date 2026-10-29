# 024 — Place exported provenance beside each note

Date: 2026-10-28

Replace the terminal References section from decision 020 with a reference directly following each note/highlight. Keep provenance separate from authored bodies in an ephemeral section-index map, allowing TXT, Markdown, PDF and RTF to preserve the same association while styling references independently. Existing section constructor callers remain compatible.

Use explicit numbered labels, smaller indented grey references in PDF/RTF, Markdown blockquotes and TXT indentation. PDF section headings, margins, spacing and page numbering establish a readable hierarchy. Permit long content to paginate rather than forcing whole note/reference pairs into a page-sized box. Prefer whitespace when bounding PDF chunks and retain a hard split for pathological unbroken runs.

No persisted data, transport, identity, source locator, attachment-resolution, export destination or references-off contract changes. Generation remains local and read-only. See [feature behavior, validation and limitations](../features/document-export.md).
