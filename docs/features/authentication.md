# Authentication and accounts

## User behavior

Free mobile needs no account. Cloud users register, sign in, sign out, update their name/locale and AI consent, and delete the account after re-entering the current password and verifying renewal cancellation for a live external subscription. An account never grants premium access by itself; see [subscriptions](subscriptions.md). Web clears cached content on account changes and ignores stale reader requests; cookies are HTTP-only; mobile bearer tokens are stored in platform secure storage.

## Contracts and implementation

`AuthController`, Sanctum, `User`, tenant middleware; login/registration throttle; mobile tokens expire after 30 days. Passwords use Laravel hashing and are never serialized.

Detailed payloads and errors: [API reference](../api.md). Shared decisions: [architecture](../architecture.md).

## Validation

Backend registration, invalid login, unauthenticated access, ownership tests; web failed-login/account-switch isolation tests and local browser sign-in.

## Limitations and future changes

Password reset/email verification and production mail setup are not implemented. Expired mobile tokens require sign-in again; pending local edits and originals are kept in the account-bound cache. Login/registration responses include entitlement state.

When extending this feature, preserve ownership, source provenance, and durable retry/conflict behavior; update this document and the relevant tests with the new contract.
