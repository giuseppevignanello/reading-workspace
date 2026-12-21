"""Immutable full-snapshot staging and atomic cloud reconciliation."""

import copy
import hashlib
import json
import uuid

from sqlalchemy import select

from .db import Batch, Identity
from .domain import change, create, own, public, rows, soft_delete, validate
from .schemas import Manifest
from .security import fail, timestamp
from .storage import get_blob


def valid_uuid(value):
    try:
        return str(uuid.UUID(value))
    except (ValueError, TypeError, AttributeError):
        fail(422, "Expected a UUID.")


def status(batch):
    return {
        "id": batch.id,
        "status": batch.status,
        "result": batch.result,
        "received": [
            {
                "entity": value["entity"],
                "local_id": value["local_id"],
                "payload_hash": value["payload_hash"],
                "file_hash": value.get("file_hash"),
            }
            for value in batch.staged.values()
        ],
    }


def start(db, uid, payload):
    data = validate(Manifest, payload)
    valid_uuid(data["id"])
    valid_uuid(data["workspace_id"])
    entries = data["manifest"]
    keys = set()
    for entry in entries:
        valid_uuid(entry["local_id"])
        key = entry["entity"] + ":" + entry["local_id"]
        if key in keys:
            fail(422, "Duplicate manifest identity.")
        keys.add(key)
        if entry.get("file_hash") and (
            entry["entity"] != "documents" or entry.get("file_size") is None
        ):
            fail(422, "Original files require a document and size.")
    batch = db.get(Batch, data["id"])
    if batch:
        if batch.user_id != uid:
            fail(404, "Migration unavailable.")
        if batch.workspace_id != data["workspace_id"] or batch.manifest != entries:
            fail(409, "Migration snapshot changed.")
    else:
        batch = Batch(
            id=data["id"],
            user_id=uid,
            workspace_id=data["workspace_id"],
            manifest=entries,
            staged={},
        )
        db.add(batch)
        db.flush()
    return batch


def owned(db, uid, batch_id):
    batch = db.scalar(
        select(Batch).where(Batch.id == batch_id, Batch.user_id == uid).with_for_update()
    )
    if not batch:
        fail(404, "Migration unavailable.")
    return batch


def validate_record(kind, payload):
    if not isinstance(payload, dict):
        fail(422, "Record must be a JSON object.")
    if kind == "documents":
        if (
            not isinstance(payload.get("title"), str)
            or not 1 <= len(payload["title"]) <= 255
            or payload.get("type") not in {"web_article", "pdf", "epub", "mobi", "text", "external"}
            or payload.get("extraction_status")
            not in {"queued", "processing", "ready", "partial", "failed", "unsupported"}
            or payload.get("reading_status") not in {"unread", "reading", "completed"}
            or type(payload.get("archived")) is not bool
        ):
            fail(422, "Invalid document snapshot.")
        timestamp(payload.get("captured_at"))
        text = payload.get("extracted_text") or ""
        passages = payload.get("passages") or []
        if (
            not isinstance(text, str)
            or len(text) > 2000000
            or not isinstance(passages, list)
            or len(passages) > 10000
        ):
            fail(422, "Document exceeds snapshot bounds.")
        ids = set()
        for p in passages:
            if (
                not isinstance(p, dict)
                or not isinstance(p.get("id"), str)
                or not isinstance(p.get("text"), str)
                or len(p["text"]) > 1000000
                or p["id"] in ids
                or p.get("type") not in {"p", "h1", "h2", "h3", "h4", "li", "blockquote"}
            ):
                fail(422, "Invalid source passage.")
            ids.add(p["id"])
    elif kind == "notes":
        body = payload.get("body")
        draft = payload.get("metadata_json", {}).get("kind") == "draft"
        if body is None and draft:
            body = ""
        if not isinstance(body, str) or len(body) > 100000 or (not draft and not body):
            fail(422, "Invalid note snapshot.")
        for ref in [payload.get("metadata_json", {})] + payload.get("metadata_json", {}).get(
            "references", []
        ):
            if ref.get("note_key"):
                valid_uuid(ref["note_key"])
    elif kind == "highlights":
        from .schemas import HighlightCreate

        validate(HighlightCreate, payload)
    elif kind == "reading_progress":
        from .schemas import Progress

        validate(Progress, {**payload, "version": payload.get("version", 0)})
    elif kind in {"collections", "tags"}:
        from .schemas import Group

        validate(Group, payload)
    else:
        fail(422, "Unsupported snapshot entity.")
    if payload.get("deleted_at"):
        timestamp(payload["deleted_at"])
    if kind in {"highlights", "reading_progress"} and payload.get("document_id") is None:
        fail(422, "A source relationship is required.")
    for field in ("document_id", "highlight_id"):
        if payload.get(field) is not None:
            valid_uuid(payload[field])
    for field in ("collection_ids", "tag_ids"):
        for value in payload.get(field) or []:
            valid_uuid(value)


