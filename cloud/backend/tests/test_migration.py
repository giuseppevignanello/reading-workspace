import hashlib
import json
import uuid

import pytest
from fastapi.testclient import TestClient

from workspace.db import User
from workspace.domain import rows
from workspace.legacy import import_legacy

from .conftest import grant, register


def snapshot(paid, records, files=None, workspace_id=None):
    batch_id = str(uuid.uuid4())
    manifest, staged = [], []
    for kind, local_id, payload in records:
        raw = json.dumps(payload, ensure_ascii=False)
        item = {
            "entity": kind,
            "local_id": local_id,
            "payload_hash": hashlib.sha256(raw.encode()).hexdigest(),
        }
        if files and local_id in files:
            item.update(
                file_hash=hashlib.sha256(files[local_id]).hexdigest(),
                file_size=len(files[local_id]),
            )
        manifest.append(item)
        staged.append({"entity": kind, "local_id": local_id, "payload_json": raw})
    result = paid.post(
        "/api/v1/migrations",
        json={
            "id": batch_id,
            "workspace_id": workspace_id or str(uuid.uuid4()),
            "manifest": manifest,
        },
    )
    assert result.status_code == 201, result.text
    if staged:
        result = paid.post(f"/api/v1/migrations/{batch_id}/records", json={"records": staged})
        assert result.status_code == 200, result.text
    return batch_id


def document(**extra):
    return {
        "title": "Local source",
        "type": "text",
        "captured_at": "2026-10-23T00:00:00Z",
        "extracted_text": "Hello 😀",
        "passages": [{"id": "p0", "type": "p", "text": "Hello 😀"}],
        "extraction_status": "ready",
        "reading_status": "unread",
        "archived": False,
        **extra,
    }


def test_empty_and_repeated_completion(paid):
    batch = snapshot(paid, [])
    first = paid.post(f"/api/v1/migrations/{batch}/complete")
    assert first.status_code == 200
    assert first.json() == paid.post(f"/api/v1/migrations/{batch}/complete").json()
    assert first.json()["status"] == "completed"


def test_mobile_original_and_keyset_sync_are_visible_to_web(app, paid):
    doc, progress = str(uuid.uuid4()), str(uuid.uuid4())
    original = b"original mobile data" + b"x" * (20 * 1024 * 1024)
    batch = snapshot(
        paid,
        [
            ("documents", doc, document(type="mobi", has_file=True)),
            (
                "reading_progress",
                progress,
                {
                    "document_id": doc,
                    "version": 0,
                    "progress_value": 0.6,
                    "position_data_json": {"passage_id": "p0", "fraction": 0.6},
                },
            ),
        ],
        {doc: original},
    )
    uploaded = paid.post(
        f"/api/v1/migrations/{batch}/files/{doc}", files={"file": ("source.mobi", original)}
    )
    assert uploaded.status_code == 200, uploaded.text
    result = paid.post(f"/api/v1/migrations/{batch}/complete")
    assert result.status_code == 200, result.text
    did = result.json()["mappings"]["documents"][doc]
    account = paid.get("/api/v1/me").json()
    session = paid.post(
        "/api/v1/auth/login",
        json={
            "email": account["email"],
            "password": "ReadingPassword123",
            "client": "mobile",
        },
    )
    assert session.status_code == 200, session.text
    saved = paid.get(f"/api/v1/documents/{did}/progress").json()
    assert saved["position_data_json"]["fraction"] == 0.6
    assert paid.get(f"/api/v1/documents/{did}/file").content == original
    for index in range(10):
        response = paid.post("/api/v1/notes", json={"body": f"Web note {index}"})
        assert response.status_code == 201, response.text
    with TestClient(app) as mobile:
        mobile.headers["Authorization"] = f"Bearer {session.json()['token']}"
        first = mobile.get("/api/v1/sync?after_id=0").json()
    assert first["next_after_id"]
    # Updating a first-page row past the cutoff must not skip the following row.
    note = first["notes"][0]
    assert (
        paid.patch(
            f"/api/v1/notes/{note['id']}", json={"version": note["version"], "body": "Edited"}
        ).status_code
        == 200
    )
    second = paid.get(
        "/api/v1/sync",
        params={"after_id": first["next_after_id"], "until": first["cursor"]},
    ).json()
    assert len(first["notes"] + second["notes"]) == 10
    assert second["next_after_id"] is None
    latest = paid.get("/api/v1/sync", params={"after_id": 0, "since": first["cursor"]}).json()
    assert [row["body"] for row in latest["notes"]] == ["Edited"]
    with TestClient(app) as free:
        register(free, "free-sync@example.test")
        assert free.get("/api/v1/sync?after_id=0").status_code == 402
        assert free.get(f"/api/v1/documents/{did}/file").status_code == 402


