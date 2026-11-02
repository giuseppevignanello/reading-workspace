from uuid import UUID

from fastapi.testclient import TestClient
from sqlalchemy import select

from workspace.db import Blob, Entity, Job, Subscription

from .conftest import grant, register
from .test_workspace import ready


def external(client, **overrides):
    response = client.post(
        "/api/v1/documents/external",
        json={
            "title": " Paper book 😀 ",
            "author": "Writer",
            "citation": "Edition 2026",
            **overrides,
        },
    )
    assert response.status_code == 201, response.text
    return response.json()


def test_external_source_and_mixed_writing_preserve_live_and_historical_notes(app, paid):
    source = external(paid)
    assert source["title"] == "Paper book 😀"
    assert not source["has_file"]
    assert "extraction_status" not in source
    assert "passages" not in source
    assert "content_hash" not in source
    source_uuid = source["metadata_json"]["source_uuid"]
    assert str(UUID(source_uuid)) == source_uuid
    assert paid.get(f"/api/v1/documents/{source['id']}/file").status_code == 404
    assert paid.post(f"/api/v1/documents/{source['id']}/retry-extraction").status_code == 409
    with app.state.factory() as db:
        assert not list(db.scalars(select(Job)))
        assert not list(db.scalars(select(Blob)))
    note = paid.post(
        "/api/v1/notes",
        json={"document_id": source["id"], "body": "Paper idea", "external_location": "pp. 24–26"},
    ).json()
    reference = note["metadata_json"]["source_reference"]
    assert reference == {
        "kind": "external",
        "source_uuid": source_uuid,
        "title": "Paper book 😀",
        "author": "Writer",
        "citation": "Edition 2026",
        "location": "pp. 24–26",
    }
    uploaded = ready(app, paid)
    original = paid.get(f"/api/v1/documents/{uploaded['id']}/file").content
    second_note = paid.post(
        "/api/v1/notes",
        json={
            "document_id": uploaded["id"],
            "body": "Uploaded idea",
            "selected_text": "😀",
            "locator_json": {"passage_id": "p0", "start": 6, "end": 7},
        },
    ).json()
    draft = paid.post(
        "/api/v1/notes", json={"kind": "draft", "title": "Across sources", "body": "Authored text"}
    ).json()
    for entry in [note, second_note]:
        response = paid.post(
            f"/api/v1/notes/{draft['id']}/entries",
            json={"version": draft["version"], "note_id": entry["id"]},
        )
        assert response.status_code == 200, response.text
        draft = response.json()
    assert len(draft["metadata_json"]["references"]) == 2
    updated = paid.patch(
        f"/api/v1/notes/{note['id']}",
        json={
            "version": note["version"],
            "body": "Revised paper idea",
            "external_location": "Chapter 3",
        },
    ).json()
    assert updated["metadata_json"]["note_key"] == note["metadata_json"]["note_key"]
    assert updated["metadata_json"]["source_reference"]["location"] == "Chapter 3"
    assert (
        paid.patch(
            f"/api/v1/notes/{note['id']}",
            json={"version": note["version"], "body": "Stale", "external_location": "Wrong"},
        ).status_code
        == 409
    )
    exported = paid.get("/api/v1/export").json()
    assert (
        next(n for n in exported["notes"] if n["id"] == note["id"])["body"] == "Revised paper idea"
    )
    assert paid.delete(f"/api/v1/documents/{source['id']}").status_code == 204
    live = paid.get("/api/v1/notes").json()
    assert not any(n["id"] == note["id"] for n in live)
    retained_draft = next(n for n in live if n["id"] == draft["id"])
    assert retained_draft["body"] == "Authored text"
    assert retained_draft["metadata_json"]["references"][0]["location"] == "pp. 24–26"
    assert retained_draft["metadata_json"]["references"][0]["note_body"] == "Paper idea"
    assert any(n["id"] == second_note["id"] for n in live)
    assert paid.get(f"/api/v1/documents/{uploaded['id']}/file").content == original


def test_external_sources_enforce_input_and_passage_boundaries(paid):
    for payload in [
        {"title": " "},
        {"title": "😀" * 256},
        {"title": "Book", "author": "x" * 256},
        {"title": "Book", "citation": "x" * 2001},
    ]:
        assert paid.post("/api/v1/documents/external", json=payload).status_code == 422
    source = external(paid, title="😀" * 255)
    for payload in [
        {"body": " "},
        {"external_location": "x" * 256},
        {"selected_text": "fake", "locator_json": {"passage_id": "p0", "start": 0, "end": 4}},
    ]:
        assert (
            paid.post(
                "/api/v1/notes", json={"document_id": source["id"], "body": "Idea", **payload}
            ).status_code
            == 422
        )
    assert (
        paid.post("/api/v1/notes", json={"body": "Idea", "external_location": "p. 1"}).status_code
        == 422
    )
    assert (
        paid.post(
            "/api/v1/notes", json={"kind": "draft", "body": "", "external_location": "p. 1"}
        ).status_code
        == 422
    )
    assert (
        paid.post(
            f"/api/v1/documents/{source['id']}/highlights",
            json={
                "selected_text": "fake",
                "locator_json": {"passage_id": "p0", "start": 0, "end": 4},
            },
        ).status_code
        == 422
    )


def test_external_source_routes_require_subscription_csrf_and_ownership(app, client):
    assert client.post("/api/v1/documents/external", json={"title": "Book"}).status_code == 401
    user = register(client)
    assert client.post("/api/v1/documents/external", json={"title": "Book"}).status_code == 402
    grant(app, user["id"])
    csrf = client.headers.pop("X-XSRF-TOKEN")
    assert client.post("/api/v1/documents/external", json={"title": "Book"}).status_code == 419
    client.headers["X-XSRF-TOKEN"] = csrf
    source = external(client)
    note = client.post(
        "/api/v1/notes", json={"document_id": source["id"], "body": "Private idea"}
    ).json()
    with TestClient(app) as other:
        second = register(other, "other@example.test")
        grant(app, second["id"])
        assert other.get(f"/api/v1/documents/{source['id']}").status_code == 404
        assert (
            other.post(
                "/api/v1/notes",
                json={"document_id": source["id"], "body": "Foreign", "external_location": "p. 2"},
            ).status_code
            == 404
        )
        assert (
            other.patch(
                f"/api/v1/notes/{note['id']}",
                json={"version": note["version"], "body": "Foreign", "external_location": "p. 3"},
            ).status_code
            == 404
        )
        assert other.delete(f"/api/v1/documents/{source['id']}").status_code == 404
    with app.state.factory.begin() as db:
        subscription = db.scalar(select(Subscription).where(Subscription.user_id == user["id"]))
        subscription.ends_at = "2020-01-01T00:00:00Z"
    assert client.post("/api/v1/documents/external", json={"title": "Expired"}).status_code == 402
    assert client.get(f"/api/v1/documents/{source['id']}").status_code == 402
    assert (
        client.patch(
            f"/api/v1/notes/{note['id']}", json={"version": note["version"], "body": "Expired"}
        ).status_code
        == 402
    )
    with app.state.factory() as db:
        stored = db.scalar(select(Entity).where(Entity.id == note["id"]))
        assert stored.data["body"] == "Private idea"
