# Implementation status

Last updated: 2026-10-14. Scope: approved P0 source implementation; not yet a verified native release candidate.

## Implemented

Laravel API and PostgreSQL migrations; cookie/mobile token authentication; tenant isolation with RLS; URL capture and background extraction with fetch protections; private encrypted PDF/TXT uploads; inbox/library/reader; source-linked notes/highlights; collections/tags; basic search; versioned progress and paginated sync; Flutter SQLite/FTS/outbox/cached PDF; Android share filter and iOS share target; configurable gated AI with verifiable quote citations and usage limits; JSON export/account deletion; initial aggregate metrics; setup/API/feature/operations documentation.

## Verification evidence

- Backend suite: 33 tests, 144 assertions, passed.
- PostgreSQL migrations applied and runtime-role RLS/full-text verification passed.
- Mobile repository suite: eight real SQLite tests passed; Flutter analyzer reports no issues.
- Web TypeScript/Vite build passed; five behavior tests and lint passed.
- Browser: local sign-in, queued URL capture, retained failed capture, live IANA extraction, on-demand reader loading, source-linked note/highlight creation, and 50% progress persistence verified. Desktop (1280×900) and mobile (390×844) reader layouts checked; mobile content width stayed within the viewport. Screenshots are saved in `docs/screenshots/`.

Total automated tests passed: **46** (33 backend, 5 web, 8 mobile). No native binary or live provider acceptance is implied.

## Outstanding acceptance and bounded implementation gaps

Android SDK is absent. Full Xcode is absent. Native compilation, provisioning, device sharing, OS background execution, and native PDF visual checks remain unverified. Install/provision those toolchains and perform the native checklist before claiming the working mobile deliverable is accepted.

AI is intentionally disabled until a provider is configured and its policy approved; provider requests/citations are tested with mocked responses. Production encryption/access audits/backup retention must be configured and verified by deployment operators.

EPUB/OCR/advanced PDF coordinates, featured images, web offline support, richer conversation history, annotation pagination/queued large exports, paid billing, and P1/P2 improvements are not implemented. The source accurately exposes unavailable processing/provider states. Public launch requires the product owner to approve or close relevant gaps rather than hiding them.