def test_complete_snapshot_requires_every_original_and_preserves_relationships(app, paid):
    doc, note, highlight, draft = [str(uuid.uuid4()) for _ in range(4)]
    key = str(uuid.uuid4())
    original = b"original bytes"
    payloads = [
        ("documents", doc, document(has_file=True, metadata_json={"unknown": "preserved"})),
        (
            "highlights",
            highlight,
            {
                "document_id": doc,
                "selected_text": "😀",
                "locator_json": {"passage_id": "p0", "start": 6, "end": 7},
                "color": "yellow",
            },
        ),
        (
            "notes",
            note,
            {
                "document_id": doc,
                "highlight_id": highlight,
                "body": "**A note**",
                "metadata_json": {"note_key": key},
            },
        ),
        (
            "notes",
            draft,
            {
                "body": "",
                "metadata_json": {
                    "kind": "draft",
                    "references": [{"note_key": key, "note_body": "**A note**"}],
                },
            },
        ),
    ]
    batch = snapshot(paid, payloads, {doc: original})
    assert paid.post(f"/api/v1/migrations/{batch}/complete").status_code == 409
    assert paid.get("/api/v1/documents").json()["total"] == 0
    bad = paid.post(
        f"/api/v1/migrations/{batch}/files/{doc}", files={"file": ("source.txt", b"wrong")}
    )
    assert bad.status_code == 422
    assert (
        paid.post(
            f"/api/v1/migrations/{batch}/files/{doc}", files={"file": ("source.txt", original)}
        ).status_code
        == 200
    )
    result = paid.post(f"/api/v1/migrations/{batch}/complete")
    assert result.status_code == 200, result.text
    value = result.json()
    did = value["mappings"]["documents"][doc]
    assert value["records"]["notes"][note]["document_id"] == did
    assert value["records"]["notes"][draft]["body"] == ""
    assert value["records"]["notes"][note]["metadata_json"]["note_key"] == key
    assert value["records"]["documents"][doc]["metadata_json"]["unknown"] == "preserved"
    assert paid.get(f"/api/v1/documents/{did}/file").content == original


def test_hash_rejection_atomic_rollback_and_batch_ownership(app, paid):
    doc, note = str(uuid.uuid4()), str(uuid.uuid4())
    batch = snapshot(
        paid,
        [
            ("documents", doc, document()),
            ("notes", note, {"document_id": str(uuid.uuid4()), "body": "missing relation"}),
        ],
    )
    assert paid.post(f"/api/v1/migrations/{batch}/complete").status_code == 422
    assert paid.get("/api/v1/documents").json()["total"] == 0
    assert (
        paid.post(
            f"/api/v1/migrations/{batch}/records",
            json={"records": [{"entity": "documents", "local_id": doc, "payload_json": "{}"}]},
        ).status_code
        == 422
    )
    with TestClient(app) as other:
        user = register(other, "other@example.test")
        grant(app, user["id"])
        assert other.get(f"/api/v1/migrations/{batch}").status_code == 404
        assert other.post(f"/api/v1/migrations/{batch}/complete").status_code == 404


