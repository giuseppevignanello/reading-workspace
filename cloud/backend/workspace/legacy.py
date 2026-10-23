"""Read-only import of a previous relational workspace, preserving source storage."""

import base64
import hashlib
import hmac
import json
import uuid
from datetime import date, datetime
from pathlib import Path

from cryptography.hazmat.primitives.ciphers import Cipher, algorithms, modes
from cryptography.hazmat.primitives.padding import PKCS7
from sqlalchemy import MetaData, Table, create_engine, select, text

from .db import Identity, Subscription, User, lock_user
from .domain import KINDS, change, create
from .storage import put_blob


def decrypt_original(raw, key):
    key = base64.b64decode(key[7:]) if key.startswith("base64:") else key.encode()
    envelope = json.loads(base64.b64decode(raw))
    iv = base64.b64decode(envelope["iv"])
    value = base64.b64decode(envelope["value"])
    if envelope.get("tag"):
        decryptor = Cipher(
            algorithms.AES(key), modes.GCM(iv, base64.b64decode(envelope["tag"]))
        ).decryptor()
        return decryptor.update(value) + decryptor.finalize()
    expected = hmac.new(
        key, (envelope["iv"] + envelope["value"]).encode(), hashlib.sha256
    ).hexdigest()
    if not hmac.compare_digest(expected, envelope.get("mac", "")):
        raise ValueError("Original integrity verification failed.")
    decryptor = Cipher(algorithms.AES(key), modes.CBC(iv)).decryptor()
    padded = decryptor.update(value) + decryptor.finalize()
    unpad = PKCS7(128).unpadder()
    return unpad.update(padded) + unpad.finalize()


def serial(value):
    if isinstance(value, (datetime, date)):
        return value.isoformat()
    if isinstance(value, uuid.UUID):
        return str(value)
    if isinstance(value, bytes):
        return {"base64": base64.b64encode(value).decode()}
    raise TypeError(type(value).__name__)


