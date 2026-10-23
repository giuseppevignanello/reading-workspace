.PHONY: test api worker web
PYTHON ?= backend/.venv/bin/python

test:
	cd backend && .venv/bin/pytest && .venv/bin/ruff check workspace tests alembic
	cd web && npm test && npm run build && npm run lint

api:
	cd backend && .venv/bin/uvicorn workspace.app:app --host 127.0.0.1 --port 8000 --no-access-log

worker:
	cd backend && .venv/bin/python -m workspace.worker

web:
	cd web && npm run dev -- --host 127.0.0.1
