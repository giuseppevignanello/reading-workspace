# Reading Workspace

A P0 implementation of the capture → read → annotate → organize → retrieve → understand workflow.

- `backend/`: Laravel 13 API, PostgreSQL migrations, queues, authorization, extraction, search, AI orchestration.
- `apps/web/`: React 19 + TypeScript responsive web application.
- `apps/mobile/`: Flutter Android/iOS client with SQLite, local FTS, durable outbox, native share-target configuration, and PDF viewing.
- `docs/`: product behavior, API contracts, architectural decisions, setup, operations, testing, and release acceptance.

Start with [setup](docs/setup.md), then the [documentation index](docs/README.md). Read [implementation status](docs/status.md) before treating the application as a release candidate. Generated dependencies, local credentials, and the workspace-local SDK are ignored.

The approved privacy architecture uses server-side processing and encrypted storage with strict tenant isolation. It does not claim zero-access or end-to-end encryption. See [the decision](docs/decisions/001-privacy-architecture.md).

## Verification

```sh
cd backend
php artisan test
cd ../apps/web
npm ci
npm run build
npm run lint
npm test
cd ../mobile
flutter pub get
flutter analyze
flutter test
```

With the local PostgreSQL service running and the runtime `.env` configured, run `php scripts/verify-postgres.php` from the repository root. Native builds require platform SDKs; source analysis and tests do not prove Android/iOS acceptance.
