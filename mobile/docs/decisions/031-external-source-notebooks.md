# 031 — Bibliographic sources without original files

Date: 2026-10-30

Represent a paper book or other unimported work as a first-class local document with `type: external` and `has_file: false`. Use the same derived source notebook and canonical note/attachment identities as imported works. Do not create placeholder TXT bytes, quotations, extracted passages or character locators to enable note-taking: those values would incorrectly imply verified source text and complicate preservation.

External note provenance is a snapshot with `kind: external`, the source’s stable UUID, title, author, citation and an optional human-entered `location`. Manual locations have no relationship to Unicode offsets. Existing passage-backed notes keep verified quotations, source hashes and exclusive code-point bounds. The generic JSON records and backup format preserve both variants without a SQLite schema change. Attaching uses existing shared note UUIDs and immutable historical fallback snapshots, allowing mixed-source documents without duplicating canonical notes.

This extends ADR 004’s passage-only creation workflow for mobile. Cloud integration remains disabled; a future HTTP snapshot contract must explicitly support external documents/references before synchronization can be implemented (the independent cloud API now supports direct creation), with complete acknowledgement as before. No current cloud API type is silently reinterpreted. Bibliographic editing, attaching original files later and automatic citation formatting are deferred.
