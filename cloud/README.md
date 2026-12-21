# Quolivra Cloud

Independent Python backend and React/TypeScript web project. This directory can be a repository root. The optional Premium mobile integration uses the versioned HTTP API and the cloud build has no dependency on the mobile checkout.

Python 3.12+ and Node compatible with Vite 8 are required. From this directory:

```sh
cd backend
python3.12 -m venv .venv
. .venv/bin/activate
pip install -r requirements.txt
cp .env.example .env
python -m workspace.cli key
```

Put the generated key in `STORAGE_KEY` in `.env`, then run:

```sh
alembic upgrade head
uvicorn workspace.app:app --host 127.0.0.1 --port 8000 --no-access-log
```

In another terminal, activate the same environment and run `python -m workspace.worker` from `backend/`. Extraction is durably queued until a worker runs.

From `web/`, run `npm ci` and `npm run dev -- --host 127.0.0.1`. Open `http://127.0.0.1:5173`. Vite proxies `/api` to the Python server. Production also uses one origin and secure HTTP-only session cookies with CSRF protection. AI and paid billing remain disabled until configured.

Open `http://127.0.0.1:5173/premium` and create a web account. From `backend/` with the same environment and database as the API, grant 30 days of Premium to that account:

```sh
python -m workspace.cli grant reader@example.com --kind promotional --days 30
```

In the browser select **Check subscription / resume**. Signup alone grants no cloud access. The production grant takes an explicit `--production` flag and uses the configured production database. See [subscriptions](docs/features/subscriptions.md) and [AWS and store rollout](docs/aws-premium-rollout.md).

Validation, all from inside this directory:

```sh
cd backend
.venv/bin/pytest
.venv/bin/ruff check workspace tests
cd ../web
npm test
npm run build
npm run lint
```

[API contract](docs/api.md), [architecture](docs/architecture.md), [deployment](docs/deployment.md), [existing data transfer](docs/features/local-cloud-migration.md), [decision](docs/decisions/022-python-and-independent-projects.md).

Do not point the new service at existing data and assume conversion occurred. The new `rw_*` tables coexist with previous tables. Existing database files, private storage and configuration remain untouched. The explicit dry-run importer requires the previous database, storage directory and encryption key, then an empty target for execution. Sessions are reissued after migration. Back up and rehearse before a production cutover.

Paper books and other works without uploaded files can be added through **Source without a file**. Their source notebook saves formatted notes with optional page/chapter references and combines them with imported-source notes in writing documents. Access remains authenticated and subscribed. See [external sources](docs/features/external-sources.md).
