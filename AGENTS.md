# Quolivra

Two independently movable projects: `cloud/` (Python FastAPI/SQLAlchemy/Alembic backend, React/TypeScript web) and `mobile/` (Flutter/SQLite standalone app). No build may depend on paths outside its project directory. Future cross-project integration uses versioned HTTP API contracts only.

Free mobile must remain anonymous/local with no backend, AI, billing or telemetry calls, including restored sessions and background tasks. Explicitly connected Premium workspaces may use the versioned cloud sync API in the foreground. Web and all cloud content routes require a separate active subscription. Preserve every local source, original file and annotation. Sync may activate only after complete acknowledgement. Legacy sessions and background jobs never authorize transport.

Read the project's README and relevant `docs/features/*.md` before feature edits. Update behavior, API/data contracts, implementation notes, validation and limitations with each change; record architectural choices in `docs/decisions/`. Keep Unicode code-point locators and stable UUID contracts aligned. Test domain and authorization behavior. Never claim unverified platform acceptance or zero-access encryption. Keep secrets, local databases, ciphertext and generated dependencies out of version control.
