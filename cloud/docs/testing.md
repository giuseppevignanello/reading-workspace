# Validation

From the cloud repository root:

```sh
cd backend
.venv/bin/pytest
.venv/bin/ruff check workspace tests alembic
cd ../web
npm test
npm run build
npm run lint
```

The Python suite uses disposable databases/private directories, mock providers and exact-byte source fixtures. It checks authentication, CSRF, subscription/owner denial, encrypted originals, queue behavior, Unicode locators, optimistic versions, shared notes/drafts, idempotent operations, complete snapshot/hash/file acknowledgement, rollback, tombstones, read-only previous-data import and source preservation. SQLite is a development/test backend, not evidence of PostgreSQL RLS.

Alembic upgrade was also applied to a disposable SQLite database. PostgreSQL integration requires a disposable configured test service and restricted NOSUPERUSER/NOBYPASSRLS credentials. Docker's daemon was unavailable during this rewrite, so no PostgreSQL migration/RLS acceptance is claimed for it. Do not reuse production data or run destructive purge as verification.

Web tests exercise subscription gating, capture/reader/note behavior, account switching and editor fixtures. The formatting fixture now resides inside this project; tests/build require no mobile/shared parent directory. Production bundling retains the existing large-chunk advisory.

The mobile project has its own `flutter analyze`/`flutter test`, local fixture and preservation/no-transport regressions. It requires no cloud checkout. Native signed builds, microphone/voice engines, sharing, background scheduling and real OS egress remain separate device acceptance. Live Stripe/provider configuration, storage/backup/key custody, PostgreSQL runtime grants, and actual production data cutover remain operational acceptance gates.

Older dated test counts elsewhere describe historical implementation work and do not establish acceptance of this rewrite. Current counts are recorded in status.md after verification.

Verified counts on 2026-10-23: Python 43 tests, web 50 tests; the independent mobile suite passed 178 tests. Python lint, web build/lint and Flutter analyzer passed.

Live localhost smoke verification passed through the web proxy and Python API: CSRF, registration, inactive-subscription denial, explicit development grant, upload, a separate Python worker, exact original download and logout. All records/files were in a disposable fixture database/storage directory; no existing account or content was modified.

The backend source, Alembic files and tests were copied to a temporary directory with no parent project files; the schema upgrade and all 43 tests passed there using the installed dependency environment.

Verification on 2026-10-30 for external-source notebooks: all 46 Python tests and 53 web tests passed, including new subscription/CSRF/ownership and mixed-source preservation regressions. Python Ruff, web lint and production build passed. The existing web large-chunk advisory and Starlette test-client deprecation remain. A disposable localhost browser fixture verified bibliographic creation, located note save and create-and-attach, with desktop and 390px dark-theme screenshots in `docs/screenshots/`. The independently verified mobile suite passed 240 tests with clean Flutter analysis; see its own documentation. No production database or signed-device acceptance is implied.
