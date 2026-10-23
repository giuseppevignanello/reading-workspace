"""Explicit, dry-run by default cloud retention; never touches a mobile workspace."""

from datetime import UTC, datetime, timedelta
from pathlib import Path

from sqlalchemy import delete, select

from .billing import entitlement
from .db import Batch, Blob, Entity, Identity, Job, Operation, Subscription, User, lock_user
from .security import timestamp


def purge_expired(factory, settings, execute=False, at=None):
    at = at or datetime.now(UTC)
    eligible, deleted_keys = [], []
    with factory.begin() as db:
        for uid in list(db.scalars(select(User.id).order_by(User.id))):
            lock_user(db, uid)
            if entitlement(db, uid, settings)["active"]:
                continue
            periods = list(db.scalars(select(Subscription).where(Subscription.user_id == uid)))
            if not periods or max(timestamp(s.ends_at) for s in periods) + timedelta(days=90) > at:
                continue
            eligible.append(uid)
            if execute:
                deleted_keys.extend(db.scalars(select(Blob.key).where(Blob.user_id == uid)))
                for model in (Operation, Identity, Job, Batch, Entity, Blob):
                    db.execute(delete(model).where(model.user_id == uid))
    if execute:
        for key in deleted_keys:
            (Path(settings.storage_path) / key).unlink(missing_ok=True)
    return {"eligible_user_ids": eligible, "executed": execute, "deleted_files": len(deleted_keys)}
