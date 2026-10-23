import hashlib
import hmac
import time
import uuid
from datetime import UTC, datetime, timedelta

from sqlalchemy import select

from .db import Subscription, User, lock_user
from .security import fail, timestamp


def entitlement(db, uid, settings):
    subscriptions = list(db.scalars(select(Subscription).where(Subscription.user_id == uid)))
    subscriptions.sort(key=lambda s: timestamp(s.ends_at), reverse=True)
    active = next(
        (
            s
            for s in subscriptions
            if s.status in {"active", "trialing"}
            and timestamp(s.starts_at) <= datetime.now(UTC) < timestamp(s.ends_at)
        ),
        None,
    )
    latest = active or (subscriptions[0] if subscriptions else None)
    return {
        "active": bool(active),
        "provider": latest.provider if latest else None,
        "kind": latest.kind if latest else None,
        "status": latest.status if latest else None,
        "ends_at": latest.ends_at if latest else None,
        "cancel_at_period_end": latest.cancel_at_period_end if latest else False,
        "retention_ends_at": (timestamp(latest.ends_at) + timedelta(days=90)).isoformat()
        if latest
        else None,
        "manage_url": None,
        "checkout_available": bool(settings.stripe_secret and settings.stripe_price),
    }


def require_subscription(db, uid, settings):
    if not entitlement(db, uid, settings)["active"]:
        fail(402, "Cloud content requires an active subscription.", code="subscription_required")


def save_subscription(db, data):
    uid = data["user_id"]
    if not db.get(User, uid):
        fail(422, "Unknown subscription owner.")
    lock_user(db, uid)
    item = db.scalar(
        select(Subscription)
        .where(
            Subscription.provider == data["provider"],
            Subscription.external_id == data["external_id"],
        )
        .with_for_update()
    )
    if item and item.user_id != uid:
        fail(409, "Subscription ownership mismatch.")
    if item and data["event_version"] <= item.event_version:
        return
    if item:
        for k, v in data.items():
            setattr(item, k, v)
    else:
        db.add(Subscription(**data))
    db.flush()


def normalized_event(db, settings, headers, raw):
    import json

    stamp = headers.get("x-billing-timestamp", "")
    signature = headers.get("x-billing-signature", "")
    secret = settings.billing_secret
    expected = hmac.new(secret.encode(), stamp.encode() + b"." + raw, hashlib.sha256).hexdigest()
    if (
        len(secret) < 32
        or not stamp.isdigit()
        or abs(time.time() - int(stamp)) > 300
        or not hmac.compare_digest(expected, signature)
    ):
        fail(401, "Invalid billing signature.")
    try:
        data = json.loads(raw)
        keys = {
            "user_id",
            "provider",
            "external_id",
            "kind",
            "status",
            "starts_at",
            "ends_at",
            "cancel_at_period_end",
            "event_version",
        }
        if (
            set(data) != keys
            or type(data["user_id"]) is not int
            or data["provider"] == "manual"
            or not isinstance(data["provider"], str)
            or len(data["provider"]) > 40
            or not isinstance(data["external_id"], str)
            or not 1 <= len(data["external_id"]) <= 200
            or data["kind"] not in {"paid", "trial", "promotional"}
            or data["status"] not in {"active", "trialing", "past_due", "canceled", "expired"}
            or type(data["cancel_at_period_end"]) is not bool
            or type(data["event_version"]) is not int
            or data["event_version"] < 1
            or timestamp(data["ends_at"]) <= timestamp(data["starts_at"])
        ):
            raise ValueError()
        data["starts_at"] = timestamp(data["starts_at"]).isoformat()
        data["ends_at"] = timestamp(data["ends_at"]).isoformat()
    except (ValueError, KeyError, TypeError):
        fail(422, "Invalid billing event.")
    save_subscription(db, data)
    return {"received": True}


def stripe_client(settings):
    if not settings.stripe_secret:
        fail(503, "Stripe billing is not configured.")
    import stripe

    return stripe.StripeClient(settings.stripe_secret)


def checkout(db, user, settings, payload):
    try:
        request_id = str(uuid.UUID(payload.get("request_id", "")))
    except (ValueError, TypeError, AttributeError):
        fail(422, "A UUID request_id is required.")
    if not settings.stripe_price:
        fail(503, "Stripe plan is not configured.")
    client = stripe_client(settings)
    if not user.stripe_customer:
        customer = client.v1.customers.create(
            {"email": user.email, "metadata": {"user_id": str(user.id)}},
            options={"idempotency_key": f"customer-{user.id}"},
        )
        user.stripe_customer = customer.id
    result = client.v1.checkout.sessions.create(
        {
            "customer": user.stripe_customer,
            "mode": "subscription",
            "line_items": [{"price": settings.stripe_price, "quantity": 1}],
            "subscription_data": {"metadata": {"user_id": str(user.id)}},
            "allow_promotion_codes": True,
            "success_url": settings.web_url + "/?checkout=success",
            "cancel_url": settings.web_url + "/?checkout=canceled",
        },
        options={"idempotency_key": f"checkout-{user.id}-{request_id}"},
    )
    return {"url": result.url}


def stripe_webhook(db, settings, raw, signature):
    import stripe

    if not settings.stripe_webhook_secret:
        fail(503, "Stripe webhook is not configured.")
    try:
        event = stripe.Webhook.construct_event(raw, signature, settings.stripe_webhook_secret)
    except (ValueError, stripe.SignatureVerificationError):
        fail(401, "Invalid Stripe signature.")
    if not event.type.startswith("customer.subscription."):
        return {"received": True}
    obj = event.data.object
    user = db.scalar(select(User).where(User.stripe_customer == obj.customer))
    if not user:
        fail(422, "Unknown billing customer.")
    lock_user(db, user.id)
    current = stripe_client(settings).v1.subscriptions.retrieve(obj.id).to_dict_recursive()
    if current.get("customer") != user.stripe_customer or current.get("metadata", {}).get(
        "user_id"
    ) != str(user.id):
        fail(409, "Subscription ownership mismatch.")
    plan = next(
        (
            i
            for i in current.get("items", {}).get("data", [])
            if i.get("price", {}).get("id") == settings.stripe_price
        ),
        None,
    )
    if not plan:
        fail(422, "Unknown subscription price.")
    start = current.get("current_period_start") or plan.get("current_period_start")
    end = current.get("current_period_end") or plan.get("current_period_end")
    if not start or not end:
        fail(422, "Missing subscription period.")
    existing = db.scalar(
        select(Subscription).where(
            Subscription.provider == "stripe", Subscription.external_id == obj.id
        )
    )
    status = current["status"]
    if event.type == "customer.subscription.deleted":
        status = "expired"
    save_subscription(
        db,
        {
            "user_id": user.id,
            "provider": "stripe",
            "external_id": obj.id,
            "kind": "trial" if status == "trialing" else "paid",
            "status": status if status in {"active", "trialing", "past_due"} else "expired",
            "starts_at": datetime.fromtimestamp(start, UTC).isoformat(),
            "ends_at": datetime.fromtimestamp(end, UTC).isoformat(),
            "cancel_at_period_end": bool(current.get("cancel_at_period_end")),
            "event_version": existing.event_version + 1 if existing else 1,
        },
    )
    return {"received": True}
