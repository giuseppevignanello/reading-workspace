# Development setup

The approved tier boundary is [free local mobile](features/local-first.md) versus [subscribed cloud/web](features/subscriptions.md). Accounts alone do not grant cloud access. [Migration](features/local-cloud-migration.md) documents UUID snapshots, exact files/passages, atomic acknowledgement, conflicts and limits. The [tier decision](decisions/003-local-free-cloud-subscription.md) supersedes earlier account-required/cache-only assumptions.


## Prerequisites

PHP 8.3+ with PDO PostgreSQL/SQLite, cURL, DOM, mbstring, and OpenSSL; Composer; Node compatible with Vite 8; Docker; Flutter stable. Dependencies are locked in Composer/npm/Dart lockfiles. This workspace was checked with Flutter 3.47.7 and Dart 3.13.5; use a version compatible with `apps/mobile/pubspec.yaml` and its locked packages.

## PostgreSQL

Copy `.env.example` to `.env` and generate independent random `POSTGRES_PASSWORD` and `APP_DB_PASSWORD` values. These are development secrets; do not commit them. Run:

```sh
docker compose up -d --wait
```

PostgreSQL binds only `127.0.0.1:54329`. The initialization script creates `reading_app` with `NOSUPERUSER NOBYPASSRLS`, separate from `reading_migrator`. Changing passwords in `.env` does not rotate an existing database volume's users. Rotate existing roles explicitly; do not delete a volume containing user data.

## Backend

```sh
cd backend
composer install
cp .env.example .env
php artisan key:generate
```

Set `DB_PORT=54329`, `DB_USERNAME=reading_app`, and `DB_PASSWORD` to the application password. Set `APP_URL=http://127.0.0.1:8000`. Copy `.env` to `.env.migration` and change only DB credentials to `reading_migrator` and `POSTGRES_PASSWORD`. Never use migration credentials for HTTP or queue runtime.

```sh
php artisan migrate --env=migration
php artisan serve --host=127.0.0.1 --port=8000
```

In another terminal:

```sh
cd backend
php artisan queue:work --tries=3 --timeout=60
```

Extraction requires the queue worker. Captures remain durably queued if it is stopped. The default database queue uses IDs in serialized jobs, not article content. Keep `QUEUE_CONNECTION=database`, not `sync`, for the save-before-extraction guarantee.

## Web

```sh
cd apps/web
npm ci
npm run dev -- --host 127.0.0.1
```

Open `http://127.0.0.1:5173`. Vite proxies `/api` and `/sanctum` to Laravel. The SPA uses HTTP-only session cookies and CSRF protection; it never stores access tokens in localStorage. `SANCTUM_STATEFUL_DOMAINS` must include the actual web host and port.

An optional local fixture can be created with `php scripts/create-demo.php` from the repository root. Development-only login: `reader@workspace.test` / `LocalReader2026!`. The welcome source is original fixture text, not a captured third-party article. Do not create this account in production.

## Mobile

```sh
cd apps/mobile
flutter pub get
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8000/api/v1
```

`10.0.2.2` routes to the host from the Android emulator. Use `http://127.0.0.1:8000/api/v1` for an iOS simulator. Physical devices require a reachable development endpoint and platform network configuration. Release builds enforce an HTTPS URL; do not distribute a cleartext/debug build.

Android sharing declares only `ACTION_SEND` for `text/plain`. Internet access is required; Android backups are disabled. Release signing is deliberately not configured with a debug key.

The mobile Android build compiles against Android API 37 to meet `receive_sharing_intent` 1.9.0 requirements, using Android Gradle Plugin 9.1.1 and Gradle 9.3.1. Install Android SDK Platform 37 in Android Studio's SDK Manager before the first build; Gradle can also fetch missing SDK components after accepting their licenses.

iOS has a ShareExtension target, text/web URL activation rules, app-group entitlements, URL scheme, embed phase, and Swift Package dependency. In Xcode, select your development team for Runner and ShareExtension, register `group.com.readingworkspace.mobile`, and provision both bundle identifiers. If changing the app identity, change the group, scheme, extension bundle, background identifier, and Dart registration together. Flutter generates the plugin Swift Package paths before native build. The extension reference is tied to the locked `receive_sharing_intent` version; update it when upgrading the package.

The installed environment has no Android SDK and no full Xcode. Native compilation, provisioning, simulator/device sharing, and OS background scheduling have not been verified here.

## AI and storage

AI is disabled by default. To enable a compatible provider, set `AI_ENABLED=true`, `AI_PROVIDER=openai-compatible`, `AI_BASE_URL` ending at its API root (for example an operator-selected `/v1` endpoint), `AI_API_KEY`, and `AI_MODEL`. Set `AI_POLICY_APPROVED=true` only after verifying provider retention/training terms. Users must also opt into AI in Settings. HTTPS is required outside local/test environments. No remote provider account is created by setup.

Local files use Laravel's private local disk and application encryption. S3 is available through `WORKSPACE_STORAGE_DISK=s3` and Laravel's AWS configuration. Production storage encryption and access restrictions must be configured on the storage service itself.

## Subscription development and provider setup

Apply migrations, then explicitly grant the demo account: `php artisan subscriptions:grant reader@workspace.test --days=30 --kind=trial` from `backend`. A grant is a local development entitlement and never charges anything. Remove/expire the grant to exercise the web subscription screen. Do not grant automatically during demo creation or signup.

Live Stripe/RevenueCat secrets, products, webhooks, public mobile SDK keys and sandbox acceptance are documented in [subscriptions](features/subscriptions.md). Free mobile builds can start without API configuration; premium release transport requires HTTPS. Native SDK dependencies are bundled/locked, but Android SDK/full Xcode remain prerequisites for native build acceptance.

## Visual note editor dependencies

The visual editor uses locked Tiptap/ProseMirror packages on web and Flutter Quill plus its native bridge on mobile. Run `npm ci` / `flutter pub get` after pulling the changes and rebuild/reinstall native apps; hot reload alone cannot install a native plugin. No cloud credentials or subscription are needed for local mobile editing. Widget tests and analyzer do not establish native plugin/device acceptance.
