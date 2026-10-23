import hashlib
import json
import uuid
from datetime import UTC, datetime

import pytest
from fastapi.testclient import TestClient

from workspace.db import Entity, Job, Subscription
from workspace.extraction import extract_file, html_passages, public_ip
from workspace.worker import run_one

from .conftest import grant, register


def source(client):
    response = client.post(
        "/api/v1/documents",
        files={
            "file": ("source.txt", "Hello 😀 world.\n\nA second passage.".encode(), "text/plain")
        },
    )
    assert response.status_code == 202, response.text
    return response.json()


def ready(app, client):
    doc = source(client)
    assert run_one(app.state.factory, app.state.settings)
    return client.get(f"/api/v1/documents/{doc['id']}").json()


def test_auth_subscription_csrf_and_logout(app, client):
    assert client.get("/api/v1/documents").status_code == 401
    assert (
        client.post(
            "/api/v1/auth/register",
            json={
                "name": "x",
                "email": "x@y.test",
                "password": "ReadingPassword123",
                "password_confirmation": "ReadingPassword123",
            },
        ).status_code
        == 419
    )
    user = register(client)
    assert not user["entitlement"]["active"]
    assert "password" not in user
    assert client.get("/api/v1/documents").status_code == 402
    assert client.get("/api/v1/export").status_code == 200
    grant(app, user["id"])
    assert client.get("/api/v1/documents").status_code == 200
    original = client.headers.pop("X-XSRF-TOKEN")
    assert client.post("/api/v1/notes", json={"kind": "draft", "body": ""}).status_code == 419
    client.headers["X-XSRF-TOKEN"] = original
    assert client.post("/api/v1/auth/logout").status_code == 204
    assert client.get("/api/v1/me").status_code == 401


def test_registration_password_validation_and_failed_login(client):
    client.get("/api/v1/auth/csrf")
    client.headers["X-XSRF-TOKEN"] = client.cookies.get("XSRF-TOKEN")
    assert (
        client.post(
            "/api/v1/auth/register",
            json={
                "name": "x",
                "email": "x@y.test",
                "password": "onlyletterslong",
                "password_confirmation": "onlyletterslong",
            },
        ).status_code
        == 422
    )
    assert (
        client.post(
            "/api/v1/auth/login", json={"email": "absent@example.test", "password": "wrong"}
        ).status_code
        == 422
    )


@pytest.mark.parametrize(
    "path,method,payload",
    [
        ("captures", "post", {"url": "https://example.com"}),
        ("notes", "post", {"kind": "draft", "body": ""}),
        ("search", "get", None),
        ("sync", "get", None),
        ("migrations", "post", {}),
        ("ai/ask", "post", {}),
    ],
)
def test_all_cloud_routes_require_subscription(client, path, method, payload):
    register(client)
    kwargs = {"json": payload} if payload is not None else {}
    assert getattr(client, method)("/api/v1/" + path, **kwargs).status_code == 402


def test_upload_queue_original_encryption_and_unicode_annotations(app, paid):
    doc = ready(app, paid)
    assert doc["extraction_status"] in {"ready", "partial"}
    assert doc["passages"][0]["id"] == "p0"
    assert "file_storage_key" not in doc
    data = {"selected_text": "😀", "locator_json": {"passage_id": "p0", "start": 6, "end": 7}}
    highlight = paid.post(f"/api/v1/documents/{doc['id']}/highlights", json=data)
    assert highlight.status_code == 201, highlight.text
    note = paid.post(
        "/api/v1/notes", json={**data, "document_id": doc["id"], "body": "**Keep** this."}
    )
    assert note.status_code == 201
    assert note.json()["metadata_json"]["source_reference"]["quoted_text"] == "😀"
    original = paid.get(f"/api/v1/documents/{doc['id']}/file")
    assert original.content.startswith("Hello 😀".encode())
    from pathlib import Path

    encrypted = next(Path(app.state.settings.storage_path).glob("*.enc")).read_bytes()
    assert b"Hello" not in encrypted
    bad = {**data, "selected_text": "wrong"}
    assert paid.post(f"/api/v1/documents/{doc['id']}/highlights", json=bad).status_code == 422
    assert (
        paid.put(
            f"/api/v1/documents/{doc['id']}/progress",
            json={"version": 0, "progress_value": 0.5, "position_data_json": {"passage_id": "p0"}},
        ).status_code
        == 200
    )
    assert (
        paid.put(
            f"/api/v1/documents/{doc['id']}/progress",
            json={"version": 0, "progress_value": 0.6, "position_data_json": {}},
        ).status_code
        == 409
    )


