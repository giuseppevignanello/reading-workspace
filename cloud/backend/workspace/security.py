import hashlib
import hmac
import secrets
from datetime import UTC, datetime

from fastapi import HTTPException
from sqlalchemy.dialects.postgresql import insert as pg_insert
from sqlalchemy.dialects.sqlite import insert as sqlite_insert

from .db import RateBucket, SessionToken, User, tenant


def fail(status, message, **extra):
    raise HTTPException(status, {"message": message, **extra})


def digest(value):
    return hashlib.sha256(value.encode()).hexdigest()


def password_hash(value):
    salt = secrets.token_bytes(16)
    hashed = hashlib.scrypt(value.encode(), salt=salt, n=16384, r=8, p=1)
    return "scrypt$" + salt.hex() + "$" + hashed.hex()


def password_ok(value, encoded):
    if encoded.startswith(("$2y$", "$2b$", "$2a$")):
        import bcrypt

        try:
            return bcrypt.checkpw(value.encode(), encoded.replace("$2y$", "$2b$", 1).encode())
        except ValueError:
            return False
    try:
        _, salt, hashed = encoded.split("$")
        result = hashlib.scrypt(value.encode(), salt=bytes.fromhex(salt), n=16384, r=8, p=1)
        return hmac.compare_digest(result.hex(), hashed)
    except (ValueError, TypeError):
        return False


def timestamp(value):
    try:
        result = datetime.fromisoformat(value)
        if result.tzinfo is None:
            result = result.replace(tzinfo=UTC)
        return result.astimezone(UTC)
    except (ValueError, TypeError, AttributeError):
        fail(422, "Invalid timestamp.")


def rate(db, key, limit, window=60):
    import time

    bucket = key if window is None else f"{key}:{int(time.time()) // window}"
    insert = pg_insert if db.bind.dialect.name == "postgresql" else sqlite_insert
    statement = insert(RateBucket).values(key=bucket, count=1)
    statement = statement.on_conflict_do_update(
        index_elements=["key"], set_={"count": RateBucket.count + 1}
    ).returning(RateBucket.count)
    count = db.execute(statement).scalar_one()
    if count > limit:
        # Commit attempts even if the surrounding request fails.
        db.commit()
        fail(429, "Too many requests. Try again later.")


def authenticate(request, db):
    raw = request.cookies.get("rw_session", "")
    # Bearer reserved for future API consumers; current mobile has no transport.
    bearer = request.headers.get("authorization", "").startswith("Bearer ")
    if bearer:
        raw = request.headers["authorization"][7:]
    session = db.get(SessionToken, digest(raw))
    if not session or timestamp(session.expires_at) <= datetime.now(UTC):
        fail(401, "Unauthenticated.")
    if not bearer and request.method not in {"GET", "HEAD", "OPTIONS"}:
        sent = request.headers.get("x-xsrf-token", "")
        if not sent or not hmac.compare_digest(session.csrf, sent):
            fail(419, "Invalid CSRF token.")
    user = db.get(User, session.user_id)
    if not user:
        fail(401, "Unauthenticated.")
    tenant(db, user.id)
    return user
