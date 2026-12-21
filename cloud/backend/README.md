# Python cloud API and worker

FastAPI, SQLAlchemy, Alembic and durable database jobs. See [project setup](../README.md). Run all commands from this directory after activating its virtual environment.

- API: `uvicorn workspace.app:app --host 127.0.0.1 --port 8000 --no-access-log`
- Schema: `alembic upgrade head`
- Worker: `python -m workspace.worker` (`--once` processes at most one job)
- Tests: `pytest`
- Key: `python -m workspace.cli key`
- Local Premium grant after web signup: `python -m workspace.cli grant EMAIL --kind promotional --days 30`
- Data import: `python -m workspace.cli import-legacy --originals /ABSOLUTE/PRIVATE/STORAGE` (dry run; opt into `--execute` after backup/rehearsal)

The importer reads `LEGACY_DATABASE_URL` and `LEGACY_STORAGE_KEY` from the environment. Never commit these. It validates every original before database writes, copies records and relationships atomically, preserves old content/staging in encrypted recovery archives, and leaves the previous database and originals unchanged. An occupied target is rejected. Reset sessions and review the returned new identity mappings before connecting other clients.

No automatic destructive retention job is installed. PostgreSQL uses a separate migration identity and a restricted runtime identity. SQLite is the local development/test fallback.
