# Authentication and accounts

## User behavior

Web supports registration/login/logout, name/locale/AI-consent updates and password-confirmed account deletion. The public Premium landing can open web registration directly with `/?auth=register`. Registration grants no cloud subscription. Export and subscription recovery remain available when cloud access expires. Configured mobile builds can sign in to an existing account to start Premium sync. Mobile stays anonymous by default and stores the bearer token only in memory.

## API/data contracts and implementation

`POST /auth/register` and `/auth/login` preserve existing payloads and user/entitlement JSON. Web obtains `/api/v1/auth/csrf` and sends `X-XSRF-TOKEN`. An opaque HTTP-only `rw_session` cookie identifies a hashed, expiring database session. SameSite=Lax and secure cookies apply; production requires HTTPS. Unsafe cookie-session requests verify the server-bound CSRF token. The native client logs in with `client: mobile` over the configured HTTPS origin and uses the returned bearer credential for versioned sync. Each content route checks subscription server-side. Passwords use salted scrypt, minimum 12 characters with letters/numbers; legacy bcrypt hashes remain verifiable after import. Server session lifetime is 30 days. Profile serialization never includes password/session hashes.

`GET|PATCH|DELETE /me` and `POST /auth/logout` retain owner semantics. Account deletion requires the current password and verified renewal cancellation for live external subscriptions. It removes cloud content/sessions/private objects and leaves device storage outside its scope. Implementation: `workspace/app.py`, `security.py`, `db.py`.

## Validation and limitations

Python API tests exercise unauthenticated/inactive/foreign denial, CSRF rejection, session/logout, password policy, ownership and cancellation safeguards. Web account-isolation regressions remain applicable. Password reset/email verification, production mail and signed native/device acceptance remain unimplemented. All sessions must be reissued after transfer from the previous backend. Importing old hashes does not preserve old tokens.
