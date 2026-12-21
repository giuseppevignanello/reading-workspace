import copy
import hashlib
import json
import math
import secrets
from contextlib import contextmanager
from datetime import UTC, datetime, timedelta

from fastapi import FastAPI, HTTPException, Request, Response
from fastapi.exceptions import RequestValidationError
from fastapi.responses import JSONResponse
from sqlalchemy import delete, select
from sqlalchemy.exc import IntegrityError

from . import billing, migration, schemas
from . import domain as d
from .config import Settings
from .db import (
    Batch,
    Blob,
    Entity,
    Identity,
    Job,
    Operation,
    SessionToken,
    Subscription,
    User,
    database,
    lock_user,
    now,
    tenant,
)
from .security import authenticate, digest, fail, password_hash, password_ok, rate, timestamp
from .storage import get_blob, put_blob


@contextmanager
def transaction(factory):
    with factory() as db:
        try:
            yield db
            db.commit()
        except BaseException:
            db.rollback()
            raise


PREFIX = "/api/v1"
MAX_MIGRATION_FILE = 100 * 1024 * 1024


def create_app(settings=None):
    settings = settings or Settings()
    settings.validate()
    engine, factory = database(settings.database_url)
    app = FastAPI(title="Quolivra Cloud", version="1.0.0")
    app.state.settings, app.state.engine, app.state.factory = settings, engine, factory

    @app.exception_handler(HTTPException)
    async def http_error(request, error):
        return JSONResponse(
            error.detail if isinstance(error.detail, dict) else {"message": error.detail},
            status_code=error.status_code,
        )

    @app.exception_handler(RequestValidationError)
    async def validation_error(request, error):
        return JSONResponse(
            {
                "message": "Invalid input.",
                "errors": {"request": [e["msg"] for e in error.errors()]},
            },
            status_code=422,
        )

    @app.exception_handler(json.JSONDecodeError)
    async def malformed_json(request, error):
        return JSONResponse({"message": "Invalid JSON."}, status_code=422)

    @app.exception_handler(IntegrityError)
    async def integrity_error(request, error):
        return JSONResponse(
            {"message": "This value or identity is already in use."}, status_code=409
        )

    @app.middleware("http")
    async def private_response(request, call_next):
        # Fail before body parsing at a bounded request size, including chunked requests.
        maximum = (
            MAX_MIGRATION_FILE + 1024 * 1024
            if request.url.path.startswith(PREFIX + "/migrations/")
            and "/files/" in request.url.path
            else 26 * 1024 * 1024
            if "/files/" in request.url.path or request.url.path == PREFIX + "/documents"
            else 210 * 1024 * 1024
            if "/records" in request.url.path
            else 12 * 1024 * 1024
        )
        try:
            if int(request.headers.get("content-length", "0")) > maximum:
                return JSONResponse({"message": "Request too large."}, status_code=413)
        except ValueError:
            return JSONResponse({"message": "Invalid content length."}, status_code=400)
        received = 0
        original_receive = request._receive

        async def bounded_receive():
            nonlocal received
            message = await original_receive()
            received += len(message.get("body", b""))
            if received > maximum:
                fail(413, "Request too large.")
            return message

        request._receive = bounded_receive
        response = await call_next(request)
        response.headers["Cache-Control"] = "no-store"
        response.headers["X-Content-Type-Options"] = "nosniff"
        return response

    @app.get("/up")
    def health():
        from sqlalchemy import text

        with engine.connect() as connection:
            connection.execute(text("SELECT 1"))
        return {"status": "ok"}

    @app.get(PREFIX + "/auth/csrf")
    def csrf(request: Request, response: Response):
        csrf_value = secrets.token_urlsafe(32)
        with transaction(factory) as db:
            session = db.get(SessionToken, digest(request.cookies.get("rw_session", "")))
            if session:
                csrf_value = session.csrf
        response.set_cookie(
            "XSRF-TOKEN",
            csrf_value,
            secure=settings.secure_cookies,
            httponly=False,
            samesite="lax",
            path="/",
        )
        return {"csrf_token": csrf_value}

    def user_json(db, user):
        return {
            "id": user.id,
            "name": user.name,
            "email": user.email,
            "locale": user.locale,
            "ai_consent": user.ai_consent,
            "entitlement": billing.entitlement(db, user.id, settings),
        }

    def open_session(db, user, response, client):
        tenant(db, user.id)
        raw, csrf_value = secrets.token_urlsafe(48), secrets.token_urlsafe(32)
        db.add(
            SessionToken(
                digest=digest(raw),
                user_id=user.id,
                csrf=csrf_value,
                expires_at=(datetime.now(UTC) + timedelta(days=30)).isoformat(),
            )
        )
        result = {"user": user_json(db, user)}
        if client == "mobile":
            result["token"] = raw
        else:
            response.set_cookie(
                "rw_session",
                raw,
                secure=settings.secure_cookies,
                httponly=True,
                samesite="lax",
                max_age=30 * 86400,
                path="/",
            )
            response.set_cookie(
                "XSRF-TOKEN",
                csrf_value,
                secure=settings.secure_cookies,
                httponly=False,
                samesite="lax",
                path="/",
            )
        return result

    @app.post(PREFIX + "/auth/{action}")
    async def auth(action: str, request: Request, response: Response):
        if action not in {"register", "login", "logout"}:
            fail(404, "Unknown authentication action.")
        if action == "logout":
            with transaction(factory) as db:
                authenticate(request, db)
                raw = (
                    request.headers.get("authorization", "")[7:]
                    if request.headers.get("authorization", "").startswith("Bearer ")
                    else request.cookies.get("rw_session", "")
                )
                db.execute(delete(SessionToken).where(SessionToken.digest == digest(raw)))
            response.delete_cookie("rw_session", path="/")
            response.delete_cookie("XSRF-TOKEN", path="/")
            response.status_code = 204
            return None
        # Origin and double-submit CSRF defend sign-in/sign-up session injection.
        origin = request.headers.get("origin")
        if origin and origin.rstrip("/") != settings.web_url.rstrip("/"):
            fail(403, "Untrusted origin.")
        payload = await request.json()
        model = schemas.Register if action == "register" else schemas.Login
        data = d.validate(model, payload)
        if data.get("client", "web") == "web":
            cookie = request.cookies.get("XSRF-TOKEN", "")
            if not cookie or not secrets.compare_digest(
                cookie, request.headers.get("x-xsrf-token", "")
            ):
                fail(419, "Invalid CSRF token.")
        # Persist failed-login attempts independently of the auth transaction.
        with factory.begin() as limiter:
            rate(limiter, f"auth:{request.client.host if request.client else 'unknown'}", 20)
        with transaction(factory) as db:
            email = data["email"].strip().lower()
            user = db.scalar(select(User).where(User.email == email))
            if action == "register":
                if user:
                    fail(422, "Email is already registered.")
                user = User(
                    name=data["name"], email=email, password=password_hash(data["password"])
                )
                db.add(user)
                db.flush()
                response.status_code = 201
            elif not user or not password_ok(data["password"], user.password):
                fail(422, "Invalid email or password.")
            return open_session(db, user, response, data.get("client", "web"))

    @app.post(PREFIX + "/billing/webhook")
    async def billing_event(request: Request):
        with transaction(factory) as db:
            return billing.normalized_event(db, settings, request.headers, await request.body())

    @app.post(PREFIX + "/billing/stripe/webhook")
    async def stripe_event(request: Request):
        with transaction(factory) as db:
            return billing.stripe_webhook(
                db, settings, await request.body(), request.headers.get("stripe-signature", "")
            )

    @app.api_route(PREFIX + "/{path:path}", methods=["GET", "POST", "PATCH", "PUT", "DELETE"])
    async def dispatch(path: str, request: Request, response: Response):
        parts = path.strip("/").split("/")
        method = request.method
        with transaction(factory) as db:
            user = authenticate(request, db)
            if method != "GET":
                lock_user(db, user.id)
            # API access remains separated from device-local storage.
            ungated = path in {
                "me",
                "export",
                "subscription",
                "subscription/cancel",
                "billing/checkout",
                "billing/portal",
            } or path.startswith(("export/files/", "export/recovery/"))
            if not ungated:
                billing.require_subscription(db, user.id, settings)
            if method != "GET":
                rate(db, f"api:{user.id}", 120)
            payload = {}
            form = None
            if method in {"POST", "PATCH", "PUT", "DELETE"}:
                if request.headers.get("content-type", "").startswith("multipart/form-data"):
                    form = await request.form(max_files=1, max_fields=10)
                else:
                    raw = await request.body()
                    if raw:
                        try:
                            payload = json.loads(raw)
                        except ValueError:
                            fail(422, "Invalid JSON.")
                        if not isinstance(payload, dict):
                            fail(422, "Expected a JSON object.")
            uid = user.id
            if path == "me":
                if method == "GET":
                    return user_json(db, user)
                if method == "PATCH":
                    for field, maximum in [("name", 100), ("locale", 20)]:
                        if field in payload:
                            if (
                                not isinstance(payload[field], str)
                                or not 1 <= len(payload[field]) <= maximum
                            ):
                                fail(422, "Invalid profile input.")
                            setattr(user, field, payload[field])
                    if "ai_consent" in payload:
                        if type(payload["ai_consent"]) is not bool:
                            fail(422, "AI consent must be boolean.")
                        user.ai_consent = payload["ai_consent"]
                    return user_json(db, user)
                if method == "DELETE":
                    if not password_ok(str(payload.get("password", "")), user.password):
                        fail(422, "Incorrect password.")
                    renewing = db.scalar(
                        select(Subscription).where(
                            Subscription.user_id == uid,
                            Subscription.provider != "manual",
                            Subscription.status.in_(["active", "trialing", "past_due"]),
                            Subscription.cancel_at_period_end.is_(False),
                        )
                    )
                    if renewing:
                        fail(
                            409, "Cancel renewal through the provider before deleting the account."
                        )
                    # Delete ciphertext only after the database deletion has committed.
                    keys = [b.key for b in db.scalars(select(Blob).where(Blob.user_id == uid))]
                    for model in (
                        Operation,
                        Identity,
                        Job,
                        Batch,
                        Entity,
                        Blob,
                        Subscription,
                        SessionToken,
                    ):
                        db.execute(delete(model).where(model.user_id == uid))
                    db.delete(user)
                    db.commit()
                    from pathlib import Path

                    for key in keys:
                        (Path(settings.storage_path) / key).unlink(missing_ok=True)
                    response.status_code = 204
                    response.delete_cookie("rw_session", path="/")
                    return None
            if path == "subscription" and method == "GET":
                return billing.entitlement(db, uid, settings)
            if path == "subscription/cancel" and method == "POST":
                subs = list(
                    db.scalars(
                        select(Subscription)
                        .where(Subscription.user_id == uid)
                        .order_by(Subscription.ends_at.desc())
                    )
                )
                if not subs:
                    fail(404, "No subscription.")
                if settings.environment not in {"local", "testing"} or subs[0].provider != "manual":
                    fail(503, "Use the provider management flow.")
                subs[0].cancel_at_period_end = True
                return billing.entitlement(db, uid, settings)
            if path == "billing/checkout" and method == "POST":
                return billing.checkout(db, user, settings, payload)
            if path == "billing/portal" and method == "POST":
                if not user.stripe_customer:
                    fail(422, "No Stripe customer.")
                result = billing.stripe_client(settings).v1.billing_portal.sessions.create(
                    {"customer": user.stripe_customer, "return_url": settings.web_url}
                )
                return {"url": result.url}
            if path.startswith("billing/"):
                fail(503, "Native billing integration is deferred; mobile is standalone.")
            if path.startswith("export/recovery/") and method == "GET":
                item = d.own(db, uid, "legacy_recovery", number(parts[-1]))
                content = get_blob(db, settings, uid, item.data["file_storage_key"])
                return Response(
                    content,
                    media_type="application/octet-stream",
                    headers={
                        "Content-Disposition": "attachment; filename=recovery.bin",
                        "Cache-Control": "private, no-store",
                    },
                )
            if path == "export" and method == "GET":
                response.headers["Content-Disposition"] = 'attachment; filename="quolivra.json"'
                return {
                    "exported_at": now(),
                    "user": {"name": user.name, "email": user.email, "locale": user.locale},
                    **{
                        kind: [d.public(db, item) for item in d.rows(db, uid, kind, True)]
                        for kind in (*d.KINDS, "ai_conversations", "ai_messages", "legacy_recovery")
                    },
                }
            if (
                len(parts) == 3
                and (
                    (parts[0] == "documents" and parts[2] == "file")
                    or parts[:2] == ["export", "files"]
                )
                and method == "GET"
            ):
                entity_id = number(parts[1] if parts[0] == "documents" else parts[2])
                item = d.own(db, uid, "documents", entity_id, parts[0] == "export")
                if not item.data.get("file_storage_key"):
                    fail(404, "Original unavailable.")
                content = get_blob(db, settings, uid, item.data["file_storage_key"])
                mime = {
                    "pdf": "application/pdf",
                    "epub": "application/epub+zip",
                    "text": "text/plain",
                }.get(item.data["type"], "application/octet-stream")
                return Response(
                    content,
                    media_type=mime,
                    headers={
                        "Cache-Control": "private, no-store",
                        "Content-Disposition": 'attachment; filename="document.'
                        + {"text": "txt"}.get(item.data["type"], item.data["type"])
                        + '"',
                    },
                )
            if parts[0] == "migrations":
                if len(parts) == 1 and method == "POST":
                    batch = migration.start(db, uid, payload)
                    response.status_code = 201
                    return migration.status(batch)
                if len(parts) >= 2:
                    batch = migration.owned(db, uid, parts[1])
                    if len(parts) == 2 and method == "GET":
                        return migration.status(batch)
                    if len(parts) == 3 and method == "POST":
                        if parts[2] == "records":
                            migration.stage_records(db, batch, payload)
                            return migration.status(batch)
                        if parts[2] == "complete":
                            return migration.complete(db, settings, batch)
                    if len(parts) == 4 and parts[2] == "files" and method == "POST":
                        if batch.status != "uploading":
                            fail(409, "Migration already completed.")
                        local_id = parts[3]
                        entry = next(
                            (
                                e
                                for e in batch.manifest
                                if e["entity"] == "documents" and e["local_id"] == local_id
                            ),
                            None,
                        )
                        key = "documents:" + local_id
                        if not entry or not entry.get("file_hash") or key not in batch.staged:
                            fail(422, "Original is not in manifest or record is missing.")
                        content, _ = await read_upload(form, maximum=MAX_MIGRATION_FILE)
                        sha = hashlib.sha256(content).hexdigest()
                        if sha != entry["file_hash"] or len(content) != entry["file_size"]:
                            fail(422, "Original integrity check failed.")
                        staged = copy.deepcopy(batch.staged)
                        staged[key].update(
                            file_hash=sha,
                            file_storage_key=put_blob(
                                db, settings, uid, content, maximum=MAX_MIGRATION_FILE
                            ),
                        )
                        batch.staged = staged
                        return {"local_id": local_id, "file_hash": sha}
            if path == "documents" and method == "GET":
                query = request.query_params
                docs = d.rows(db, uid, "documents")
                for field in ("type", "reading_status", "extraction_status"):
                    if query.get(field):
                        docs = [v for v in docs if v.data.get(field) == query[field]]
                if query.get("inbox") in {"1", "true"}:
                    docs = [v for v in docs if not v.data.get("archived")]
                for field, key in [("collection_id", "collection_ids"), ("tag_id", "tag_ids")]:
                    if query.get(field):
                        docs = [v for v in docs if number(query[field]) in v.data.get(key, [])]
                if query.get("source"):
                    docs = [v for v in docs if v.data.get("publisher") == query["source"]]
                if query.get("since"):
                    since = timestamp(query["since"])
                    docs = [v for v in docs if timestamp(v.data["captured_at"]) >= since]
                sort = query.get("sort", "captured_at")
                if sort not in {"captured_at", "published_at", "title"}:
                    sort = "captured_at"
                docs.sort(key=lambda v: v.data.get(sort) or "", reverse=sort != "title")
                page = number(query.get("page", "1"))
                return {
                    "data": [d.public(db, v, False) for v in docs[(page - 1) * 50 : page * 50]],
                    "current_page": page,
                    "last_page": max(1, math.ceil(len(docs) / 50)),
                    "total": len(docs),
                    "per_page": 50,
                }
            if path == "documents/external" and method == "POST":
                response.status_code = 201
                return d.public(db, d.create_external_source(db, uid, payload))
            if path == "documents" and method == "POST":
                content, filename = await read_upload(form)
                kind = (
                    "pdf"
                    if content.startswith(b"%PDF-")
                    else "epub"
                    if filename.lower().endswith(".epub") and content.startswith(b"PK")
                    else "text"
                    if filename.lower().endswith(".txt")
                    else None
                )
                if kind is None:
                    fail(422, "Supported files: PDF, EPUB and UTF-8 TXT.")
                if kind == "text":
                    try:
                        content.decode("utf-8-sig")
                    except UnicodeDecodeError:
                        fail(422, "Text must be UTF-8.")
                key = put_blob(db, settings, uid, content)
                item = d.create(
                    db,
                    uid,
                    "documents",
                    {
                        "type": kind,
                        "title": str(form.get("title") or filename)[:255],
                        "filename": filename,
                        "file_storage_key": key,
                        "captured_at": now(),
                        "extraction_status": "queued",
                        "reading_status": "unread",
                        "archived": False,
                        "passages": [],
                    },
                )
                db.add(Job(user_id=uid, document_id=item.id))
                response.status_code = 202
                return d.public(db, item)
            if path == "captures" and method == "POST":
                item, new = d.capture(db, uid, payload)
                response.status_code = 202 if new else 200
                return d.public(db, item)
            if parts[0] in {"documents", "captures"} and len(parts) in {2, 3}:
                entity_id = number(parts[1])
                item = d.own(db, uid, "documents", entity_id)
                if method == "GET" and (len(parts) == 2 or parts[2] == "status"):
                    return d.public(db, item)
                if len(parts) == 2 and method == "PATCH":
                    return d.public(db, d.update_document(db, uid, entity_id, payload))
                if len(parts) == 2 and method == "DELETE":
                    d.soft_delete(db, uid, "documents", entity_id)
                    response.status_code = 204
                    return None
                if len(parts) == 3 and parts[2] == "progress" and method in {"GET", "PUT"}:
                    return d.progress(db, uid, entity_id, payload if method == "PUT" else None)
                if len(parts) == 3 and parts[2] == "highlights":
                    if method == "GET":
                        return [
                            d.public(db, h)
                            for h in d.rows(db, uid, "highlights")
                            if h.data.get("document_id") == entity_id
                            and not h.data.get("metadata_json", {}).get("removed")
                        ]
                    if method == "POST":
                        response.status_code = 201
                        return d.public(db, d.create_highlight(db, uid, entity_id, payload))
                if len(parts) == 3 and method == "POST":
                    if parts[2] == "archive":
                        return d.public(db, d.change(item, {"archived": True}))
                    if parts[2] == "retry-extraction":
                        if item.data.get("extraction_status") not in {
                            "failed",
                            "partial",
                            "unsupported",
                        }:
                            fail(409, "Capture is not retryable.")
                        d.change(
                            item, {"extraction_status": "queued", "extraction_error_code": None}
                        )
                        db.add(Job(user_id=uid, document_id=item.id))
                        response.status_code = 202
                        return d.public(db, item)
            if parts[0] in {"notes", "highlights", "collections", "tags"}:
                kind = parts[0]
                if len(parts) == 1:
                    if method == "GET":
                        return [
                            d.public(db, item)
                            for item in d.rows(db, uid, kind)
                            if kind != "highlights"
                            or not item.data.get("metadata_json", {}).get("removed")
                        ]
                    if method == "POST" and kind != "highlights":
                        item = (
                            d.create_note(db, uid, payload)
                            if kind == "notes"
                            else d.group(db, uid, kind, payload)
                        )
                        response.status_code = 201
                        return d.public(db, item)
                if len(parts) >= 2:
                    entity_id = number(parts[1])
                    if len(parts) == 2 and method == "DELETE":
                        d.soft_delete(db, uid, kind, entity_id)
                        response.status_code = 204
                        return None
                    if len(parts) == 2 and method == "PATCH":
                        item = (
                            d.update_note(db, uid, entity_id, payload)
                            if kind == "notes"
                            else d.update_highlight(db, uid, entity_id, payload)
                            if kind == "highlights"
                            else d.group(db, uid, kind, payload, entity_id)
                        )
                        return d.public(db, item)
                    if len(parts) == 3 and kind == "notes" and method == "POST":
                        if parts[2] == "entries":
                            return d.public(db, d.append_note(db, uid, entity_id, payload))
                        if parts[2] == "duplicate":
                            response.status_code = 201
                            return d.duplicate_note(db, uid, entity_id, payload)
            if path == "search" and method in {"GET", "POST"}:
                query = request.query_params.get("q") if method == "GET" else payload.get("q")
                if not isinstance(query, str) or not 1 <= len(query) <= 200:
                    fail(422, "Search requires one to 200 characters.")
                result = {}
                fields = {
                    "documents": ("title", "extracted_text"),
                    "notes": ("title", "body"),
                    "highlights": ("selected_text", "note_text"),
                    "collections": ("name",),
                    "tags": ("name",),
                }
                for kind, keys in fields.items():
                    result[kind] = [
                        d.public(db, item, False)
                        for item in d.rows(db, uid, kind)
                        if (
                            kind != "highlights"
                            or not item.data.get("metadata_json", {}).get("removed")
                        )
                        and any(
                            query.casefold() in str(item.data.get(k) or "").casefold() for k in keys
                        )
                    ][:50]
                return result
            if path == "sync":
                if method == "GET":
                    cutoff = timestamp(request.query_params.get("until", now())).isoformat()
                    if "after_id" in request.query_params:
                        after_id = (
                            number(request.query_params["after_id"])
                            if request.query_params["after_id"] != "0"
                            else 0
                        )
                        selection = (
                            select(Entity)
                            .where(
                                Entity.user_id == uid,
                                Entity.kind.in_(d.KINDS),
                                Entity.id > after_id,
                                Entity.updated_at <= cutoff,
                            )
                            .order_by(Entity.id)
                            .limit(11)
                        )
                        if request.query_params.get("since"):
                            since = timestamp(request.query_params["since"]).isoformat()
                            selection = selection.where(Entity.updated_at >= since)
                        records = db.scalars(selection).all()
                        return {
                            "cursor": cutoff,
                            "next_after_id": records[9].id if len(records) > 10 else None,
                            **{
                                kind: [
                                    d.public(db, item) for item in records[:10] if item.kind == kind
                                ]
                                for kind in d.KINDS
                            },
                        }
                    since = (
                        timestamp(request.query_params["since"]).replace(microsecond=0).isoformat()
                        if request.query_params.get("since")
                        else None
                    )
                    page = number(request.query_params.get("page", "1"))
                    result = {"cursor": cutoff, "page": page, "last_page": 1}
                    for kind in d.KINDS:
                        records = [
                            e
                            for e in d.rows(db, uid, kind, True)
                            if timestamp(e.updated_at) <= timestamp(cutoff)
                            and (not since or timestamp(e.updated_at) >= timestamp(since))
                        ]
                        size = 10 if kind == "documents" else 50
                        result[kind] = [
                            d.public(db, e) for e in records[(page - 1) * size : page * size]
                        ]
                        result["last_page"] = max(
                            result["last_page"], math.ceil(len(records) / size)
                        )
                    return result
                if method == "POST":
                    operations = payload.get("operations")
                    if not isinstance(operations, list) or len(operations) > 50:
                        fail(422, "At most fifty operations are allowed.")
                    results = []
                    for op in operations:
                        migration.valid_uuid(op.get("id"))
                        cached = db.scalar(
                            select(Operation).where(
                                Operation.user_id == uid, Operation.operation_id == op["id"]
                            )
                        )
                        if cached:
                            result = cached.result
                        else:
                            result = sync_operation(db, uid, op)
                            db.add(Operation(user_id=uid, operation_id=op["id"], result=result))
                            db.flush()
                        results.append({"id": op["id"], "result": result})
                    return {"results": results}
            if path in {"ai/ask", "ai/summarize"} and method == "POST":
                from .ai import generate

                return generate(db, factory, user, settings, payload, path == "ai/summarize")
            if len(parts) == 3 and parts[:2] == ["ai", "conversations"] and method == "GET":
                item = d.own(db, uid, "ai_conversations", number(parts[2]))
                return {
                    "conversation": d.public(db, item),
                    "messages": [
                        d.public(db, message)
                        for message in d.rows(db, uid, "ai_messages")
                        if message.data["conversation_id"] == item.id
                    ],
                }
            fail(404, "Unknown endpoint.")

    return app