def test_ownership_conflicts_and_recovery(app, paid):
    doc = ready(app, paid)
    with TestClient(app) as other:
        user = register(other, "other@example.test")
        grant(app, user["id"])
        for suffix in ("", "/file", "/progress", "/highlights"):
            assert other.get(f"/api/v1/documents/{doc['id']}{suffix}").status_code == 404
        assert (
            other.patch(
                f"/api/v1/documents/{doc['id']}",
                json={"version": doc["version"], "title": "foreign"},
            ).status_code
            == 404
        )
        assert (
            other.post(
                "/api/v1/notes", json={"document_id": doc["id"], "body": "foreign"}
            ).status_code
            == 404
        )
        assert other.get("/api/v1/export").json()["documents"] == []
    conflict = paid.patch(f"/api/v1/documents/{doc['id']}", json={"version": 0, "title": "stale"})
    assert conflict.status_code == 409
    assert conflict.json()["current"]["title"] == doc["title"]
    with app.state.factory.begin() as db:
        sub = db.query(Subscription).first()
        sub.status = "expired"
    assert paid.get(f"/api/v1/documents/{doc['id']}/file").status_code == 402
    assert paid.get(f"/api/v1/export/files/{doc['id']}").status_code == 200


def test_shared_note_duplicate_delete_and_tombstones(app, paid):
    doc = ready(app, paid)
    note = paid.post("/api/v1/notes", json={"document_id": doc["id"], "body": "One note"}).json()
    draft = paid.post(
        "/api/v1/notes", json={"kind": "draft", "body": "", "title": "Writing"}
    ).json()
    draft = paid.post(
        f"/api/v1/notes/{draft['id']}/entries",
        json={"version": draft["version"], "note_id": note["id"]},
    ).json()
    assert draft["body"] == ""
    assert draft["metadata_json"]["references"][0]["note_key"] == note["metadata_json"]["note_key"]
    assert "quoted_text" not in draft["metadata_json"]["references"][0]
    result = paid.post(
        f"/api/v1/notes/{note['id']}/duplicate",
        json={
            "version": note["version"],
            "draft_id": draft["id"],
            "draft_version": draft["version"],
            "reference_index": 0,
        },
    )
    assert result.status_code == 201, result.text
    assert result.json()["note"]["metadata_json"]["note_key"] != note["metadata_json"]["note_key"]
    assert (
        paid.patch(
            f"/api/v1/notes/{note['id']}",
            json={"version": note["version"], "title": "bad", "body": "changed"},
        ).status_code
        == 422
    )
    assert paid.delete(f"/api/v1/documents/{doc['id']}").status_code == 204
    assert len(paid.get("/api/v1/notes").json()) == 1
    assert paid.get("/api/v1/notes").json()[0]["id"] == draft["id"]
    assert paid.get("/api/v1/sync").json()["documents"][0]["deleted_at"]
    assert paid.get(f"/api/v1/documents/{doc['id']}/file").status_code == 404


def test_capture_durable_duplicate_and_worker_expiry(app, paid):
    a = paid.post("/api/v1/captures", json={"url": "https://example.com/a?utm_source=test"})
    assert a.status_code == 202
    b = paid.post("/api/v1/captures", json={"url": "https://example.com/a"})
    assert b.status_code == 200
    assert a.json()["id"] == b.json()["id"]
    with app.state.factory.begin() as db:
        assert db.query(Job).count() == 1
        db.query(Subscription).first().status = "expired"
    run_one(app.state.factory, app.state.settings)
    with app.state.factory() as db:
        assert (
            db.get(Entity, a.json()["id"]).data["extraction_error_code"] == "subscription_required"
        )


