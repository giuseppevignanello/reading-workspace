# Privacy, export, deletion, and metrics

## User behavior

Private content is isolated by account; export returns readable JSON with source relationships. Original files are separately downloadable. Account deletion removes database records, sessions/tokens, and stored files. Users opt into AI.

## Contracts and implementation

Approved server-side privacy architecture; RLS runtime role, tenant context, encrypted originals, private/no-store responses, content-free aggregate usage counters with monthly HMAC pseudonyms. Metrics have event counts, not URLs/titles/text/notes/chats. AI token usage stays in private user counters.

Detailed payloads and errors: [API reference](../api.md). Shared decisions: [architecture](../architecture.md).

## Validation

Cross-user API tests, encrypted-file ownership tests, export/deletion tests, PostgreSQL missing-context/read/write checks.

## Limitations and future changes

Production TLS, volume/object/backup encryption, key management, access audit, provider agreements, and retention are operator responsibilities. Backup deletion follows retention rather than instant selective purging. Telemetry event coverage is an initial subset; no analytics SDK or administrator content browser exists. Paid billing is not enabled.

When extending this feature, preserve ownership, source provenance, and durable retry/conflict behavior; update this document and the relevant tests with the new contract.
