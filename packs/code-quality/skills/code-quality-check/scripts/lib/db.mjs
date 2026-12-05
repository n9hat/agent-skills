// db.mjs: which migration files changed. Migrations are not read: whether a step loses data
// depends on the SQL dialect and on how each migration tool writes its steps, which a real SQL
// linter or a reader of the code knows. A changed migration file is named under NOT CHECKED, for
// squawk, the sql-review skill or a person.

import { printable } from './common.mjs';

// Migration folders of Alembic, TypeORM, Knex, Rails-style tools and plain SQL; Flyway file names.
export const MIGRATION_PATH = /(^|\/)(migrations?|alembic\/versions|db\/migrate)\/|(^|\/)V\d+(_\d+)*__[^/]+\.sql$/i;
const MIGRATIONS_NAMED = 3;

function migrationsNote(paths) {
  const named = paths.slice(0, MIGRATIONS_NAMED).map(printable).join(', ');
  const more = paths.length > MIGRATIONS_NAMED ? ` and ${paths.length - MIGRATIONS_NAMED} more` : '';
  return `migration steps (${named}${more}): read them, run a SQL linter such as squawk as a gate, or run sql-review`;
}

// scope: { notChecked: Set of what could not be checked } (see deps.mjs).
export function noteMigrations(changes, scope) {
  const migrations = changes.filter((c) => !c.deleted && MIGRATION_PATH.test(c.path)).map((c) => c.path);
  if (migrations.length) scope.notChecked.add(migrationsNote(migrations));
}
