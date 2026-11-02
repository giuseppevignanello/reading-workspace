# Transient search navigation — 2026-11-02

Status: accepted.

Search references need to reveal the text they refer to without creating saved
annotations or changing source content. Pass the query and optional existing
source locator as ephemeral reader navigation state, ahead of a saved reading
position. Match against displayed/extracted text, retaining the original source
mapping and code-point locator contract. Prefer a literal phrase; library token
search may fall back to a literal query token. A note-only hit can reveal its
valid quoted source range. Never fabricate source offsets for metadata-only hits.

Render the search mark with the reader's existing annotation layer; clearing or
leaving the search restores saved highlights. Navigation state is not an API
payload, database field or saved annotation. Existing local/cloud authorization
boundaries and independently buildable project directories are unchanged.

Consequences: no schema migration, re-extraction or content rewrite is needed.
Original PDF graphics and unsupported textual matches need no invented marks.
Native/browser acceptance remains distinct from automated regression evidence.
