# Authentication and accounts

## User behavior

Web supports registration/login/logout, name/locale/AI-consent updates and password-confirmed account deletion. Registration grants no cloud subscription. Export and subscription recovery remain available when cloud access expires. Mobile is an independent local application and exposes no account flow.

## API/data contracts and implementation

`POST /auth/register` and `/auth/login` preserve existing payloads and user/entitlement JSON; web obtains `/api/v1/auth/csrf` and sends `X-XSRF-TOKEN`. An opaque HTTP-only `rw_session` cookie identifies a hashed, expiring database session. SameSite=Lax and secure cookies apply; production requires HTTPS. Unsafe session requests verify the server-bound CSRF token. Login/register check the configured first-party Origin and double-submit token. Future API consumers may explicitly request a bearer session; current mobile transport cannot do so. Passwords use salted scrypt, minimum 12 characters with letters/numbers; legacy bcrypt hashes remain verifiable after import. Session lifetime is 30 days. Profile serialization never includes password/session hashes.

`GET|PATCH|DELETE /me` and `POST /auth/logout` retain owner semantics. Account deletion requires the current password and verified renewal cancellation for live external subscriptions. It removes cloud content/sessions/private objects and leaves device storage outside its scope. Implementation: `workspace/app.py`, `security.py`, `db.py`.

## Validation and limitations

Python API tests exercise unauthenticated/inactive/foreign denial, CSRF rejection, session/logout, password policy, ownership and cancellation safeguards. Web account-isolation regressions remain applicable. Password reset/email verification, production mail and signed native/device acceptance remain unimplemented. All sessions must be reissued after transfer from the previous backend. Importing old hashes does not preserve old tokens.
