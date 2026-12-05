# Code quality rules

<!-- Written by code-quality-rules on <date>. Edit freely: the skill updates sections in place and keeps your edits. -->

These rules apply to every change in this repository, whoever or whatever writes it. Any person or AI agent can follow them with nothing installed: read the rules, run the gate commands, fix what they report. With the code-quality skills installed, `/code-quality-check` does this for you.

New code meets the bar; older code must not get worse. Findings are recommendations, not a certification.

## Stack

<languages, frameworks, package managers and deployment targets detected, one line each>

## Standards

The agreed values and the commands that check them, read by `/code-quality-check`, the after-edit hook, the pre-commit hook and CI. Edit the values here; keep the formatter the same for the whole project. In `gates`, `{files}` is replaced by the changed or staged files of that language (`typescript` covers JavaScript files too); a command without `{files}` checks the whole project.

<!-- prettier-ignore -->
```yaml
standards_version: 1.0.0
languages: [python, typescript]
frameworks: [fastapi, nestjs, express, react]
databases: [postgres, mysql]
limits: {function_lines: 50, params: 5, complexity: 15, file_lines: 400, nesting: 3}
naming:
  python: pep8
  typescript: camelCase-values/PascalCase-types
  db: {tables: plural_snake, pk: id, fk: "<singular>_id", constraints: "pk_/fk_/uq_/ix_/ck_"}
docstrings: {python: google, typescript: tsdoc, required_for: public}
formatter: {python: ruff-format, typescript: prettier}
type_check: {python: pyright-strict, typescript: tsc-strict}
gates:
  format: {python: "uv run --no-sync ruff format {files}", typescript: "npx --no-install prettier --write {files}"}
  format_check: {python: "uv run --no-sync ruff format --check {files}", typescript: "npx --no-install prettier --check {files}"}
  lint: {python: "uv run --no-sync ruff check {files}", typescript: "npx --no-install eslint {files}"}
  types: {python: "uv run --no-sync pyright", typescript: "npx --no-install tsc --noEmit"}
  tests: {python: "uv run --no-sync pytest", typescript: "npm test"}
  migrations: {postgres: "npx --no-install squawk {files}"}   # SQL migration files only
  openapi: "npx --no-install spectral lint openapi.json"
  other: {}   # named checks with no slot above: security, IaC, architecture, another language
file_map:
  "**/*.py": [python]
  "**/*.ts": [typescript]
  "**/*.tsx": [typescript, react]
  "**/migrations/**": [database]
coverage: {}   # filled only when a team checks a standard with its own tool
```

## Gate status

| Gate | Verified |
|---|---|
| <format_check / lint / types / tests / migrations / openapi> | <yes, passed on <date> · yes, failing · not run> |

## Principles

One line per rule: ID — rule — limit or how it is checked. Severity: 🔴 BLOCKING · 🟠 SHOULD FIX · 🟡 CONSIDER.

<!-- Generated from the generic default rules; groups that do not apply to this repository are left out. Where the repository's own tools or documents set a limit or a rule that differs, the stricter rule wins; where neither is stricter (a convention), the repository's own rule wins. -->

### Design principles
- <ID> — <rule> — <limit or check>

### Engineering practice
- <ID> — <rule> — <limit or check>

### Data and database design
- <ID> — <rule> — <limit or check>

### Documentation
- <ID> — <rule> — <limit or check>

### Cloud and deployment
- <ID> — <rule> — <limit or check>

## Accepted exceptions

Existing problems the team has chosen to accept for now. A finding that matches one is reported as 🟡 "accepted". Nothing is accepted by default.

| What | Where | Reason | Owner | Date | Review by |
|---|---|---|---|---|---|

## Debt to fix

Existing problems that were not accepted. Fix them when the code around them changes.

- <what> · <where>

## Not checked yet

Checks this repository has no tool for. Until one is added, only the review in `full` mode covers them.

| Gap | Suggested tool |
|---|---|