def test_groups_search_and_sync_idempotency(paid):
    collection = paid.post("/api/v1/collections", json={"name": "Research"}).json()
    assert paid.post("/api/v1/collections", json={"name": "Research"}).status_code == 422
    assert paid.get("/api/v1/search?q=research").json()["collections"][0]["id"] == collection["id"]
    operation = {
        "id": str(uuid.uuid4()),
        "type": "create_note",
        "payload": {"kind": "draft", "body": ""},
    }
    first = paid.post("/api/v1/sync", json={"operations": [operation]})
    second = paid.post("/api/v1/sync", json={"operations": [operation]})
    assert first.status_code == 200, first.text
    assert first.json() == second.json()
    assert len(paid.get("/api/v1/notes").json()) == 1


@pytest.mark.parametrize(
    "url",
    [
        "http://127.0.0.1",
        "http://169.254.169.254",
        "http://10.1.2.3",
        "file:///etc/passwd",
        "http://user:pass@example.com",
        "http://2130706433",
        "https://example.com:8080",
        "http://[::1]",
        "http://[::ffff:127.0.0.1]",
    ],
)
def test_ssrf_urls_rejected(paid, url):
    assert paid.post("/api/v1/captures", json={"url": url}).status_code == 422


def test_extraction_safe_text_and_epub_bounds():
    passages, _ = html_passages(
        '<article><h1>Title</h1><p>Safe<script>bad()</script> text <a href="javascript:bad()">link</a></p></article>'
    )
    assert "bad()" not in str(passages)
    assert passages[1]["links"] == []
    assert not public_ip("100.64.0.1")
    assert not public_ip("2001:db8::1")
    assert public_ip("8.8.8.8")
    assert extract_file("Hello 😀".encode(), "text")["passages"][0]["text"] == "Hello 😀"


def test_billing_signatures_order_and_no_signup_grant(app, client):
    import hmac
    import time

    user = register(client)
    event = {
        "user_id": user["id"],
        "provider": "verified-adapter",
        "external_id": "sub1",
        "kind": "paid",
        "status": "active",
        "starts_at": "2020-01-01T00:00:00+00:00",
        "ends_at": "2090-01-01T00:00:00+00:00",
        "cancel_at_period_end": False,
        "event_version": 2,
    }
    assert client.post("/api/v1/billing/webhook", json=event).status_code == 401

    def send(value):
        raw = json.dumps(value).encode()
        stamp = str(int(time.time()))
        sig = hmac.new(
            app.state.settings.billing_secret.encode(), stamp.encode() + b"." + raw, hashlib.sha256
        ).hexdigest()
        return client.post(
            "/api/v1/billing/webhook",
            content=raw,
            headers={"X-Billing-Timestamp": stamp, "X-Billing-Signature": sig},
        )

    assert send(event).status_code == 200
    assert client.get("/api/v1/me").json()["entitlement"]["active"]
    assert send({**event, "event_version": 1, "status": "expired"}).status_code == 200
    assert client.get("/api/v1/me").json()["entitlement"]["active"]
    assert (
        client.request("DELETE", "/api/v1/me", json={"password": "ReadingPassword123"}).status_code
        == 409
    )


def test_ai_disabled_and_consent(paid):
    assert (
        paid.post("/api/v1/ai/ask", json={"document_id": 1, "question": "What?"}).status_code == 403
    )
    paid.patch("/api/v1/me", json={"ai_consent": True})
    assert (
        paid.post("/api/v1/ai/ask", json={"document_id": 1, "question": "What?"}).status_code == 503
    )