def stage_records(db, batch, payload):
    if batch.status != "uploading":
        fail(409, "Migration already completed.")
    records = payload.get("records")
    if not isinstance(records, list) or not 1 <= len(records) <= 50:
        fail(422, "Upload one to fifty records.")
    staged = copy.deepcopy(batch.staged)
    for record in records:
        entry = next(
            (
                e
                for e in batch.manifest
                if e["entity"] == record.get("entity") and e["local_id"] == record.get("local_id")
            ),
            None,
        )
        raw = record.get("payload_json")
        if (
            not entry
            or not isinstance(raw, str)
            or len(raw) > 4000000
            or hashlib.sha256(raw.encode()).hexdigest() != entry["payload_hash"]
        ):
            fail(422, "Record hash does not match the manifest.")
        try:
            value = json.loads(raw)
        except (ValueError, RecursionError):
            fail(422, "Invalid record JSON.")
        validate_record(entry["entity"], value)
        if entry["entity"] == "documents" and value.get("has_file") and not entry.get("file_hash"):
            fail(422, "Original file is missing from manifest.")
        key = entry["entity"] + ":" + entry["local_id"]
        staged[key] = {
            **staged.get(key, {}),
            "entity": entry["entity"],
            "local_id": entry["local_id"],
            "payload_json": raw,
            "payload_hash": entry["payload_hash"],
        }
    batch.staged = staged