def import_legacy(factory, settings, source_url, original_root, old_key, execute=False):
    """Import into an empty target, atomically, after validating every original."""
    engine = create_engine(source_url)
    metadata = MetaData()
    from sqlalchemy import inspect

    names = inspect(engine).get_table_names()
    if "users" not in names:
        raise ValueError("Source does not contain the expected workspace schema.")
    wanted = [
        "users",
        *KINDS,
        "subscriptions",
        "ai_conversations",
        "ai_messages",
        "document_collection",
        "document_tag",
        "collection_document",
        "tag_document",
        "migration_batches",
        "migration_records",
        "cloud_identities",
        "sync_operations",
    ]
    source = {}
    with engine.connect() as connection:
        if engine.dialect.name == "postgresql":
            connection.execute(text("SET TRANSACTION READ ONLY"))
        elif engine.dialect.name == "sqlite":
            connection.execute(text("PRAGMA query_only=ON"))
        for name in wanted:
            if name in names:
                table = Table(name, metadata, autoload_with=connection)
                source[name] = [dict(row) for row in connection.execute(select(table)).mappings()]
    # JSON columns in old SQLite databases may be returned as strings.
    for records in source.values():
        for row in records:
            for key, value in list(row.items()):
                if isinstance(value, str) and (
                    key.endswith("_json")
                    or key in {"passages", "document_ids", "citations", "manifest", "result"}
                ):
                    try:
                        row[key] = json.loads(value)
                    except ValueError:
                        pass
    originals = {}
    root = Path(original_root).resolve()
    for table in ("documents", "migration_records"):
        for row in source.get(table, []):
            key = row.get("file_storage_key")
            if key and key not in originals:
                path = (root / key).resolve()
                if not path.is_relative_to(root):
                    raise ValueError("Unsafe original path.")
                originals[key] = decrypt_original(path.read_bytes(), old_key)
    report = {
        "users": len(source["users"]),
        "records": sum(len(source.get(k, [])) for k in KINDS),
        "originals": len(originals),
        "executed": execute,
    }
    with factory.begin() as db:
        if db.scalar(select(User.id).limit(1)):
            raise ValueError("Import requires an empty target; no existing data was changed.")
        if not execute:
            return report
        maps = {}
        for row in source["users"]:
            user = User(
                id=row["id"],
                name=row["name"],
                email=row["email"],
                password=row["password"],
                locale=row.get("locale") or "en",
                ai_consent=bool(row.get("ai_consent")),
                stripe_customer=row.get("stripe_customer_id"),
            )
            db.add(user)
        db.flush()
        blob_keys = {}
        for kind in (
            "collections",
            "tags",
            "documents",
            "highlights",
            "notes",
            "reading_progress",
            "ai_conversations",
            "ai_messages",
        ):
            maps[kind] = {}
            for original in source.get(kind, []):
                row = json.loads(json.dumps(original, default=serial))
                uid = row["user_id"]
                lock_user(db, uid)
                data = {
                    k: v
                    for k, v in row.items()
                    if k
                    not in {
                        "id",
                        "user_id",
                        "version",
                        "created_at",
                        "updated_at",
                        "deleted_at",
                        "search_vector",
                    }
                }
                for field, related in [
                    ("document_id", "documents"),
                    ("highlight_id", "highlights"),
                    ("conversation_id", "ai_conversations"),
                ]:
                    if data.get(field) is not None:
                        data[field] = maps[related][data[field]]
                if data.get("document_ids"):
                    data["document_ids"] = [maps["documents"][v] for v in data["document_ids"]]
                for citation in data.get("citations") or []:
                    if citation.get("document_id"):
                        citation["document_id"] = maps["documents"][citation["document_id"]]
                if data.get("file_storage_key"):
                    old = data["file_storage_key"]
                    if (uid, old) not in blob_keys:
                        blob_keys[(uid, old)] = put_blob(db, settings, uid, originals[old])
                    data["file_storage_key"] = blob_keys[(uid, old)]
                if kind == "notes":
                    meta = data.get("metadata_json") or {}
                    if meta.get("kind") != "draft":
                        meta.setdefault("note_key", str(uuid.uuid4()))
                    data["metadata_json"] = meta
                data.setdefault("metadata_json", {})
                if data["metadata_json"] is None:
                    data["metadata_json"] = {}
                data["metadata_json"]["legacy_id"] = row["id"]
                item = create(db, uid, kind, data)
                item.version = row.get("version") or 1
                item.created_at = row.get("created_at") or item.created_at
                item.updated_at = row.get("updated_at") or item.updated_at
                item.deleted_at = row.get("deleted_at")
                maps[kind][row["id"]] = item.id
        for kind, names_to_try in [
            ("collections", ("document_collection", "collection_document")),
            ("tags", ("document_tag", "tag_document")),
        ]:
            field = "collection_id" if kind == "collections" else "tag_id"
            for table in names_to_try:
                for row in source.get(table, []):
                    from .db import Entity

                    source_doc = next(
                        v for v in source["documents"] if v["id"] == row["document_id"]
                    )
                    lock_user(db, source_doc["user_id"])
                    item = db.get(Entity, maps["documents"][row["document_id"]])
                    target = "collection_ids" if kind == "collections" else "tag_ids"
                    change(item, {target: item.data.get(target, []) + [maps[kind][row[field]]]})
        for row in source.get("cloud_identities", []):
            uid = row["user_id"]
            lock_user(db, uid)
            remote = maps.get(row["entity"], {}).get(row["remote_id"])
            if remote is not None:
                db.add(
                    Identity(
                        user_id=uid,
                        workspace_id=str(row["workspace_id"]),
                        kind=row["entity"],
                        local_id=str(row["local_id"]),
                        remote_id=remote,
                    )
                )
        for row in source.get("subscriptions", []):
            lock_user(db, row["user_id"])
            fields = {
                k: row[k]
                for k in (
                    "user_id",
                    "provider",
                    "external_id",
                    "kind",
                    "status",
                    "starts_at",
                    "ends_at",
                    "cancel_at_period_end",
                    "event_version",
                )
            }
            fields["starts_at"] = str(fields["starts_at"])
            fields["ends_at"] = str(fields["ends_at"])
            db.add(Subscription(**fields))
        # Preserve all staging records and unknown metadata as encrypted recovery archives.
        for user_row in source["users"]:
            uid = user_row["id"]
            lock_user(db, uid)
            snapshot = {
                k: [
                    r
                    for r in values
                    if r.get("user_id", r.get("id") if k == "users" else None) == uid
                ]
                for k, values in source.items()
            }
            snapshot.get("users", [{}])[0].pop("password", None)
            archive = json.dumps(
                {
                    "tables": snapshot,
                    "id_mappings": {
                        kind: {
                            str(row["id"]): maps[kind][row["id"]]
                            for row in source.get(kind, [])
                            if row.get("user_id") == uid
                        }
                        for kind in maps
                    },
                },
                default=serial,
                ensure_ascii=False,
            ).encode()
            # Large archives are split without dropping any records.
            chunks = [
                archive[i : i + 19 * 1024 * 1024] for i in range(0, len(archive), 19 * 1024 * 1024)
            ]
            for index, chunk in enumerate(chunks):
                key = put_blob(db, settings, uid, chunk)
                create(
                    db,
                    uid,
                    "legacy_recovery",
                    {"file_storage_key": key, "part": index, "parts": len(chunks)},
                )
            for row in source.get("migration_records", []):
                if row.get("user_id") == uid and row.get("file_storage_key"):
                    old = row["file_storage_key"]
                    key = blob_keys.get((uid, old)) or put_blob(db, settings, uid, originals[old])
                    create(
                        db, uid, "legacy_recovery", {"file_storage_key": key, "original_key": old}
                    )
        if db.bind.dialect.name == "postgresql":
            db.execute(
                text(
                    "SELECT setval(pg_get_serial_sequence('rw_users', 'id'), (SELECT coalesce(max(id), 1) FROM rw_users))"
                )
            )
    return report
