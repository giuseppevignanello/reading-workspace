# Quolivra Web

Logo and favicon source and regeneration: [app icon](../docs/features/app-icon.md).

React/TypeScript client for the Python cloud API. Run `npm ci`, then `npm run dev -- --host 127.0.0.1` from this directory. Vite proxies `/api` to 127.0.0.1:8000; see [cloud setup](../README.md) for the independent Python service.

`npm test`, `npm run build`, `npm run lint` all run without a mobile/shared parent checkout. Portable-note fixtures are local to `test/fixtures`. Web content requires an authenticated account with a separate active subscription. Cookie sessions and CSRF use `/api/v1/auth/csrf`; no client-side secret or persistent access token is stored.

Production serves the build and API under one HTTPS origin. The default large-bundle advisory is a performance limitation, not a failed build.

`/premium` is the public preview landing and links to web registration and sign-in. Serve the SPA entry point for direct requests to `/premium`. With checkout disabled, an inactive account can check its entitlement again after an operator grants access.
