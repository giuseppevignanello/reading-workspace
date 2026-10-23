# Cloud project

This directory is independently buildable. Read README.md and docs/README.md plus relevant feature documents before changes. Backend: Python 3.12+, FastAPI, SQLAlchemy, Alembic. Web: React/TypeScript. No dependency on a mobile checkout.

Preserve /api/v1 response shapes, code-point source locators, ownership and subscription gates. Registration never grants cloud access. Test domain/authorization, queue durability, immutable snapshot hashes and complete atomic acknowledgement. Use separate PostgreSQL migration/runtime credentials and tenant RLS. Never mutate previous databases during import or discard source originals. Update feature docs and architectural decisions. Keep secrets/generated dependencies out of version control.
