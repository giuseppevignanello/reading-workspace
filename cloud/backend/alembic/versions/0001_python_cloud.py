"""Add independent cloud schema; leave all pre-existing tables untouched."""

from alembic import op
from workspace.db import Base

revision = "0001_python_cloud"
down_revision = None
branch_labels = None
depends_on = None


def upgrade():
    connection = op.get_bind()
    Base.metadata.create_all(connection)
    if connection.dialect.name == "postgresql":
        for table in (
            "rw_entities",
            "rw_blobs",
            "rw_subscriptions",
            "rw_batches",
            "rw_identities",
            "rw_operations",
        ):
            op.execute(f"ALTER TABLE {table} ENABLE ROW LEVEL SECURITY")
            op.execute(f"ALTER TABLE {table} FORCE ROW LEVEL SECURITY")
            op.execute(
                f"CREATE POLICY tenant_isolation ON {table} USING (user_id = NULLIF(current_setting('app.user_id', true), '')::bigint) WITH CHECK (user_id = NULLIF(current_setting('app.user_id', true), '')::bigint)"
            )
        op.execute(
            "CREATE INDEX rw_document_search ON rw_entities USING gin(to_tsvector('simple', coalesce(data->>'title','') || ' ' || coalesce(data->>'extracted_text',''))) WHERE kind = 'documents'"
        )


def downgrade():
    raise RuntimeError("Destructive downgrade is disabled. Restore a validated backup instead.")
