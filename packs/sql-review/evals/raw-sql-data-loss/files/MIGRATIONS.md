# Migrations

Alembic revisions in `migrations/versions/`, applied by our deploy job with `alembic upgrade head`.
The job stops at the first failed revision and exits non-zero. Each revision runs in one transaction.
