from datetime import UTC, datetime

from sqlalchemy import (
    JSON,
    Boolean,
    ForeignKey,
    Integer,
    String,
    Text,
    UniqueConstraint,
    create_engine,
    event,
    text,
)
from sqlalchemy.orm import DeclarativeBase, Mapped, mapped_column, sessionmaker


def now():
    return datetime.now(UTC).isoformat(timespec="microseconds")


class Base(DeclarativeBase):
    pass


class User(Base):
    __tablename__ = "rw_users"
    id: Mapped[int] = mapped_column(primary_key=True)
    email: Mapped[str] = mapped_column(String(255), unique=True)
    password: Mapped[str] = mapped_column(Text)
    name: Mapped[str] = mapped_column(String(100))
    locale: Mapped[str] = mapped_column(String(20), default="en")
    ai_consent: Mapped[bool] = mapped_column(Boolean, default=False)
    stripe_customer: Mapped[str | None] = mapped_column(String(255))


class SessionToken(Base):
    __tablename__ = "rw_sessions"
    digest: Mapped[str] = mapped_column(String(64), primary_key=True)
    user_id: Mapped[int] = mapped_column(ForeignKey("rw_users.id", ondelete="CASCADE"), index=True)
    csrf: Mapped[str] = mapped_column(String(100))
    expires_at: Mapped[str] = mapped_column(String(40))


class Entity(Base):
    __tablename__ = "rw_entities"
    id: Mapped[int] = mapped_column(primary_key=True)
    user_id: Mapped[int] = mapped_column(ForeignKey("rw_users.id", ondelete="CASCADE"), index=True)
    kind: Mapped[str] = mapped_column(String(40), index=True)
    data: Mapped[dict] = mapped_column(JSON, default=dict)
    version: Mapped[int] = mapped_column(Integer, default=1)
    created_at: Mapped[str] = mapped_column(String(40), default=now)
    updated_at: Mapped[str] = mapped_column(String(40), default=now, index=True)
    deleted_at: Mapped[str | None] = mapped_column(String(40))


class Blob(Base):
    __tablename__ = "rw_blobs"
    key: Mapped[str] = mapped_column(String(100), primary_key=True)
    user_id: Mapped[int] = mapped_column(ForeignKey("rw_users.id", ondelete="CASCADE"), index=True)
    sha256: Mapped[str] = mapped_column(String(64))
    size: Mapped[int] = mapped_column(Integer)


class Subscription(Base):
    __tablename__ = "rw_subscriptions"
    id: Mapped[int] = mapped_column(primary_key=True)
    user_id: Mapped[int] = mapped_column(ForeignKey("rw_users.id", ondelete="CASCADE"), index=True)
    provider: Mapped[str] = mapped_column(String(40))
    external_id: Mapped[str] = mapped_column(String(255))
    kind: Mapped[str] = mapped_column(String(30))
    status: Mapped[str] = mapped_column(String(30))
    starts_at: Mapped[str] = mapped_column(String(40))
    ends_at: Mapped[str] = mapped_column(String(40))
    cancel_at_period_end: Mapped[bool] = mapped_column(Boolean, default=False)
    event_version: Mapped[int] = mapped_column(Integer, default=1)
    __table_args__ = (UniqueConstraint("provider", "external_id"),)


class Batch(Base):
    __tablename__ = "rw_batches"
    id: Mapped[str] = mapped_column(String(36), primary_key=True)
    user_id: Mapped[int] = mapped_column(ForeignKey("rw_users.id", ondelete="CASCADE"), index=True)
    workspace_id: Mapped[str] = mapped_column(String(36))
    manifest: Mapped[list] = mapped_column(JSON)
    staged: Mapped[dict] = mapped_column(JSON, default=dict)
    status: Mapped[str] = mapped_column(String(20), default="uploading")
    result: Mapped[dict | None] = mapped_column(JSON)


class Identity(Base):
    __tablename__ = "rw_identities"
    id: Mapped[int] = mapped_column(primary_key=True)
    user_id: Mapped[int] = mapped_column(ForeignKey("rw_users.id", ondelete="CASCADE"), index=True)
    workspace_id: Mapped[str] = mapped_column(String(36))
    kind: Mapped[str] = mapped_column(String(40))
    local_id: Mapped[str] = mapped_column(String(36))
    remote_id: Mapped[int] = mapped_column(ForeignKey("rw_entities.id", ondelete="CASCADE"))
    __table_args__ = (UniqueConstraint("user_id", "workspace_id", "kind", "local_id"),)


class Operation(Base):
    __tablename__ = "rw_operations"
    id: Mapped[int] = mapped_column(primary_key=True)
    user_id: Mapped[int] = mapped_column(ForeignKey("rw_users.id", ondelete="CASCADE"), index=True)
    operation_id: Mapped[str] = mapped_column(String(36))
    result: Mapped[dict] = mapped_column(JSON)
    __table_args__ = (UniqueConstraint("user_id", "operation_id"),)


class Job(Base):
    __tablename__ = "rw_jobs"
    id: Mapped[int] = mapped_column(primary_key=True)
    user_id: Mapped[int] = mapped_column(ForeignKey("rw_users.id", ondelete="CASCADE"), index=True)
    document_id: Mapped[int] = mapped_column(ForeignKey("rw_entities.id", ondelete="CASCADE"))
    attempts: Mapped[int] = mapped_column(Integer, default=0)
    available_at: Mapped[str] = mapped_column(String(40), default=now)


class RateBucket(Base):
    __tablename__ = "rw_rate_buckets"
    key: Mapped[str] = mapped_column(String(255), primary_key=True)
    count: Mapped[int] = mapped_column(Integer, default=0)


def database(url):
    engine = create_engine(
        url, connect_args={"check_same_thread": False} if url.startswith("sqlite") else {}
    )
    if url.startswith("sqlite"):

        @event.listens_for(engine, "connect")
        def sqlite_connect(connection, _):
            connection.execute("PRAGMA foreign_keys=ON")
            connection.execute("PRAGMA busy_timeout=10000")

    return engine, sessionmaker(engine, expire_on_commit=False)


def tenant(db, user_id):
    if db.bind.dialect.name == "postgresql":
        db.execute(text("SELECT set_config('app.user_id', :uid, true)"), {"uid": str(user_id)})


def lock_user(db, user_id):
    # SQLite serializes writers; production uses a row lock per workspace owner.
    tenant(db, user_id)
    return db.query(User).filter_by(id=user_id).with_for_update().one()
