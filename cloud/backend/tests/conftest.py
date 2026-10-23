from datetime import UTC, datetime, timedelta

import pytest
from cryptography.fernet import Fernet
from fastapi.testclient import TestClient

from workspace.app import create_app
from workspace.billing import save_subscription
from workspace.config import Settings
from workspace.db import Base, lock_user


@pytest.fixture
def app(tmp_path):
    settings = Settings(
        database_url="sqlite:///" + str(tmp_path / "test.db"),
        environment="testing",
        storage_path=str(tmp_path / "private"),
        storage_key=Fernet.generate_key().decode(),
        billing_secret="b" * 40,
        stripe_secret="",
        stripe_price="",
        ai_enabled=False,
    )
    app = create_app(settings)
    Base.metadata.create_all(app.state.engine)
    return app


@pytest.fixture
def client(app):
    with TestClient(app) as client:
        yield client


def register(client, email="reader@example.test"):
    client.get("/api/v1/auth/csrf")
    client.headers["X-XSRF-TOKEN"] = client.cookies.get("XSRF-TOKEN")
    response = client.post(
        "/api/v1/auth/register",
        json={
            "name": "Reader",
            "email": email,
            "password": "ReadingPassword123",
            "password_confirmation": "ReadingPassword123",
            "client": "web",
        },
    )
    assert response.status_code == 201, response.text
    client.headers["X-XSRF-TOKEN"] = client.cookies.get("XSRF-TOKEN")
    return response.json()["user"]


def grant(app, uid, active=True):
    now = datetime.now(UTC)
    with app.state.factory.begin() as db:
        lock_user(db, uid)
        save_subscription(
            db,
            {
                "user_id": uid,
                "provider": "manual",
                "external_id": str(uid),
                "kind": "trial",
                "status": "trialing",
                "starts_at": (now - timedelta(days=3)).isoformat(),
                "ends_at": (
                    now + timedelta(days=30) if active else now - timedelta(days=1)
                ).isoformat(),
                "cancel_at_period_end": False,
                "event_version": 1,
            },
        )


@pytest.fixture
def paid(app, client):
    user = register(client)
    grant(app, user["id"])
    return client
