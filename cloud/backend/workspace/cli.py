import argparse
import json
import os
from datetime import UTC, datetime, timedelta

from sqlalchemy import select

from .billing import save_subscription
from .config import Settings
from .db import Subscription, User, database, lock_user


def main():
    parser = argparse.ArgumentParser()
    commands = parser.add_subparsers(dest="command", required=True)
    commands.add_parser("key")
    grant = commands.add_parser("grant", help="Grant Premium to an existing web account locally")
    grant.add_argument("email")
    grant.add_argument("--days", type=int, default=30)
    grant.add_argument("--kind", choices=["trial", "promotional"], default="trial")
    grant.add_argument(
        "--production", action="store_true", help="Grant on the configured production database"
    )
    legacy = commands.add_parser("import-legacy")
    legacy.add_argument("--originals", required=True)
    legacy.add_argument("--execute", action="store_true")
    purge = commands.add_parser("purge")
    purge.add_argument("--execute", action="store_true")
    args = parser.parse_args()
    if args.command == "key":
        from cryptography.fernet import Fernet

        print(Fernet.generate_key().decode())
        return
    settings = Settings()
    settings.validate()
    _, factory = database(settings.database_url)
    if args.command == "purge":
        from .retention import purge_expired

        print(json.dumps(purge_expired(factory, settings, args.execute)))
        return
    if args.command == "grant":
        expected = {"production"} if args.production else {"local", "testing"}
        if settings.environment not in expected or not 1 <= args.days <= 365:
            parser.error(
                "Use --production only with APP_ENV=production. Grant duration is 1–365 days."
            )
        with factory.begin() as db:
            email = args.email.strip().lower()
            user = db.scalar(select(User).where(User.email == email))
            if not user:
                parser.error("Register the account first.")
            lock_user(db, user.id)
            old = db.scalar(
                select(Subscription).where(
                    Subscription.provider == "manual", Subscription.external_id == str(user.id)
                )
            )
            start = datetime.now(UTC)
            end = start + timedelta(days=args.days)
            save_subscription(
                db,
                {
                    "user_id": user.id,
                    "provider": "manual",
                    "external_id": str(user.id),
                    "kind": args.kind,
                    "status": "trialing" if args.kind == "trial" else "active",
                    "starts_at": start.isoformat(),
                    "ends_at": end.isoformat(),
                    "cancel_at_period_end": True,
                    "event_version": old.event_version + 1 if old else 1,
                },
            )
        print(f"Premium access granted to {email} through {end:%Y-%m-%d %H:%M UTC}.")
    elif args.command == "import-legacy":
        from .legacy import import_legacy

        source = os.environ.get("LEGACY_DATABASE_URL")
        key = os.environ.get("LEGACY_STORAGE_KEY")
        if not source or not key:
            parser.error("Set LEGACY_DATABASE_URL and LEGACY_STORAGE_KEY in the environment.")
        result = import_legacy(factory, settings, source, args.originals, key, args.execute)
        print(json.dumps(result))


if __name__ == "__main__":
    main()
