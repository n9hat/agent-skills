# Rules: Injection and safety

Applies to: SQL built or run at runtime by application code (raw or dynamic), queries that use request input, stored procedures or functions that build SQL, database roles and privileges, and logging of queries or errors. Fixed DDL in a migration file is not covered, unless the migration creates a procedure that builds SQL or grants privileges.

Each rule starts with its ID; use it in findings and on the 🟢 PASS line.

- **INJ-BIND · Values are always bound parameters.** Look for string building in raw SQL: format strings, concatenation, template literals, `%` formatting. That includes raw-SQL escape hatches in ORMs and queries assembled across several functions.
- **INJ-IDENT · Identifiers come from an allowlist.** Table names, column names and sort directions can't be bound. Map user input to a fixed set; never pass it through.
- **INJ-DYNAMIC · Dynamic SQL inside the database** (procedures and functions that build and run SQL) binds its values and quotes its identifiers with the engine's own quoting function.
- **INJ-LIKE · `LIKE` input is escaped** for `%` and `_` when the user means literal text.
- **INJ-SESSION · Session settings are never built from request input** (search path, role, time zone, keys).
- **INJ-PRIVILEGE · Least privilege.** The app's database role can't change schema or read tables it doesn't need. Migrations run under a separate role.
- **INJ-LEAK · Nothing sensitive leaks** into logs, error messages or query comments: no secrets, keys or personal data.
