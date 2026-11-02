import copy
import hashlib
import uuid

from pydantic import ValidationError
from sqlalchemy import select

from .db import Entity, Job, now
from .extraction import normalize_url
from .schemas import (
    Capture,
    DocumentUpdate,
    ExternalSource,
    Group,
    HighlightCreate,
    NoteCreate,
    Progress,
)
from .security import fail

KINDS = ("documents", "notes", "highlights", "reading_progress", "collections", "tags")


def validate(model, value):
    try:
        return model.model_validate(value).model_dump(exclude_unset=True)
    except ValidationError as error:
        fail(
            422,
            "Invalid input.",
            errors={str(e["loc"][0]) if e["loc"] else "input": [e["msg"]] for e in error.errors()},
        )


def rows(db, uid, kind, deleted=False):
    query = select(Entity).where(Entity.user_id == uid, Entity.kind == kind)
    if not deleted:
        query = query.where(Entity.deleted_at.is_(None))
    return list(db.scalars(query.order_by(Entity.id)))


def own(db, uid, kind, entity_id, deleted=False):
    item = db.scalar(
        select(Entity)
        .where(Entity.id == entity_id, Entity.kind == kind, Entity.user_id == uid)
        .with_for_update()
    )
    if item is None or (item.deleted_at and not deleted):
        fail(404, "Resource unavailable.")
    return item


def public(db, item, full=True):
    data = copy.deepcopy(item.data)
    data.pop("file_storage_key", None)
    if item.kind == "documents":
        data["has_file"] = bool(item.data.get("file_storage_key")) and not item.deleted_at
        for kind in ("collections", "tags"):
            data[kind] = [
                public(db, group)
                for group in rows(db, item.user_id, kind)
                if group.id
                in data.get("collection_ids" if kind == "collections" else "tag_ids", [])
            ]
        if not full:
            data.pop("passages", None)
            data.pop("extracted_text", None)
    return {
        **data,
        "id": item.id,
        "user_id": item.user_id,
        "version": item.version,
        "created_at": item.created_at,
        "updated_at": item.updated_at,
        "deleted_at": item.deleted_at,
    }


def create(db, uid, kind, data):
    item = Entity(user_id=uid, kind=kind, data=copy.deepcopy(data))
    db.add(item)
    db.flush()
    return item


def change(item, data=None):
    item.data = {**item.data, **(data or {})}
    item.version += 1
    item.updated_at = now()
    return item


def version(db, item, payload):
    v = payload.get("version")
    if type(v) is not int or v < 0:
        fail(422, "A nonnegative integer version is required.")
    if v != item.version:
        fail(409, "This item changed. Your edit has not been discarded.", current=public(db, item))


def selection(document, data):
    loc = data.get("locator_json")
    if not isinstance(loc, dict):
        fail(422, "Source locator required.")
    passage = next(
        (p for p in document.data.get("passages", []) if p["id"] == loc.get("passage_id")), None
    )
    start, end = loc.get("start"), loc.get("end")
    if (
        not passage
        or type(start) is not int
        or type(end) is not int
        or start < 0
        or end <= start
        or end > len(passage["text"])
        or passage["text"][start:end] != data.get("selected_text")
    ):
        fail(422, "Selection does not match the source.")
    return {**loc, "content_hash": document.data.get("content_hash")}


def assignments(db, uid, data):
    result = {}
    if "collection_ids" in data and data["collection_ids"] is not None:
        for key in data["collection_ids"]:
            own(db, uid, "collections", key)
        result["collection_ids"] = list(dict.fromkeys(data["collection_ids"]))
    if "tags" in data and data["tags"] is not None:
        ids = []
        for name in data["tags"]:
            ids.append(group(db, uid, "tags", {"name": name}).id)
        result["tag_ids"] = list(dict.fromkeys(ids))
    return result


