"""Durable extraction worker. Run independently: python -m workspace.worker."""

import argparse
import time
from datetime import UTC, datetime, timedelta

from sqlalchemy import select

from .billing import entitlement
from .config import Settings
from .db import Job, database, lock_user, now
from .extraction import extract_article, extract_file
from .storage import get_blob


def run_one(factory, settings):
    from .domain import change, own

    with factory.begin() as db:
        job = db.scalar(
            select(Job)
            .where(Job.available_at <= now())
            .order_by(Job.id)
            .with_for_update(skip_locked=True)
            .limit(1)
        )
        if not job:
            return False
        lock_user(db, job.user_id)
        document = own(db, job.user_id, "documents", job.document_id, True)
        if document.deleted_at:
            db.delete(job)
            return True
        if not entitlement(db, job.user_id, settings)["active"]:
            change(
                document,
                {"extraction_status": "failed", "extraction_error_code": "subscription_required"},
            )
            db.delete(job)
            return True
        try:
            change(document, {"extraction_status": "processing"})
            data = (
                extract_article(document.data["original_url"])
                if document.data["type"] == "web_article"
                else extract_file(
                    get_blob(db, settings, job.user_id, document.data["file_storage_key"]),
                    document.data["type"],
                )
            )
            change(document, data)
            db.delete(job)
        except Exception:  # noqa: BLE001 - parser/plugin failures must retain the durable source
            # Do not persist provider text, URLs, file paths or parser diagnostics.
            job.attempts += 1
            if job.attempts >= 3:
                change(
                    document,
                    {"extraction_status": "failed", "extraction_error_code": "extraction_failed"},
                )
                db.delete(job)
            else:
                change(
                    document,
                    {"extraction_status": "queued", "extraction_error_code": "extraction_retry"},
                )
                job.available_at = (
                    datetime.now(UTC) + timedelta(seconds=10 * job.attempts)
                ).isoformat()
    return True


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--once", action="store_true")
    args = parser.parse_args()
    settings = Settings()
    settings.validate()
    _, factory = database(settings.database_url)
    while True:
        found = run_one(factory, settings)
        if args.once:
            return
        if not found:
            time.sleep(2)


if __name__ == "__main__":
    main()
