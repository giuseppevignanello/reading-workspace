# Decision 022 — Python cloud and standalone mobile

Approved by the project owner on 2026-10-23. Supersedes framework choices and automatic mobile upgrade/sync behavior in previous decisions and product specifications.

## Decision

Two independently movable repository roots: `cloud/` owns FastAPI/SQLAlchemy/Alembic, Python worker, web, infrastructure and cloud documentation; `mobile/` owns Flutter/SQLite, native bridges, local fixtures and mobile documentation. No cross-project path/package/build dependencies. Both keep their own copy of the portable-note fixture. The future integration boundary is `/api/v1` HTTP with stable UUIDs, exact source hashes and Unicode code-point locators.

Cloud keeps session cookies/CSRF, owner authorization and separate active subscriptions for every content/search/extraction/sync/migration/AI route. PostgreSQL adds forced tenant RLS to private content tables; user identities and hashed-session lookups remain outside content RLS. Queue rows contain owner/document IDs only. SQLite is a development/test fallback. Python database jobs persist in the capture transaction and use row locks/retry backoff; worker crashes roll back the job transaction. AI is optional, consented, policy gated and metered before provider invocation. Stripe remains configured independently of mobile; native billing is deferred.

Mobile is standalone in every build. Transport rejects unconditionally; old entitlements cannot enable it. Startup reopens existing active/account SQLite paths locally and cancels background jobs. Keep bundle/package/app-group identities, account bindings, originals, annotations, tombstones, checkpoints, outbox and immutable/recovery snapshots. Remove upgrade/login/store-management/account-deletion UI and the native purchase dependency. Future HTTP integration is explicit implementation work, not an environment switch.

## Data preservation and cutover

Add `rw_*` tables without altering or dropping prior tables. Never migrate a live database implicitly at API startup. `import-legacy` reads source tables in a read-only connection, validates/decrypts every original before target writes, and defaults to a dry run. Execution requires an empty target and copies all domain entities/relationships, source metadata, tombstones and subscription periods atomically. Original ciphertext and source database remain untouched. Original staging snapshots and their binaries are retained as encrypted recovery objects; old in-progress protocol sessions are not resumed automatically. Sessions must be reissued, and old cloud integer IDs receive explicit mappings. Pending mobile work stays local.

Original files use a new separately configured Fernet encryption key. Previous AES envelope support exists only in the Python importer. Production storage/backup/TLS encryption and key custody remain operator responsibilities. No end-to-end or zero-operator-access claim.

## Consequences and limitations

Original cloud schema and API are not drop-in database-compatible. Back up, rehearse import, verify counts/hashes/relations, export recovery archives, then cut over clients. Do not delete prior databases/storage/keys during this change. A new schema and dependency lock need separate deployment review. Search currently uses an owner-scoped bounded response with a simple text baseline; indexing/scaling and large exports need operational acceptance. Live payment/provider, PostgreSQL runtime enforcement and native-device evidence must be reported separately from SQLite/unit tests.

Source deletions retain encrypted originals as tombstone recovery until account/retention deletion; ordinary source routes hide deleted items. This deliberately preserves rollback during the rewrite and must be reflected in retention disclosures. Automatic purges are not installed. Old historical validation sections describe the earlier implementation; current evidence is recorded in `docs/testing.md` and `docs/status.md`.