def group(db, uid, kind, payload, entity_id=None):
    data = validate(Group, payload)
    data["name"] = data["name"].strip()
    if not data["name"]:
        fail(422, "A name is required.")
    old = next(
        (r for r in rows(db, uid, kind) if r.data["name"] == data["name"] and r.id != entity_id),
        None,
    )
    if old:
        if kind == "tags" and entity_id is None:
            return old
        fail(422, "This name is already in use.")
    if entity_id is not None:
        return change(own(db, uid, kind, entity_id), data)
    return create(db, uid, kind, data)


def capture(db, uid, payload):
    data = validate(Capture, payload)
    url = normalize_url(data["url"])
    hash_value = hashlib.sha256(url.encode()).hexdigest()
    existing = next(
        (r for r in rows(db, uid, "documents", True) if r.data.get("url_hash") == hash_value), None
    )
    assigned = assignments(db, uid, data)
    if existing:
        if existing.deleted_at:
            existing.deleted_at = None
            change(existing, {"extraction_status": "queued"})
            db.add(Job(user_id=uid, document_id=existing.id))
        if assigned:
            change(existing, assigned)
        return existing, False
    item = create(
        db,
        uid,
        "documents",
        {
            "title": data.get("title") or url.split("/")[2],
            "type": "web_article",
            "original_url": data["url"],
            "canonical_url": url,
            "url_hash": hash_value,
            "captured_at": now(),
            "extraction_status": "queued",
            "reading_status": "unread",
            "archived": False,
            "passages": [],
            **assigned,
        },
    )
    db.add(Job(user_id=uid, document_id=item.id))
    return item, True


def update_document(db, uid, entity_id, payload):
    data = validate(DocumentUpdate, payload)
    item = own(db, uid, "documents", entity_id)
    version(db, item, data)
    assigned = assignments(db, uid, data)
    return change(
        item,
        {
            **{
                k: v
                for k, v in data.items()
                if k not in {"version", "tags", "collection_ids"} and v is not None
            },
            **assigned,
        },
    )


def create_external_source(db, uid, payload):
    data = validate(ExternalSource, payload)
    return create(
        db,
        uid,
        "documents",
        {
            "type": "external",
            "title": data["title"].strip(),
            "author": data.get("author", "").strip(),
            "metadata_json": {
                "citation": data.get("citation", "").strip(),
                "source_uuid": str(uuid.uuid4()),
            },
            "captured_at": now(),
            "reading_status": "unread",
            "archived": False,
        },
    )


def create_note(db, uid, payload):
    data = validate(NoteCreate, payload)
    draft = data.pop("kind", None) == "draft"
    if draft and any(
        data.get(k) is not None
        for k in (
            "document_id",
            "highlight_id",
            "locator_json",
            "selected_text",
            "external_location",
        )
    ):
        fail(422, "Drafts cannot be source annotations.")
    if not draft and not (data.get("body") or "").strip():
        fail(422, "A note needs text.")
    document = own(db, uid, "documents", data["document_id"]) if data.get("document_id") else None
    if data.get("highlight_id"):
        highlight = own(db, uid, "highlights", data["highlight_id"])
        if document and document.id != highlight.data["document_id"]:
            fail(422, "Highlight belongs to another document.")
        document = own(db, uid, "documents", highlight.data["document_id"])
        data["document_id"] = document.id
    metadata = {"kind": "draft", "references": []} if draft else {"note_key": str(uuid.uuid4())}
    if document and document.data.get("type") == "external":
        if any(data.get(k) is not None for k in ("locator_json", "selected_text", "highlight_id")):
            fail(422, "External sources cannot have passage anchors.")
        metadata["source_reference"] = {
            "kind": "external",
            "source_uuid": document.data["metadata_json"]["source_uuid"],
            "title": document.data["title"],
            "author": document.data.get("author", ""),
            "citation": document.data["metadata_json"].get("citation", ""),
            "location": (data.get("external_location") or "").strip(),
        }
    elif data.get("external_location") is not None:
        fail(422, "Manual locations require an external source.")
    elif data.get("locator_json"):
        if not document:
            fail(422, "A passage note needs a source.")
        loc = selection(document, data)
        metadata["source_reference"] = {
            "title": document.data["title"],
            "original_url": document.data.get("original_url"),
            "content_hash": document.data.get("content_hash"),
            "locator_json": loc,
            "quoted_text": data.get("selected_text"),
        }
    data.pop("external_location", None)
    data.pop("locator_json", None)
    data.pop("selected_text", None)
    return create(
        db, uid, "notes", {**data, "body": data.get("body") or "", "metadata_json": metadata}
    )


