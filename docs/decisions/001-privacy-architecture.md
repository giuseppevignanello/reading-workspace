# Privacy architecture

Status: approved by the product owner on 2026-10-14.

P0 uses server-side processing with transport encryption, encrypted storage, strict ownership checks, PostgreSQL row-level security, and no administrator content-viewing interface. This replaces the original section 12.6 zero-access claim. The service is **not end-to-end encrypted**: authorized extraction, search, and AI processes can read content. Infrastructure owners with sufficient privileges can also access it; RLS is not protection against a database superuser.

Production requires TLS, encrypted database volumes/backups and object storage, managed keys outside the database, least-privilege runtime roles, audited exceptional access, and content-free logs. Local development is not a substitute for those infrastructure controls.

AI is disabled by default. Enabling a remote provider requires explicit user consent and operator confirmation that provider retention and training terms satisfy the product policy. This cannot be guaranteed by a client configuration flag alone.

Searchable text remains available to the database for full-text indexing, protected by infrastructure encryption and tenant controls. Encryption of individual searchable fields would require a different search design.

Future end-to-end encryption is a separate architectural project, including key recovery, client-side indexing, extraction, and user-authorized AI disclosure; it must not be described as a simple switch.