def test_versions_tombstones_and_unchanged_cloud_snapshots(paid):
    doc, note = str(uuid.uuid4()), str(uuid.uuid4())
    workspace = str(uuid.uuid4())
    batch = snapshot(
        paid,
        [("documents", doc, document()), ("notes", note, {"document_id": doc, "body": "initial"})],
        workspace_id=workspace,
    )
    initial = paid.post(f"/api/v1/migrations/{batch}/complete").json()
    saved = initial["records"]["notes"][note]
    did = initial["mappings"]["documents"][doc]
    changed = paid.patch(
        f"/api/v1/notes/{saved['id']}", json={"version": saved["version"], "body": "remote edit"}
    )
    assert changed.status_code == 200
    batch = snapshot(
        paid,
        [
            ("documents", doc, document(remote_id=did, local_dirty=False)),
            (
                "notes",
                note,
                {
                    "document_id": doc,
                    "body": "stale local edit",
                    "remote_id": saved["id"],
                    "cloud_version": saved["version"],
                    "local_dirty": True,
                },
            ),
        ],
        workspace_id=workspace,
    )
    conflict = paid.post(f"/api/v1/migrations/{batch}/complete")
    assert conflict.status_code == 409
    assert conflict.json()["current"]["body"] == "remote edit"
    paid.delete(f"/api/v1/notes/{saved['id']}")
    batch = snapshot(
        paid,
        [
            ("documents", doc, document(remote_id=did, local_dirty=False)),
            (
                "notes",
                note,
                {"document_id": doc, "body": "old", "remote_id": saved["id"], "local_dirty": False},
            ),
        ],
        workspace_id=workspace,
    )
    result = paid.post(f"/api/v1/migrations/{batch}/complete")
    assert result.status_code == 200, result.text
    assert result.json()["records"]["notes"][note]["deleted_at"]
    assert paid.get("/api/v1/notes").json() == []


def test_legacy_import_dry_run_original_integrity_and_atomic_copy(app, tmp_path):
    import base64
    import hmac

    from cryptography.hazmat.primitives.ciphers import Cipher, algorithms, modes
    from cryptography.hazmat.primitives.padding import PKCS7
    from sqlalchemy import create_engine, text

    legacy = tmp_path / "previous.db"
    engine = create_engine("sqlite:///" + str(legacy))
    raw = b"Exact original binary\x00"
    key, iv = b"k" * 32, b"i" * 16
    pad = PKCS7(128).padder()
    padded = pad.update(raw) + pad.finalize()
    encryptor = Cipher(algorithms.AES(key), modes.CBC(iv)).encryptor()
    encrypted = encryptor.update(padded) + encryptor.finalize()
    encoded_iv = base64.b64encode(iv).decode()
    value = base64.b64encode(encrypted).decode()
    envelope = {
        "iv": encoded_iv,
        "value": value,
        "mac": hmac.new(key, (encoded_iv + value).encode(), hashlib.sha256).hexdigest(),
    }
    originals = tmp_path / "old-files"
    originals.mkdir()
    (originals / "source.enc").write_bytes(base64.b64encode(json.dumps(envelope).encode()))
    with engine.begin() as db:
        db.execute(
            text(
                "CREATE TABLE users (id INTEGER PRIMARY KEY, email TEXT, name TEXT, password TEXT)"
            )
        )
        db.execute(
            text(
                "INSERT INTO users VALUES(1, 'reader@example.test', 'Reader', 'old-password-hash')"
            )
        )
        db.execute(
            text(
                "CREATE TABLE documents (id INTEGER PRIMARY KEY, user_id INTEGER, title TEXT, type TEXT, file_storage_key TEXT, metadata_json TEXT)"
            )
        )
        db.execute(
            text("INSERT INTO documents VALUES(4, 1, 'Original', 'text', 'source.enc', :metadata)"),
            {"metadata": '{"keep":true}'},
        )
    old_key = "base64:" + base64.b64encode(key).decode()
    args = (app.state.factory, app.state.settings, "sqlite:///" + str(legacy), originals, old_key)
    assert import_legacy(*args)["executed"] is False
    with app.state.factory() as db:
        assert db.query(User).count() == 0
    assert import_legacy(*args, execute=True)["originals"] == 1
    with app.state.factory() as db:
        from workspace.storage import get_blob

        doc = rows(db, 1, "documents")[0]
        assert doc.data["metadata_json"]["keep"] is True
        assert get_blob(db, app.state.settings, 1, doc.data["file_storage_key"]) == raw
    with pytest.raises(ValueError, match="empty target"):
        import_legacy(*args, execute=True)
    assert (originals / "source.enc").exists()
    with engine.connect() as db:
        assert db.execute(text("SELECT count(*) FROM documents")).scalar() == 1