def number(value):
    try:
        result = int(value)
        if result < 1:
            raise ValueError()
        return result
    except (TypeError, ValueError):
        fail(422, "Expected a positive integer.")


async def read_upload(form, *, maximum=20 * 1024 * 1024):
    if not form or not hasattr(form.get("file"), "read"):
        fail(422, "An original file is required.")
    upload = form["file"]
    content = await upload.read(maximum + 1)
    if len(content) > maximum:
        fail(422, f"Files must be at most {maximum // (1024 * 1024)} MiB.")
    return content, (upload.filename or "document")


def sync_operation(db, uid, op):
    payload = op.get("payload")
    if not isinstance(payload, dict):
        fail(422, "Operation payload must be an object.")
    kind, entity_id = op.get("type"), payload.get("entity_id")
    if kind == "capture":
        item, _ = d.capture(db, uid, payload)
    elif kind == "create_note":
        item = d.create_note(db, uid, payload)
    elif kind == "update_note":
        item = d.update_note(db, uid, entity_id, payload)
    elif kind == "create_highlight":
        item = d.create_highlight(db, uid, payload.get("document_id"), payload)
    elif kind == "update_highlight":
        item = d.update_highlight(db, uid, entity_id, payload)
    elif kind == "progress":
        return d.progress(db, uid, payload.get("document_id"), payload)
    elif kind == "update_document":
        item = d.update_document(db, uid, entity_id, payload)
    elif kind == "archive":
        item = d.change(d.own(db, uid, "documents", entity_id), {"archived": True})
    elif kind in {"create_collection", "update_collection", "create_tag"}:
        item = d.group(
            db,
            uid,
            "tags" if kind == "create_tag" else "collections",
            payload,
            entity_id if kind == "update_collection" else None,
        )
    else:
        fail(422, "Unsupported synchronization operation.")
    return d.public(db, item)


app = create_app()
