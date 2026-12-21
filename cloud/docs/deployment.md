# Deployment and recovery

Deploy this directory independently. Serve the built React application and `/api` on the same HTTPS origin; route API requests to supervised Uvicorn processes. Run `python -m workspace.worker` separately. Install pinned dependencies; set `APP_ENV=production`, `SESSION_SECURE_COOKIE=true`, an HTTPS `WEB_URL`, restricted PostgreSQL runtime credentials and a stable `STORAGE_KEY`. Startup rejects insecure production configuration. Disable Uvicorn access logs (`--no-access-log`) or supply a content-free ingress logger; default query-string logs expose search terms. Do not log request bodies, tokens, source URLs, private documents or provider response bodies.

Serve the React entry point for direct browser visits to `/premium`. Production manual grants require an explicit `--production` flag. For encrypted EC2/EBS hosting, private RDS, HTTPS routing and in-place Android/iOS rollout, follow the [AWS runbook](aws-premium-rollout.md).

Back up database, original ciphertext and encryption keys separately before every schema/data transfer. Apply Alembic migrations with the separate migration identity. `rw_*` tables are additive; previous tables are retained. Restart API/workers, then verify health, cookie/CSRF, owner/subscription denial, upload/download integrity, job processing and full snapshot acknowledgement. Never assume old sessions or integer IDs are compatible after transfer. Use the documented dry-run importer before a rehearsed cutover.

Encrypt database volumes, backups, storage and transport; keep keys out of source control. Run periodic isolated restore drills, checking sources, annotations, exact original hashes and tenant isolation using restricted runtime credentials. Do not claim an RPO/RTO without measurement. Fernet protects file ciphertext at application storage, while authorized server processes handle readable content. This is not end-to-end encryption.

Worker network egress must deny internal/metadata/private networks in addition to application SSRF checks. Apply process/container resource limits to hostile PDF/ZIP parsing. Durable jobs contain IDs only, use locked transactions and up to three attempts. Crashes roll back uncommitted work, allowing retry. Scale workers separately. There is no in-process fire-and-forget queue.

Keep tombstones and explicit recovery exports. Source soft deletion hides normal source access while preserving encrypted originals for recovery; account deletion removes content and referenced private objects after commit. Backups follow the operator's declared retention. Cloud retention is 90 days after effective subscription expiry; automatic destructive scheduling remains absent. Review notices, eligibility, backup retention and an isolated purge rehearsal before deleting retained content. Mobile files are outside every server operation.

Live Stripe checkout/portal/webhooks, remote AI calls and deployment PostgreSQL roles still require environment acceptance. No payment, provider setup or mobile store acceptance is implied by source or mock tests.

Retention dry-run: `python -m workspace.cli purge`. Review notices/backups and the listed owners before explicitly using `--execute`; it rechecks active access under owner locks and deletes private ciphertext only after the database content deletion commits. No automatic scheduler is installed.
