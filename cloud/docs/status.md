# Current implementation — 2026-10-23

The Python/independent-project decision 022 supersedes the original backend stack and mobile upgrade/sync activation. `cloud/` and `mobile/` are separate build roots with no parent fixture/package/runtime dependency.

Cloud now uses FastAPI, SQLAlchemy, Alembic, encrypted originals and a durable Python worker; React keeps `/api/v1` domain response shapes with the new framework-independent CSRF route. Auth, subscription/owner gates, capture/files, annotations/shared notes, organization/search, sync, immutable full-snapshot staging/acknowledgement, export/deletion, optional billing/AI and explicit previous-data import are implemented in Python. New tables are additive; prior databases, ciphertext and keys are not removed.

Mobile is standalone in all builds: old sessions restore locally, backend transport rejects unconditionally, background tasks are canceled/no-op, and cloud/account/purchase actions are absent. Existing package/bundle/database identities, originals, annotations, source locators, UUIDs and recovery state remain. Future integration requires an explicit API client and full acknowledgement before sync.

Verified during the rewrite: web 50 tests, production build and lint; mobile 178 tests and clean analyzer; Python 43 domain/API/provider/import/retention tests and disposable SQLite Alembic upgrade. No PostgreSQL acceptance is claimed: Docker daemon was unavailable. Existing web large-bundle warning remains.

Pending acceptance: production PostgreSQL RLS/runtime grants and data-import rehearsal; live billing/provider delivery and configured AI; TLS/storage/backup/key management; signed native/device speech/share/network tests. Native mobile cloud integration, automatic merging of old caches, ZIP restore UI, unlimited streaming snapshots/exports and automatic destructive retention scheduling remain deferred. See feature documents for limits. Historical test counts/screenshots in older notes describe those dated versions.

Live localhost smoke verification passed through the web proxy and Python API: CSRF, registration, inactive-subscription denial, explicit development grant, upload, a separate Python worker, exact original download and logout. All records/files were in a disposable fixture database/storage directory; no existing account or content was modified.
