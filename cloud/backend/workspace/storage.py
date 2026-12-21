import hashlib
import os
import uuid
from pathlib import Path

from cryptography.fernet import Fernet, InvalidToken

from .db import Blob
from .security import fail


def cipher(settings):
    if not settings.storage_key:
        fail(503, "Configure STORAGE_KEY before storing original files.")
    return Fernet(settings.storage_key.encode())


def put_blob(db, settings, user_id, content, *, maximum=20 * 1024 * 1024):
    if len(content) > maximum:
        fail(422, f"Files must be at most {maximum // (1024 * 1024)} MiB.")
    key = str(uuid.uuid4()) + ".enc"
    folder = Path(settings.storage_path)
    folder.mkdir(parents=True, exist_ok=True, mode=0o700)
    target = folder / key
    # Random immutable object names make retries safe. Unreferenced objects can be cleaned after backup review.
    encrypted = cipher(settings).encrypt(content)
    with target.open("xb") as output:
        os.chmod(target, 0o600)
        output.write(encrypted)
    db.add(
        Blob(
            key=key, user_id=user_id, sha256=hashlib.sha256(content).hexdigest(), size=len(content)
        )
    )
    db.flush()
    return key


def get_blob(db, settings, user_id, key):
    blob = db.get(Blob, key)
    if not blob or blob.user_id != user_id:
        fail(404, "Original unavailable.")
    try:
        content = cipher(settings).decrypt((Path(settings.storage_path) / blob.key).read_bytes())
    except (OSError, ValueError, InvalidToken):
        fail(503, "Original unavailable; restore storage and encryption key.")
    if hashlib.sha256(content).hexdigest() != blob.sha256:
        fail(503, "Original integrity check failed.")
    return content
