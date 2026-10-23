# Development setup

See [independent cloud setup](../README.md) for Python/Node installation and commands. No Flutter checkout or mobile SDK is required. Python dependencies are fully pinned in `backend/requirements.txt`; web dependencies use npm's lockfile.

Default SQLite development creates `backend/workspace.db` only after `alembic upgrade head`. API startup never mutates a database. Set a generated `STORAGE_KEY` before file uploads; keep it stable and back it up separately. No credentials are supplied. Configuration loads `backend/.env` independently of the current shell working directory.

For PostgreSQL, copy the cloud `.env.example` and configure two independent random passwords; `docker compose up -d --wait postgres` starts a loopback database on 54329. Initialization creates restricted `reading_app` and separate `reading_migrator`. Do not remove a database volume to reset credentials. The Compose project name retains the previous database volume prefix.

From `backend/`, set `DATABASE_URL=postgresql+psycopg://reading_migrator:ENCODED_PASSWORD@127.0.0.1:54329/reading_workspace` only for `alembic upgrade head`. Runtime `DATABASE_URL` uses `reading_app`. Percent-encode credentials in URLs. Never run API/worker with the migration identity. Existing production data requires the explicit [transfer workflow](features/local-cloud-migration.md), backups and a rehearsal.

API: `uvicorn workspace.app:app --host 127.0.0.1 --port 8000 --no-access-log`. Worker: `python -m workspace.worker`. Web: `npm ci && npm run dev -- --host 127.0.0.1` from `web/`. Open 127.0.0.1:5173 consistently with `WEB_URL`; first-party cookies and the `/api` proxy require the same origin. Register and explicitly grant local development access using `python -m workspace.cli grant EMAIL --days 30`.

Stripe/AI secrets remain server-side. Live billing requires configured product/price, portal, webhook secret and verified delivery. AI requires enabled configuration, policy approval, HTTPS provider endpoint, model/key and per-user consent. Mobile purchase and account integration are deferred. Native mobile runs independently according to its own repository README.
