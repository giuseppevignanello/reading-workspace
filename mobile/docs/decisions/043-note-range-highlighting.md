# 043 — Restore yellow source-note ranges alongside note icons

Date: 2026-11-03

The requested reader behavior is to show the referenced text highlighted and
retain the existing note icon. Restore ADR 015's note-range painting, superseding
the October 22 reference-only presentation documented in annotations.md.

Use each note's existing source-reference range in the shared annotation
renderer. Do not create a second highlight record or migrate saved notes.
Independent highlights keep their own lifetime; removing one must not hide the
note's range or icon. Existing transient focus precedence, gutter navigation,
range projection, Unicode locators and local-only persistence stay unchanged.

Regression coverage verifies both reader modes, both themes, source preservation,
marker navigation and independent-highlight removal. Original PDF coordinates,
cross-page selection and native-device acceptance remain outside this change.