def adopt_legacy(db, uid, note):
    source = note.data.get("metadata_json", {}).get("source_reference")
    if not source:
        return

    def matches(ref, candidate):
        other = candidate.data.get("metadata_json", {}).get("source_reference", {})
        return candidate.data.get("body") == ref.get("note_body") and all(
            other.get(k) == ref.get(k)
            for k in ("title", "original_url", "content_hash", "quoted_text", "locator_json")
        )

    candidates = [n for n in rows(db, uid, "notes") if n.data.get("document_id")]
    for draft in rows(db, uid, "notes"):
        meta = copy.deepcopy(draft.data.get("metadata_json", {}))
        changed = False
        for ref in meta.get("references", []):
            if ref.get("note_key") or ref.get("historical_only") or not matches(ref, note):
                continue
            if sum(matches(ref, n) for n in candidates) == 1:
                ref.update(note_key=note.data["metadata_json"]["note_key"], legacy_embedded=True)
            else:
                ref["historical_only"] = True
            changed = True
        if changed:
            change(draft, {"metadata_json": meta})


def update_note(db, uid, entity_id, payload):
    item = own(db, uid, "notes", entity_id)
    version(db, item, payload)
    draft = item.data.get("metadata_json", {}).get("kind") == "draft"
    body = payload.get("body")
    if (
        not isinstance(body, str)
        or len(body) > 100000
        or (not draft and not body.strip())
        or (not draft and "title" in payload)
    ):
        fail(422, "Invalid note content.")
    if not draft:
        adopt_legacy(db, uid, item)
    data = {"body": body}
    if "external_location" in payload:
        location = payload["external_location"]
        metadata = copy.deepcopy(item.data.get("metadata_json", {}))
        if (
            not isinstance(location, str)
            or len(location) > 255
            or metadata.get("source_reference", {}).get("kind") != "external"
        ):
            fail(422, "Invalid external source location.")
        metadata["source_reference"]["location"] = location.strip()
        data["metadata_json"] = metadata
    if draft:
        metadata = copy.deepcopy(item.data.get("metadata_json", {}))
        metadata.setdefault("legacy_body", item.data.get("body", ""))
        data["metadata_json"] = metadata
        if "title" in payload:
            title = payload["title"]
            if title is not None and (not isinstance(title, str) or len(title) > 255):
                fail(422, "Invalid title.")
            data["title"] = title
    return change(item, data)


def append_note(db, uid, entity_id, payload):
    draft = own(db, uid, "notes", entity_id)
    version(db, draft, payload)
    note = own(db, uid, "notes", payload.get("note_id"))
    if draft.data.get("metadata_json", {}).get("kind") != "draft" or not note.data.get(
        "document_id"
    ):
        fail(422, "Choose a source note and a writing document.")
    doc = own(db, uid, "documents", note.data["document_id"])
    metadata = copy.deepcopy(draft.data["metadata_json"])
    ref = copy.deepcopy(
        note.data.get("metadata_json", {}).get("source_reference")
        or {
            "title": doc.data["title"],
            "original_url": doc.data.get("original_url"),
            "content_hash": doc.data.get("content_hash"),
        }
    )
    ref.pop("quoted_text", None)
    ref.update(note_key=note.data["metadata_json"]["note_key"], note_body=note.data["body"])
    if not any(r.get("note_key") == ref["note_key"] for r in metadata.get("references", [])):
        metadata.setdefault("references", []).append(ref)
        change(draft, {"metadata_json": metadata})
    return draft


