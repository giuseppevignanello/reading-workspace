import json
from types import SimpleNamespace
from unittest.mock import Mock

import httpx
from fastapi.testclient import TestClient

from workspace import ai
from workspace.db import Subscription, User

from .conftest import grant, register
from .test_workspace import ready


def configure_ai(app, paid):
    app.state.settings.ai_enabled = True
    app.state.settings.ai_policy_approved = True
    app.state.settings.ai_key = "test-placeholder"
    app.state.settings.ai_model = "test-model"
    app.state.settings.ai_base_url = "https://provider.example.test/v1"
    paid.patch("/api/v1/me", json={"ai_consent": True})


def ai_response(citations, answer="A supported answer.", insufficient=False):
    request = httpx.Request("POST", "https://provider.example.test/v1/chat/completions")
    return httpx.Response(
        200,
        request=request,
        json={
            "choices": [
                {
                    "message": {
                        "content": json.dumps(
                            {
                                "answer": answer,
                                "insufficient_evidence": insufficient,
                                "citations": citations,
                            }
                        )
                    }
                }
            ],
            "usage": {"total_tokens": 42},
        },
    )


def test_ai_valid_citations_scope_and_history(app, paid, monkeypatch):
    doc = ready(app, paid)
    configure_ai(app, paid)
    called = []

    def post(*args, **kwargs):
        called.append(kwargs)
        return ai_response([{"passage_id": f"{doc['id']}:p0", "quoted_text": "Hello 😀"}])

    monkeypatch.setattr(ai, "provider_response", post)
    result = paid.post(
        "/api/v1/ai/ask", json={"document_id": doc["id"], "question": "What is here?"}
    )
    assert result.status_code == 200, result.text
    body = result.json()
    assert body["message"]["citations"][0]["source_locator_json"]["passage_id"] == "p0"
    assert body["message"]["citations"][0]["document_id"] == doc["id"]
    assert body["message"]["token_usage_json"]["total_tokens"] == 42
    assert (
        len(paid.get(f"/api/v1/ai/conversations/{body['conversation_id']}").json()["messages"]) == 2
    )
    assert len(called) == 1


def test_ai_failed_citation_consumes_monthly_quota(app, paid, monkeypatch):
    doc = ready(app, paid)
    configure_ai(app, paid)
    app.state.settings.ai_monthly_limit = 1
    monkeypatch.setattr(
        ai,
        "provider_response",
        lambda *a, **kw: ai_response(
            [{"passage_id": f"{doc['id']}:p0", "quoted_text": "invented"}]
        ),
    )
    payload = {"document_id": doc["id"], "question": "Question?"}
    assert paid.post("/api/v1/ai/ask", json=payload).status_code == 502
    assert paid.post("/api/v1/ai/ask", json=payload).status_code == 429
    assert paid.get("/api/v1/me").status_code == 200


def test_multi_source_ai_checks_ownership_before_provider_and_maps_locators(app, paid, monkeypatch):
    first, second = ready(app, paid), ready(app, paid)
    configure_ai(app, paid)
    provider = Mock(
        return_value=ai_response(
            [
                {"passage_id": f"{first['id']}:p0", "quoted_text": "Hello 😀"},
                {"passage_id": f"{second['id']}:p1", "quoted_text": "second passage"},
            ]
        )
    )
    monkeypatch.setattr(ai, "provider_response", provider)
    result = paid.post("/api/v1/ai/summarize", json={"document_ids": [first["id"], second["id"]]})
    assert result.status_code == 200, result.text
    assert [c["document_id"] for c in result.json()["message"]["citations"]] == [
        first["id"],
        second["id"],
    ]
    conversation = result.json()["conversation_id"]
    assert (
        paid.post(
            "/api/v1/ai/ask",
            json={
                "document_id": first["id"],
                "question": "Changed scope",
                "conversation_id": conversation,
            },
        ).status_code
        == 422
    )
    with TestClient(app) as other:
        user = register(other, "ai-other@example.test")
        grant(app, user["id"])
        other.patch("/api/v1/me", json={"ai_consent": True})
        assert (
            other.post(
                "/api/v1/ai/ask", json={"document_id": first["id"], "question": "Foreign"}
            ).status_code
            == 404
        )
    assert provider.call_count == 1


def test_stripe_checkout_uses_owned_customer_and_server_price(app, paid, monkeypatch):
    import uuid

    from workspace import billing

    app.state.settings.stripe_secret = "placeholder"
    app.state.settings.stripe_price = "configured-price"
    customer = Mock(return_value=SimpleNamespace(id="owned-customer"))
    session = Mock(return_value=SimpleNamespace(url="https://checkout.stripe.com/test"))
    fake = SimpleNamespace(
        v1=SimpleNamespace(
            customers=SimpleNamespace(create=customer),
            checkout=SimpleNamespace(sessions=SimpleNamespace(create=session)),
        )
    )
    monkeypatch.setattr(billing, "stripe_client", lambda settings: fake)
    result = paid.post(
        "/api/v1/billing/checkout",
        json={
            "request_id": str(uuid.uuid4()),
            "price": "attacker-price",
            "customer": "attacker-customer",
        },
    )
    assert result.status_code == 200, result.text
    params = session.call_args.args[0]
    assert params["customer"] == "owned-customer"
    assert params["line_items"][0]["price"] == "configured-price"
    # Checkout success never activates a new entitlement.
    with app.state.factory() as db:
        assert db.query(Subscription).count() == 1


def test_stripe_signature_and_authoritative_subscription(app, paid, monkeypatch):
    import stripe

    from workspace import billing

    app.state.settings.stripe_webhook_secret = "placeholder"
    assert paid.post("/api/v1/billing/stripe/webhook", content=b"{}").status_code == 401
    with app.state.factory.begin() as db:
        db.get(User, 1).stripe_customer = "owned"
    event = SimpleNamespace(
        type="customer.subscription.updated",
        data=SimpleNamespace(object=SimpleNamespace(id="sub1", customer="owned")),
    )
    monkeypatch.setattr(stripe.Webhook, "construct_event", lambda *a: event)
    current = {
        "id": "sub1",
        "customer": "owned",
        "metadata": {"user_id": "1"},
        "status": "active",
        "items": {
            "data": [
                {
                    "price": {"id": "plan"},
                    "current_period_start": 1_000_000_000,
                    "current_period_end": 4_000_000_000,
                }
            ]
        },
    }
    retrieved = SimpleNamespace(to_dict_recursive=lambda: current)
    fake = SimpleNamespace(
        v1=SimpleNamespace(subscriptions=SimpleNamespace(retrieve=lambda key: retrieved))
    )
    monkeypatch.setattr(billing, "stripe_client", lambda settings: fake)
    app.state.settings.stripe_price = "plan"
    result = paid.post("/api/v1/billing/stripe/webhook", content=b"{}")
    assert result.status_code == 200, result.text
    current["metadata"]["user_id"] = "2"
    assert paid.post("/api/v1/billing/stripe/webhook", content=b"{}").status_code == 409
