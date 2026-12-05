Applies to: changes that touch a schema, migration, ORM model or SQL.

# Data and database design

### DB-NORM — Normalised by default
- **Rule:** Tables are normalised (third normal form): each fact is stored once. Denormalise only with a stated reason, such as a read model, a cache or a reporting table, and say how it is kept in sync.
- **Check:** Look for repeated columns or the same fact in two tables.
- **Severity:** 🟠.

### DB-KEYS — Keys and constraints enforce the rules
- **Rule:** Every table has a primary key. Relationships have foreign keys. Required columns are `NOT NULL`. The real-world identifier has a unique constraint, which also makes "create" safe to retry. Use appropriate types (money as decimal, times with time zone).
- **Check:** Read the DDL or model definitions in the change.
- **Severity:** 🟠; 🔴 when a missing unique constraint lets retries create duplicates.

### DB-NAME — One naming pattern, generated not typed
- **Rule:** Unless `code-quality-rules.md` sets otherwise: tables are plural `snake_case` (`orders`), model classes singular (`Order`); columns `snake_case`; primary key `id`; foreign key `<singular>_id` (`order_id`); join tables name both sides (`order_items`); booleans start `is_` or `has_`; timestamps `created_at` / `updated_at`, time-zone aware. Constraint and index names come from the ORM's naming convention, never typed by hand: `pk_<table>`, `fk_<table>_<column>_<referred_table>`, `uq_<table>_<column>`, `ix_<table>_<column>`, `ck_<table>_<name>`. Identifiers are never quoted, and every name fits 63 characters (Postgres silently truncates longer ones; MySQL allows 64).
- **Check:** The repository's naming test, which loads the models and checks every name and its length; read the DDL.
- **Severity:** 🟠; 🔴 for a name over the length limit (truncated names collide).

### DB-MIGRATE — Safe to run against live traffic
- **Rule:** Migrations are versioned, one per change, and never edited once applied. Each has a working downgrade. Generated migrations (Alembic autogenerate, TypeORM `migration:generate`) are read before they are committed, and schema sync at start-up (TypeORM `synchronize`) stays off. No long table locks or full rewrites on large tables without a plan (for example a concurrent index build).
- **Check:** Read each changed migration; a migration linter (e.g. squawk, strong_migrations) if present.
- **Severity:** 🔴 for a locking change on a large table without a plan; 🟠 otherwise.

### DB-DESTRUCTIVE — No data loss or breaking change in one step
- **Rule:** Dropping, renaming or retyping a table or column, and truncating or deleting every row (`DELETE` without `WHERE`), goes through expand, migrate data, then contract, across releases: the contract step ships only once no deployed code uses the old shape. A data loss the team has decided on is written down in the change, with a person's approval. Drops inside the migration's own downgrade are expected. A person or the pipeline applies migrations to a shared database, never an agent.
- **Check:** Read each migration: the script does not, and names changed migration files under NOT CHECKED. Squawk on Postgres as a gate for `.sql` files; the `sql-review` skill (RES-DATA-LOSS) for migration code and SQL run as text.
- **Severity:** 🔴.

### DB-INDEX — Indexes match queries
- **Rule:** New query patterns have supporting indexes; no duplicate or unused indexes; foreign key columns are indexed on the child side (Postgres does not do it for you).
- **Check:** Compare new queries with the indexes.
- **Severity:** 🟡; 🟠 for a full scan on a large or growing table.
