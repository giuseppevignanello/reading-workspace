import subprocess
import sys
from pathlib import Path

from fastapi.testclient import TestClient

from workspace.db import Subscription

from .conftest import register


def test_premium_grant_activates_only_the_matching_existing_account(app, client, monkeypatch):
    reader = register(client)
    assert client.get("/api/v1/sync").status_code == 402
    with TestClient(app) as other:
        register(other, "other@example.test")
        monkeypatch.setenv("DATABASE_URL", app.state.settings.database_url)
        monkeypatch.setenv("APP_ENV", "testing")

        def grant(email):
            return subprocess.run(
                [sys.executable, "-m", "workspace.cli", "grant", email, "--kind", "promotional"],
                cwd=Path(__file__).resolve().parents[1],
                check=False,
                capture_output=True,
                text=True,
            )

        missing = grant("missing@example.test")
        assert missing.returncode == 2
        assert "Register the account first." in missing.stderr
        assert client.get("/api/v1/sync").status_code == 402

        for _ in range(2):
            activation = grant("  READER@EXAMPLE.TEST  ")
            assert activation.returncode == 0, activation.stderr
        assert client.get("/api/v1/sync").status_code == 200
        assert other.get("/api/v1/sync").status_code == 402
        entitlement = client.get("/api/v1/me").json()["entitlement"]
        assert entitlement["active"] is True
        assert entitlement["kind"] == "promotional"
        with app.state.factory() as db:
            subscription = db.query(Subscription).one()
            assert subscription.user_id == reader["id"]
            assert subscription.event_version == 2