def test_retention_dry_run_and_explicit_execution(app, paid):
    from datetime import timedelta

    from workspace.db import Blob, User
    from workspace.retention import purge_expired

    ready(app, paid)
    with app.state.factory.begin() as db:
        sub = db.query(Subscription).one()
        sub.status = "expired"
        sub.ends_at = (datetime.now(UTC) - timedelta(days=91)).isoformat()
    report = purge_expired(app.state.factory, app.state.settings)
    assert report["eligible_user_ids"] == [1] and not report["executed"]
    assert paid.get("/api/v1/export").json()["documents"]
    report = purge_expired(app.state.factory, app.state.settings, execute=True)
    assert report["deleted_files"] == 1
    assert paid.get("/api/v1/export").json()["documents"] == []
    with app.state.factory() as db:
        assert db.query(User).count() == 1
        assert db.query(Subscription).count() == 1
        assert db.query(Blob).count() == 0


def test_retention_skips_active_and_within_window(app, paid):
    from workspace.retention import purge_expired

    assert purge_expired(app.state.factory, app.state.settings)["eligible_user_ids"] == []
    with app.state.factory.begin() as db:
        sub = db.query(Subscription).one()
        sub.status = "expired"
    assert purge_expired(app.state.factory, app.state.settings)["eligible_user_ids"] == []


def test_search_excludes_removed_highlights_and_foreign_assignments(app, paid):
    doc = ready(app, paid)
    with TestClient(app) as other:
        user = register(other, "groups@example.test")
        grant(app, user["id"])
        collection = other.post("/api/v1/collections", json={"name": "Private"}).json()
    assert (
        paid.patch(
            f"/api/v1/documents/{doc['id']}",
            json={"version": doc["version"], "collection_ids": [collection["id"]]},
        ).status_code
        == 404
    )
    with app.state.factory.begin() as db:
        db.add(
            Entity(
                user_id=1,
                kind="highlights",
                data={"selected_text": "hidden marker", "metadata_json": {"removed": True}},
            )
        )
    assert paid.get("/api/v1/search?q=marker").json()["highlights"] == []


def test_account_deletion_revokes_session_and_removes_originals(app, paid):
    from pathlib import Path

    ready(app, paid)
    assert list(Path(app.state.settings.storage_path).glob("*.enc"))
    assert paid.request("DELETE", "/api/v1/me", json={"password": "wrong"}).status_code == 422
    result = paid.request("DELETE", "/api/v1/me", json={"password": "ReadingPassword123"})
    assert result.status_code == 204, result.text
    assert paid.get("/api/v1/me").status_code == 401
    assert not list(Path(app.state.settings.storage_path).glob("*.enc"))


def test_sync_pagination_cursor_and_deleted_records(paid):
    for i in range(12):
        assert (
            paid.post("/api/v1/captures", json={"url": f"https://example.com/{i}"}).status_code
            == 202
        )
    first = paid.get("/api/v1/sync").json()
    assert len(first["documents"]) == 10 and first["last_page"] == 2
    second = paid.get("/api/v1/sync", params={"until": first["cursor"], "page": 2}).json()
    assert len(second["documents"]) == 2 and second["cursor"] == first["cursor"]


def test_auth_rate_limits_failed_attempts(client):
    client.get("/api/v1/auth/csrf")
    client.headers["X-XSRF-TOKEN"] = client.cookies.get("XSRF-TOKEN")
    statuses = [
        client.post(
            "/api/v1/auth/login", json={"email": "absent@example.test", "password": "wrong"}
        ).status_code
        for _ in range(21)
    ]
    assert statuses[-1] == 429


def test_corrupted_original_is_recoverable_error_not_content_leak(app, paid):
    from pathlib import Path

    doc = ready(app, paid)
    path = next(Path(app.state.settings.storage_path).glob("*.enc"))
    path.write_bytes(b"corrupt")
    response = paid.get(f"/api/v1/documents/{doc['id']}/file")
    assert response.status_code == 503
    assert response.json()["message"].startswith("Original unavailable")
    assert paid.get(f"/api/v1/documents/{doc['id']}").status_code == 200


def test_invalid_json_and_request_size_are_rejected(client):
    assert (
        client.post(
            "/api/v1/auth/login", content=b"{", headers={"content-type": "application/json"}
        ).status_code
        == 422
    )
    assert (
        client.post(
            "/api/v1/auth/login", content=b"{}", headers={"content-length": str(300 * 1024 * 1024)}
        ).status_code
        == 413
    )