def complete(db, settings, batch):
    if batch.status == "completed":
        return batch.result
    if len(batch.staged) != len(batch.manifest):
        fail(409, "Migration incomplete. Local content must remain intact.")
    for entry in batch.manifest:
        value = batch.staged.get(entry["entity"] + ":" + entry["local_id"], {})
        if value.get("payload_hash") != entry["payload_hash"]:
            fail(409, "Record missing.")
        if entry.get("file_hash"):
            if value.get("file_hash") != entry["file_hash"] or not value.get("file_storage_key"):
                fail(409, "Original missing.")
            content = get_blob(db, settings, batch.user_id, value["file_storage_key"])
            if (
                len(content) != entry["file_size"]
                or hashlib.sha256(content).hexdigest() != entry["file_hash"]
            ):
                fail(409, "Original integrity check failed.")
    maps, records, entities = {}, {}, {}
    uid = batch.user_id

    def resolve(kind, value):
        if value is None:
            return None
        if value not in maps.get(kind, {}):
            fail(422, "Missing related snapshot record.")
        return maps[kind][value]

    for kind in ("collections", "tags", "documents", "highlights", "notes", "reading_progress"):
        maps[kind], records[kind], entities[kind] = {}, {}, {}
        for entry in (e for e in batch.manifest if e["entity"] == kind):
            local_id = entry["local_id"]
            staged = batch.staged[kind + ":" + local_id]
            payload = json.loads(staged["payload_json"])
            validate_record(kind, payload)
            identity = db.scalar(
                select(Identity).where(
                    Identity.user_id == uid,
                    Identity.workspace_id == batch.workspace_id,
                    Identity.kind == kind,
                    Identity.local_id == local_id,
                )
            )
            remote_id = identity.remote_id if identity else payload.get("remote_id")
            item = own(db, uid, kind, remote_id, True) if remote_id else None
            if kind == "reading_progress" and item is None:
                document_id = resolve("documents", payload.get("document_id"))
                item = next(
                    (
                        row
                        for row in rows(db, uid, kind, True)
                        if row.data["document_id"] == document_id
                    ),
                    None,
                )
            if item and item.id in maps[kind].values():
                fail(422, "Two records cannot overwrite one cloud identity.")
            skip = bool(item and (item.deleted_at or payload.get("local_dirty") is False))
            if (
                item
                and item.deleted_at
                and not payload.get("deleted_at")
                and payload.get("local_dirty")
            ):
                fail(
                    409,
                    "Cloud content was deleted.",
                    code="migration_conflict",
                    current=public(db, item),
                )
            if item and not skip and payload.get("cloud_version") != item.version:
                fail(
                    409,
                    "Cloud content changed. Local snapshot must be retained.",
                    code="migration_conflict",
                    current=public(db, item),
                )
            if not skip:
                # Preserve the full original snapshot separately; reject transport-controlled fields.
                data = {
                    k: copy.deepcopy(v)
                    for k, v in payload.items()
                    if k
                    not in {
                        "id",
                        "user_id",
                        "version",
                        "remote_id",
                        "cloud_version",
                        "local_dirty",
                        "has_file",
                        "file_storage_key",
                        "created_at",
                        "updated_at",
                        "deleted_at",
                        "tags",
                        "collections",
                    }
                }
                metadata = data.get("metadata_json") or {}
                metadata.update(
                    local_snapshot=copy.deepcopy(payload),
                    workspace_id=batch.workspace_id,
                    local_id=local_id,
                )
                data["metadata_json"] = metadata
                for field, related in [
                    ("document_id", "documents"),
                    ("highlight_id", "highlights"),
                ]:
                    if field in data:
                        data[field] = resolve(related, data[field])
                if kind == "notes":
                    data["body"] = data.get("body") or ""
                    if data.get("highlight_id"):
                        h = own(db, uid, "highlights", data["highlight_id"], True)
                        if data.get("document_id") not in {None, h.data["document_id"]}:
                            fail(422, "Mismatched note relationships.")
                        data["document_id"] = h.data["document_id"]
                    if metadata.get("kind") != "draft":
                        metadata.setdefault("note_key", str(uuid.uuid4()))
                        if any(
                            n.id != (item.id if item else None)
                            and n.data.get("metadata_json", {}).get("note_key")
                            == metadata["note_key"]
                            for n in rows(db, uid, "notes", True)
                        ):
                            fail(422, "Duplicate canonical note identity.")
                if kind == "documents":
                    data["collection_ids"] = [
                        resolve("collections", v) for v in payload.get("collection_ids") or []
                    ]
                    data["tag_ids"] = [resolve("tags", v) for v in payload.get("tag_ids") or []]
                    data["file_storage_key"] = staged.get("file_storage_key") or (
                        item.data.get("file_storage_key") if item else None
                    )
                if kind == "highlights":
                    doc = own(db, uid, "documents", data["document_id"], True)
                    loc = data["locator_json"]
                    passage = next(
                        (p for p in doc.data.get("passages", []) if p["id"] == loc["passage_id"]),
                        None,
                    )
                    metadata["locator_stale"] = (
                        not passage
                        or passage["text"][loc["start"] : loc["end"]] != data["selected_text"]
                    )
                if (
                    kind in {"collections", "tags"}
                    and not item
                    and any(r.data.get("name") == data["name"] for r in rows(db, uid, kind))
                ):
                    data["name"] = data["name"][:85] + " (" + local_id[:8] + ")"
                item = change(item, data) if item else create(db, uid, kind, data)
                if payload.get("created_at"):
                    item.created_at = timestamp(payload["created_at"]).isoformat()
                item.deleted_at = payload.get("deleted_at")
                if not identity:
                    db.add(
                        Identity(
                            user_id=uid,
                            workspace_id=batch.workspace_id,
                            kind=kind,
                            local_id=local_id,
                            remote_id=item.id,
                        )
                    )
            maps[kind][local_id] = item.id
            entities[kind][local_id] = item
    for item in entities.get("documents", {}).values():
        if item.deleted_at:
            deleted_at = item.deleted_at
            item.deleted_at = None
            soft_delete(db, uid, "documents", item.id)
            item.deleted_at = deleted_at
    db.flush()
    for kind, values in entities.items():
        records[kind] = {local_id: public(db, item) for local_id, item in values.items()}
    batch.status = "completed"
    batch.result = {
        "status": "completed",
        "workspace_id": batch.workspace_id,
        "mappings": maps,
        "records": records,
    }
    return batch.result