def duplicate_note(db, uid, entity_id, payload):
    note = own(db, uid, "notes", entity_id)
    version(db, note, payload)
    if note.data.get("metadata_json", {}).get("kind") == "draft":
        fail(422, "Choose a source note.")
    draft = None
    if any(k in payload for k in ("draft_id", "draft_version", "reference_index")):
        if not all(
            type(payload.get(k)) is int for k in ("draft_id", "draft_version", "reference_index")
        ):
            fail(422, "All destination fields are required.")
        draft = own(db, uid, "notes", payload["draft_id"])
        version(db, draft, {"version": payload["draft_version"]})
        refs = draft.data.get("metadata_json", {}).get("references", [])
        index = payload["reference_index"]
        if (
            draft.data.get("metadata_json", {}).get("kind") != "draft"
            or not 0 <= index < len(refs)
            or refs[index].get("note_key") != note.data["metadata_json"]["note_key"]
        ):
            fail(422, "Attachment does not match the note.")
    adopt_legacy(db, uid, note)
    data = copy.deepcopy(note.data)
    data["metadata_json"]["note_key"] = str(uuid.uuid4())
    duplicate = create(db, uid, "notes", data)
    if draft:
        metadata = copy.deepcopy(draft.data["metadata_json"])
        metadata["references"][payload["reference_index"]]["note_key"] = duplicate.data[
            "metadata_json"
        ]["note_key"]
        change(draft, {"metadata_json": metadata})
    return {"note": public(db, duplicate), "draft": public(db, draft) if draft else None}


def create_highlight(db, uid, entity_id, payload):
    data = validate(HighlightCreate, payload)
    doc = own(db, uid, "documents", entity_id)
    data["locator_json"] = selection(doc, data)
    return create(db, uid, "highlights", {**data, "document_id": doc.id})


def update_highlight(db, uid, entity_id, payload):
    item = own(db, uid, "highlights", entity_id)
    version(db, item, payload)
    data = {k: v for k, v in payload.items() if k in {"color", "note_text"}}
    if "color" in data and data["color"] not in {"yellow", "green", "blue", "pink"}:
        fail(422, "Invalid color.")
    if data.get("note_text") is not None and (
        not isinstance(data["note_text"], str) or len(data["note_text"]) > 100000
    ):
        fail(422, "Invalid highlight note.")
    return change(item, data)


def progress(db, uid, document_id, payload=None):
    doc = own(db, uid, "documents", document_id)
    item = next(
        (r for r in rows(db, uid, "reading_progress") if r.data["document_id"] == document_id), None
    )
    if payload is None:
        return (
            public(db, item)
            if item
            else {"version": 0, "progress_value": 0, "position_data_json": {}}
        )
    data = validate(Progress, payload)
    position = data["position_data_json"]
    if "passage_id" in position and not any(
        p["id"] == position["passage_id"] for p in doc.data.get("passages", [])
    ):
        fail(422, "Reading position does not match the source.")
    if "page" in position and (type(position["page"]) is not int or position["page"] < 1):
        fail(422, "Invalid page.")
    if item:
        version(db, item, data)
    elif data["version"] != 0:
        fail(409, "Progress changed.")
    data.pop("version")
    data["document_id"] = document_id
    item = change(item, data) if item else create(db, uid, "reading_progress", data)
    change(doc, {"reading_status": "completed" if data["progress_value"] >= 1 else "reading"})
    return public(db, item)


def soft_delete(db, uid, kind, entity_id):
    item = own(db, uid, kind, entity_id)
    if kind == "documents":
        for child_kind in ("notes", "highlights", "reading_progress"):
            for child in rows(db, uid, child_kind):
                if child.data.get("document_id") == item.id:
                    soft_delete(db, uid, child_kind, child.id)
    if kind == "notes" and item.data.get("metadata_json", {}).get("kind") != "draft":
        adopt_legacy(db, uid, item)
    item.deleted_at = now()
    change(item)
    # Blobs remain recoverable under retention; ordinary downloads reject tombstones.
    return item
