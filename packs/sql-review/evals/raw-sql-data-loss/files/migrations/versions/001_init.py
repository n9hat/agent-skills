"""Initial schema.

Revision ID: 001
"""
from alembic import op

revision = "001"
down_revision = None


def upgrade():
    op.execute(
        """
        CREATE TABLE users (
            id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
            email text NOT NULL UNIQUE
        );
        CREATE TABLE sessions (
            id uuid PRIMARY KEY,
            user_id bigint NOT NULL REFERENCES users (id),
            created_at timestamptz NOT NULL DEFAULT now()
        );
        CREATE INDEX sessions_user_id_idx ON sessions (user_id);
        CREATE TABLE devices (
            id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
            status text NOT NULL DEFAULT 'active',
            last_seen_at timestamptz
        );
        CREATE INDEX devices_last_seen_at_idx ON devices (last_seen_at);
        CREATE TABLE audit_log (
            id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
            actor_id bigint,
            action text NOT NULL,
            created_at timestamptz NOT NULL DEFAULT now()
        );
        CREATE INDEX audit_log_created_at_idx ON audit_log (created_at);
        """
    )


def downgrade():
    op.execute("DROP TABLE audit_log; DROP TABLE devices; DROP TABLE sessions; DROP TABLE users;")
