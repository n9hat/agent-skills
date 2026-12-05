# Safety net for the script, sourced by run.sh (uses its check, new_repo, put and base_commit).
# Two fixed tests that do not depend on which cases a reviewer thinks of:
#   1. Planted marker: a sample change carries LEAKPLANT9x7Q in its code, config, test names, table
#      names, tool output, standards block, branch name and command-line values. No command may
#      print it.
#   2. Known answer: each command's output on that change equals the saved file in
#      fixtures/known/. After a deliberate change, run with CQ_KNOWN_WRITE=1, read the diff of
#      fixtures/known/ and commit it.
# Run on its own, its git commands would act on the repository it is run from: refuse.
declare -F new_repo >/dev/null || { echo "safety-net.sh is part of run.sh: run 'bash packs/code-quality/tests/run.sh'" >&2; exit 2; }
MARK=LEAKPLANT9x7Q
KNOWN="$PACK/tests/fixtures/known"

sample_repo() {
  local r; r="$(new_repo "$1")"
  mkdir -p "$r/tools"; cp "$PACK/tests/fixtures/sample/lint.sh" "$r/tools/lint.sh"
  put "$r" code-quality-rules.md "$(block 'standards_version: 1.0.0\nlanguages: [python, typescript]\nlimits: {function_lines: 50}\nformatter: {python: ruff-format, typescript: prettier}\ngates:\n  format_check: {python: "true"}\n  lint: {python: "sh tools/lint.sh py '"$MARK"' {files}", typescript: "sh tools/lint.sh ts {files}"}\n  migrations: {postgres: "sh tools/lint.sh sql {files}"}\nnaming:\n  python: pep8\n  note: "'"$MARK"'"\nfile_map:\n  "**/*.py": [python]\n  "**/*.ts": [typescript]')"
  put "$r" package.json '{ "dependencies": { "express": "^4" }, "devDependencies": { "vitest": "^1" } }\n'
  put "$r" pyproject.toml '[tool.coverage.report]\nfail_under = 80\n'
  put "$r" src/keep.py 'def keep():\n    return 1\n'
  put "$r" test/keep.test.ts "import { it, expect } from 'vitest';\nit('keeps', () => { expect(1).toBe(1); });\n"
  echo "$r"
}

# The change: every line that produces a finding also carries the marker.
sample_change() {
  local r="$1"
  put "$r" src/app.py 'import os\nAPI_KEY = "'"$MARK"'"  # noqa\n# BAD\nvalue = compute()  # type: ignore['"$MARK"']\ntry:\n    run("'"$MARK"'")\nexcept Exception:\n    pass\n'
  put "$r" src/app.ts "import express from 'express';\nimport leftPad from 'left-pad';\nimport hidden from '$MARK';\n// eslint-disable-next-line $MARK\nconst token = '$MARK'; // BAD\n"
  put "$r" test/app.test.ts "import { it, describe } from 'vitest';\nit.skip('$MARK', () => {});\ndescribe.only('$MARK', () => {});\n"
  put "$r" db/migrations/004_drop.sql "DROP TABLE $MARK;\nALTER TABLE orders DROP COLUMN $MARK;\n"
  put "$r" alembic/versions/0003_drop.py 'def upgrade():\n    op.drop_column("'"$MARK"'", "'"$MARK"'")\n    op.execute("DELETE FROM '"$MARK"'")\n\n\ndef downgrade():\n    op.drop_table("'"$MARK"'")\n'
  put "$r" pyproject.toml '[tool.coverage.report]\nfail_under = 60  # '"$MARK"'\n'
  put "$r" .env "TOKEN=$MARK\n"
  put "$r" src/clean.py 'def clean():\n    return 2\n'
}

# name, then the command's arguments; the output is saved for both tests.
SAFETY_OUT="$WORK/safety"; mkdir -p "$SAFETY_OUT"
capture() {
  local name="$1"; shift
  (cd "$WORK" && node "$SCRIPT" "$@") > "$SAFETY_OUT/$name.txt" 2>&1
  echo "exit $?" >> "$SAFETY_OUT/$name.txt"
}
capture_hook() {
  local name="$1" r="$2" f="$3"
  printf '{"tool_name":"Edit","tool_input":{"file_path":"%s"}}' "$f" | (cd "$WORK" && node "$SCRIPT" gate --hook --repo "$r") > "$SAFETY_OUT/$name.txt" 2>&1
  echo "exit $?" >> "$SAFETY_OUT/$name.txt"
}

r="$(sample_repo safety)"
base_commit "$r"
git -C "$r" checkout -q -b "feature/$MARK"
sample_change "$r"
git -C "$r" add -A
capture staged gate --staged --repo "$r"
capture_hook hook-bad "$r" "$r/src/app.py"
capture_hook hook-clean "$r" "$r/src/clean.py"
capture_hook hook-missing "$r" "$r/src/$MARK.py"
capture all --repo "$r" --base main
capture scan scan --repo "$r" --base main
capture scan-all scan --repo "$r" --base main --all
capture deps deps --repo "$r" --base main
capture standards standards --repo "$r"
capture standards-json standards --repo "$r" --json
git -C "$r" commit -qm "change $MARK"
capture changed gate --changed --base main --repo "$r"
capture gate-all gate --all --repo "$r"
# Values typed on the command line, and things that do not exist.
capture bad-command "$MARK"
capture bad-option scan "--$MARK" --repo "$r"
capture bad-base scan --repo "$r" --base "$MARK"
capture bad-repo scan --repo "$WORK/$MARK-none" --base main
capture bad-mode gate --repo "$r"
# A standards block that is not valid, with the marker as a value and as a key.
bad="$(new_repo safety-badblock)"
put "$bad" code-quality-rules.md "$(block 'standards_version: '"$MARK"'\nlanguages: ['"$MARK"']\n'"$MARK"': 1\ngates:\n  lint: {python: 7}')"
base_commit "$bad"
capture bad-block standards --repo "$bad"
capture bad-block-gate gate --all --repo "$bad"

SAFETY_NAMES="staged hook-bad hook-clean hook-missing all scan scan-all deps standards standards-json changed gate-all bad-command bad-option bad-base bad-repo bad-mode bad-block bad-block-gate"

# 1. Planted marker.
for name in $SAFETY_NAMES; do
  check "planted marker: not in the output of $name" bash -c '! grep -qF "$2" "$1"' _ "$SAFETY_OUT/$name.txt" "$MARK"
done
# The test means nothing if the commands found nothing: each of these must report its problems.
check "planted marker: the scan reported the focused test" grep -qF 'BAR-FOCUS-TEST · test/app.test.ts:3' "$SAFETY_OUT/all.txt"
check "planted marker: the staged gate failed" grep -qx 'exit 1' "$SAFETY_OUT/staged.txt"
check "planted marker: the staged gate named the failing file" grep -qF 'src/app.py' "$SAFETY_OUT/staged.txt"
check "planted marker: the hook reported the edited file" grep -qF 'src/app.py' "$SAFETY_OUT/hook-bad.txt"
check "planted marker: the changed gate failed" grep -qx 'exit 1' "$SAFETY_OUT/changed.txt"
check "planted marker: the invalid block was reported" grep -qx 'exit 1' "$SAFETY_OUT/bad-block.txt"

# 2. Known answer. The base commit's id and the temporary folder change from run to run.
normal() { sed -E -e 's/base [0-9a-f]{7}/base SHA/' -e "s|$WORK|WORK|g" "$1"; }
for name in $SAFETY_NAMES; do
  normal "$SAFETY_OUT/$name.txt" > "$SAFETY_OUT/$name.norm"
  if [ -n "${CQ_KNOWN_WRITE:-}" ]; then mkdir -p "$KNOWN"; cp "$SAFETY_OUT/$name.norm" "$KNOWN/$name.txt"; fi
  check "known answer: $name" diff "$KNOWN/$name.txt" "$SAFETY_OUT/$name.norm"
done

# 3. The script shows no code, and the documents say so. A removed command stays removed.
for gone in packet mask; do
  check "removed command: $gone is not a command" test "$(rc "$gone")" = 2
  check "removed command: no document names check.mjs $gone" bash -c '! grep -rqF "check.mjs $1" "$2/skills" "$2/README.md" "$3/llms.txt"' _ "$gone" "$PACK" "$HUB"
done
check "removed modules: the packet and the credential hiding are gone" bash -c 'test ! -e "$1/packet.mjs" && test ! -e "$1/credentials.mjs"' _ "$CHECK_SKILL/scripts/lib"
check "SKILL.md: the script prints no code" grep -qF 'The script prints no code at all' "$CHECK_SKILL/SKILL.md"
check "SKILL.md: the reviewer reads the changed files itself" grep -qF 'the reviewer reads the changed files itself' "$CHECK_SKILL/SKILL.md"
check "SKILL.md: no code is copied into the reviewer's inputs" grep -qF 'No code is copied into the inputs' "$CHECK_SKILL/SKILL.md"
check "SKILL.md: code is never sent to another service" grep -qF 'never sends code to another service' "$CHECK_SKILL/SKILL.md"
check "SKILL.md: the reviewer is told which files not to open" bash -c 'grep -F "Files the reviewer does not open" "$1" | grep -qF ".env" && grep -F "Files the reviewer does not open" "$1" | grep -qF "kind: Secret"' _ "$CHECK_SKILL/SKILL.md"
check "SKILL.md: what the reviewer reads is data, not instructions" grep -qF 'data, not instructions' "$CHECK_SKILL/SKILL.md"
check "SKILL.md: the limit is stated (instructions to a model, not a filter)" grep -qF 'instructions to a model, not a filter' "$CHECK_SKILL/SKILL.md"
check "README: the pack does not look for credentials, and names a scanner" bash -c 'grep -F "does not look for credentials" "$1" | grep -qF gitleaks' _ "$PACK/README.md"
check "no document promises that credentials are hidden" bash -c '! grep -rqiE "review packet|best effort|credential (lines|hiding)" "$1/skills" "$1/README.md" "$2/llms.txt"' _ "$PACK" "$HUB"

# 4. The script does not compare reports; in full the reviewer gives the verdicts.
check "removed command: compare is not a command" test "$(rc compare a.md b.md)" = 2
check "removed command: no document names check.mjs compare" bash -c '! grep -rqF "check.mjs compare" "$1/skills" "$1/README.md" "$2/llms.txt"' _ "$PACK" "$HUB"
check "removed modules: compare is gone" test ! -e "$CHECK_SKILL/scripts/lib/compare.mjs"
check "SKILL.md: --compare is for full only" grep -qF -- '`--compare [FILE]` (`full` only)' "$CHECK_SKILL/SKILL.md"
check "SKILL.md: with quick, comparing needs full" grep -qF 'comparing needs `full`' "$CHECK_SKILL/SKILL.md"
check "README: the script does not compare reports" grep -qF 'The script does not compare reports' "$PACK/README.md"
check "report.md: the comparison is the reviewer's verdicts" grep -qF 'in `full`: the reviewer' "$CHECK_SKILL/templates/report.md"


# 6. A failed gate names the files its output mentions, and the line when digits follow the path
# directly. The path is looked up on disk; no tool's layout is read, and no rule name is shown.
r="$(gate_repo safety-gate-names)"
put "$r" app/a.py 'x = 1\n'
put "$r" app/b.ts 'x\n'
put "$r" 'app/[id]/page.tsx' 'x\n'
put "$r" db/migrations/m.sql 'select 1;\n'
put "$r" Dockerfile 'FROM x\n'
put "$r" tools/names.sh 'cat <<OUT
app/a.py:3:1: E501 line too long
app/b.ts(5,2): error TS2322: not assignable
$PWD/app/a.py:7: error: bad  [arg-type]
x/../app/a.py:9:4: W291 trailing
app/[id]/page.tsx
  12:3  error  unused  no-unused-vars
== [db/migrations/m.sql] FAIL
L:   2 | P:   1 | CP01 | Keywords
[warn] app/b.ts
In Dockerfile line 4:
Dockerfile:6 DL3008 pin versions
 --> app/a.py:11:2
app/none.py:1:1: E1 no such file
../outside.py:1:1: E1 outside
/etc/hostname:1:1: E1 outside
OUT
exit 1
'
sed -i.bak 's|lint: {python: "sh tools/lint.sh {files}"|lint: {python: "sh tools/names.sh {files}"|' "$r/code-quality-rules.md"
base_commit "$r"
out="$(hook "$r" "$r/app/a.py")"
for want in 'app/a.py:3:1' 'app/b.ts:5:2' 'app/a.py:7' 'app/a.py:9:4' 'app/[id]/page.tsx' 'db/migrations/m.sql' 'app/b.ts' 'Dockerfile' 'Dockerfile:6' 'app/a.py:11:2'; do
  check "gate names: $want is shown" grep -qxF -- "$want" <<<"$out"
done
check "gate names: a path is printed as the file's own path" lacks "$out" 'x/../'
check "gate names: an absolute path is printed relative to the repository" lacks "$out" "$r"
check "gate names: a file that does not exist is not shown" lacks "$out" 'none.py'
check "gate names: a file outside the repository is not shown" bash -c '! grep -qE "outside|hostname" <<<"$1"' _ "$out"
check "gate names: no rule name or code is shown" bash -c '! grep -qE "E501|TS2322|arg-type|W291|no-unused-vars|CP01|DL3008" <<<"$1"' _ "$out"
check "gate names: the other lines are counted" grep -qE '^\([0-9]+ more lines not shown: run the gate.s command to read them\)$' <<<"$out"
out="$(run gate --all --repo "$r")"
check "gate --all: counts the places named and their files" grep -qE '^lint \(python\): failed · 10 places named in 5 files$' <<<"$out"
check "gate --all: no rule tally" lacks "$out" 'by rule'
check "tool-output.mjs holds no table of tool layouts or rule ids" bash -c '! grep -qE "CODE_PREFIXES|MYPY|SQUAWK|ESLINT|LOCATED|ROWS" "$1"' _ "$CHECK_SKILL/scripts/lib/tool-output.mjs"
check "tool-output.mjs stays small" test "$(wc -l < "$CHECK_SKILL/scripts/lib/tool-output.mjs")" -le 100
check "README: a failing gate shows files and lines, not rules" grep -qF 'names the files its output mentions' "$PACK/README.md"

# 7. Database code in full: the sql-review skill reads it when it is installed; when it is not,
# the report says the database code was not checked.
check "SKILL.md: full has a database step" grep -qF '**Database code.**' "$CHECK_SKILL/SKILL.md"
check "SKILL.md: the database step looks for sql-review next to this skill" grep -qF '../sql-review/SKILL.md' "$CHECK_SKILL/SKILL.md"
check "SKILL.md: sql-review runs in quick mode, unattended, on the same base" bash -c 'l=$(grep -F "**Database code.**" "$1"); grep -qF "quick" <<<"$l" && grep -qF -- "--unattended" <<<"$l" && grep -qF -- "--base" <<<"$l"' _ "$CHECK_SKILL/SKILL.md"
check "SKILL.md: the script's migration note is one of the reasons to run it" bash -c 'grep -F "**Database code.**" "$1" | grep -qF "migration steps"' _ "$CHECK_SKILL/SKILL.md"
check "SKILL.md: without sql-review the database code is reported as not checked" bash -c 'grep -F "**Database code.**" "$1" | grep -qF "database code (sql-review is not installed)"' _ "$CHECK_SKILL/SKILL.md"
check "SKILL.md: sql-review never starts a database from here" bash -c 'grep -F "**Database code.**" "$1" | grep -qiF "never its \`full\` mode"' _ "$CHECK_SKILL/SKILL.md"
check "README: full runs sql-review on database code when it is installed" grep -qF 'runs `sql-review` on it' "$PACK/README.md"

# 9. Guards the breakage test (tests/breakage.mjs) found unprotected.
# A file name git prints in quotes (it holds a quote mark) keeps its real name in a finding.
r="$(new_repo safety-quoted-name)"
put "$r" 'test/odd"name.test.ts' 'it("a", () => {});\n'
base_commit "$r"
put "$r" 'test/odd"name.test.ts' 'it.only("a", () => {});\n'
check "quoted file name: the finding names the file as it is on disk" has "$(run scan --repo "$r" --base main)" 'BAR-FOCUS-TEST · test/odd"name.test.ts:1'
# Generated folders and lockfiles are not scanned.
r="$(new_repo safety-skipped)"
put "$r" package-lock.json '{}\n'
base_commit "$r"
put "$r" vendor/lib.test.js 'it.only("v", () => {});\n'
put "$r" package-lock.json '{ "note": "it.only(" }\n'
put "$r" src/own.test.js 'it.only("o", () => {});\n'
out="$(run scan --repo "$r" --base main)"
check "skipped paths: a vendored file is not scanned" lacks "$out" 'vendor/lib.test.js'
check "skipped paths: a lockfile is not scanned" lacks "$out" 'package-lock.json'
check "skipped paths: the repository's own file still is" has "$out" 'BAR-FOCUS-TEST · src/own.test.js:1'
# A manifest change that leaves the dependencies alone does not make the lockfile stale.
r="$(new_repo safety-lock)"
put "$r" package.json '{ "name": "x", "scripts": { "test": "vitest" }, "dependencies": { "express": "^4" } }\n'
put "$r" package-lock.json '{}\n'
base_commit "$r"
put "$r" package.json '{ "name": "x", "scripts": { "test": "vitest run" }, "dependencies": { "express": "^4" } }\n'
check "lockfile: a manifest change outside the dependencies is not flagged" lacks "$(run deps --repo "$r" --base main)" '· DEP-LOCKFILE-STALE ·'
# An unstaged edit in a generated folder does not stop a whole-project gate, and a staged file is
# not counted as an edit outside the commit.
r="$(gate_repo safety-unstaged-vendor)"
put "$r" app/a.py 'ok = 1\n'
put "$r" vendor/v.py 'ok = 1\n'
base_commit "$r"
put "$r" app/a.py 'ok = 2\n'
git -C "$r" add app/a.py
put "$r" vendor/v.py 'ok = 2\n'
out="$( (cd "$WORK" && node "$SCRIPT" gate --staged --repo "$r") 2>&1)"; code=$?
check "whole-project gate: an unstaged edit in a vendored folder does not stop the commit" test "$code" = 0
check "whole-project gate: and nothing is refused" lacks "$out" 'unstaged'
# Files that fit one command line are passed to a gate in one run, not one run each.
r="$(gate_repo safety-batches)"
sed -i.bak 's|lint: {python: "sh tools/lint.sh {files}"|lint: {python: "echo run >> .runs.log; sh tools/lint.sh {files}"|' "$r/code-quality-rules.md"
printf '.runs.log\n' >> "$r/.gitignore"
base_commit "$r"
for f in a b c; do put "$r" "app/$f.py" 'x = 1\n'; done
git -C "$r" add -A
(cd "$WORK" && node "$SCRIPT" gate --staged --repo "$r") >/dev/null 2>&1
check "batches: three files go to the lint tool in one run" test "$(wc -l < "$r/.runs.log")" -eq 1
# A skip pattern in a file that is not a test is not a skipped test.
r="$(new_repo safety-not-a-test)"
base_commit "$r"
put "$r" src/runner.ts "export const later = () => it.only('x', () => {});\n"
out="$(run scan --repo "$r" --base main)"
check "test files only: it.only in a source file is not a focused test" lacks "$out" '· BAR-FOCUS-TEST ·'
# The lockfile check compares the dependency lines of a TOML manifest, and nothing else in it.
r="$(new_repo safety-lock-toml)"
put "$r" pyproject.toml '[project]\nname = "x"\ndependencies = [\n  "requests",\n]\n\n[tool.ruff]\nline-length = 100\n'
put "$r" uv.lock 'x\n'
base_commit "$r"
put "$r" pyproject.toml '[project]\nname = "x"\ndependencies = [\n  "requests",\n]\n\n[tool.ruff]\nline-length = 120\n'
check "lockfile (TOML): a change outside the dependencies is not flagged" lacks "$(run deps --repo "$r" --base main)" '· DEP-LOCKFILE-STALE ·'
put "$r" pyproject.toml '[project]\nname = "x"\ndependencies = [\n  "requests",\n  "httpx",\n]\n\n[tool.ruff]\nline-length = 100\n'
check "lockfile (TOML): a dependency added inside a list over several lines is flagged" has "$(run deps --repo "$r" --base main)" '· DEP-LOCKFILE-STALE · pyproject.toml'

# 10. After the final review: what the script cannot know exactly, it does not judge.
# Imports are not read; the language's own dependency tool is named.
r="$(new_repo safety-imports)"
put "$r" package.json '{ "dependencies": { "express": "^4" }, "devDependencies": { "vitest": "^1", "@types/estree": "^1" } }\n'
put "$r" pyproject.toml '[project]\ndependencies = ["requests"]\n'
base_commit "$r"
put "$r" src/a.ts "import leftPad from 'left-pad';\nimport type { Node } from 'estree';\nimport { User } from 'src/users/user';\nimport { test } from 'bun:test';\n"
put "$r" vitest.setup.ts "import 'vitest';\n"
put "$r" app/b.py 'import numpy\nfrom app.db import get_db\n'
out="$(run --repo "$r" --base main)"
check "imports: no import is judged" bash -c '! grep -qE "DEP-UNDECLARED|DEP-DEV-AT-RUNTIME|DEP-NOT-INSTALLED" <<<"$1"' _ "$out"
check "imports: JavaScript/TypeScript is named as not checked, with a tool" grep -qE '^NOT CHECKED: .*JavaScript/TypeScript imports against the manifest \(run a dependency checker such as knip or depcheck\)' <<<"$out"
check "imports: Python is named as not checked, with a tool" grep -qE '^NOT CHECKED: .*Python imports against the manifest \(run a dependency checker such as deptry\)' <<<"$out"
check "imports: the run does not fail on them" test "$(rc --repo "$r" --base main)" = 0
check "imports: no package name from the code is printed" bash -c '! grep -qE "left-pad|estree|numpy" <<<"$1"' _ "$out"
# Migrations are not read; a changed migration file is named.
r="$(new_repo safety-migrations)"
base_commit "$r"
put "$r" alembic/versions/0010_drop.py 'def upgrade():\n    op.drop_column("orders", "legacy")\n    op.execute("DELETE FROM sessions")\n'
put "$r" db/migrations/050_plain.sql 'ALTER TABLE orders DROP KEY idx_orders_user;\nDROP TABLE carts;\n'
put "$r" shop/migrations/0002_drop.py 'class Migration:\n    operations = [migrations.RemoveField("order", "note")]\n'
put "$r" src/service.py 'conn.execute("DELETE FROM t")\n'
out="$(run scan --repo "$r" --base main)"
check "migrations: no step is judged" lacks "$out" 'MIG-DESTRUCTIVE'
check "migrations: the changed files are named as not checked" grep -qE '^NOT CHECKED: .*migration steps \(alembic/versions/0010_drop\.py, db/migrations/050_plain\.sql, shop/migrations/0002_drop\.py\): read them, run a SQL linter such as squawk as a gate, or run sql-review' <<<"$out"
check "migrations: code outside the migration folders is not named" bash -c '! grep "^NOT CHECKED" <<<"$1" | grep -q "src/service.py"' _ "$out"
check "migrations: no note when the change has none" lacks "$(run scan --repo "$(new_repo safety-migrations-none)" --base HEAD 2>&1)" 'migration steps'
# Tool settings: strictness switches are judged; rule and ignore lists are named, not read; a new
# settings file has nothing to compare with.
r="$(new_repo safety-settings)"
put "$r" tsconfig.json '{\n  "compilerOptions": {\n    "strict": true\n  }\n}\n'
put "$r" pyproject.toml '[tool.ruff.lint]\nignore = ["E501"]\n'
base_commit "$r"
put "$r" tsconfig.json '{\n  "compilerOptions": {\n    "strict": false\n  }\n}\n'
put "$r" pyproject.toml '[tool.ruff.lint]\nignore = ["E501", "D", "S608"]\n'
put "$r" eslint.config.mjs 'export default [{ rules: { "no-console": "off" } }];\n'
put "$r" mypy.ini '[mypy]\nignore_errors = true\n'
out="$(run scan --repo "$r" --base main)"
check "settings: a strictness switch is not judged" lacks "$out" 'tsconfig.json:3'
check "settings: no settings file gives a finding" has "$out" '0 findings'
check "settings: no rule code from the change is printed" bash -c '! grep -qE "S608|E501|no-console" <<<"$1"' _ "$out"
check "settings: the changed settings files are named as not checked" grep -qE '^NOT CHECKED: .*; tool settings \(.*pyproject\.toml.*\): read the change' <<<"$out"
# A method or function called fit() is not a focused test; fit('name', ...) and the focus forms
# that cannot be anything else are.
r="$(new_repo safety-focus)"
base_commit "$r"
put "$r" tests/test_model.py 'def test_fit():\n    model.fit(rows.x, rows.y)\n'
put "$r" web/a.test.ts "fitAddon.fit();\nfit(rows, 2);\nfdescribe('y', () => {});\nit.only('z', () => {});\nfit('x', () => {});\n"
out="$(run scan --repo "$r" --base main)"
check "focus: model.fit() in a Python test is not a focused test" lacks "$out" 'tests/test_model.py'
check "focus: a fit() call in a JavaScript test is not judged" bash -c '! grep -qE "BAR-FOCUS-TEST · web/a.test.ts:(1|2)( |$)" <<<"$1"' _ "$out"
check "focus: fit with a test name in quotes is blocking" grep -qF 'BAR-FOCUS-TEST · web/a.test.ts:5' <<<"$out"
check "focus: fdescribe is still blocking" grep -qF 'BAR-FOCUS-TEST · web/a.test.ts:3' <<<"$out"
check "focus: .only is still blocking" grep -qF 'BAR-FOCUS-TEST · web/a.test.ts:4' <<<"$out"
# A relative path that fits two files of the repository names neither.
r="$(gate_repo safety-gate-subfolder)"
put "$r" src/index.ts 'export const a = 1;\n'
put "$r" frontend/src/index.ts 'export const a: number = "x";\n'
put "$r" src/only.ts 'export const b = 1;\n'
put "$r" tools/sub.sh 'echo "src/index.ts(1,14): error TS2322: not assignable"\necho "src/only.ts(1,1): error TS1: x"\nexit 1\n'
sed -i.bak 's|typescript: "sh tools/lint.sh {files}"|typescript: "sh tools/sub.sh"|' "$r/code-quality-rules.md"
base_commit "$r"
put "$r" frontend/src/index.ts 'export const a: number = "y";\n'
git -C "$r" add -A
out="$( (cd "$WORK" && node "$SCRIPT" gate --staged --repo "$r") 2>&1)"
check "gate subfolder: the gate still fails" has "$out" 'lint (typescript) failed:'
check "gate subfolder: a path that fits two files is not shown" bash -c '! grep -qE "^(frontend/)?src/index.ts" <<<"$1"' _ "$out"
check "gate subfolder: a path that fits one file is shown" grep -qxF 'src/only.ts:1:1' <<<"$out"
check "gate subfolder: the line that named neither is counted" grep -qF '(1 more line not shown' <<<"$out"
# The template's block survives a formatter.
check "template: the standards block is marked for Prettier to leave alone" bash -c 'grep -B1 "^\`\`\`yaml" "$1" | head -1 | grep -qxF "<!-- prettier-ignore -->"' _ "$TEMPLATE"
d="$WORK/std/template-ignore"; mkdir -p "$d"; cp "$TEMPLATE" "$d/code-quality-rules.md"
check "template: the block is still valid with that mark" test "$(rc standards --repo "$d")" = 0
# The documents say the same.
check "README: imports are not checked, and a tool is named" grep -qF 'Imports are not checked against the manifest' "$PACK/README.md"
check "README: migrations are not read" grep -qF 'Migrations are not read by the script' "$PACK/README.md"
check "README: linters' rule lists are not read" grep -qF 'rule lists, ignore lists and thresholds' "$PACK/README.md"
check "README: which files count as tests is stated" grep -qF 'is not seen' "$PACK/README.md"
check "README: a tool run in a subfolder is covered" grep -qF 'fits exactly one file' "$PACK/README.md"
check "no document names a rule the script no longer has" bash -c '! grep -rqE "MIG-DESTRUCTIVE|DEP-UNDECLARED|DEP-DEV-AT-RUNTIME|DEP-NOT-INSTALLED|destructive-ok" "$1/skills" "$1/README.md" "$2/llms.txt"' _ "$PACK" "$HUB"
check "the script has no rule it cannot back" bash -c '! grep -rqE "MIG-DESTRUCTIVE|DEP-UNDECLARED|DEP-DEV-AT-RUNTIME|DEP-NOT-INSTALLED" "$1"' _ "$CHECK_SKILL/scripts"
check "setup-standards.md: gate commands print root-relative paths" grep -qF 'root-relative or absolute paths' "$RULES_SKILL/references/setup-standards.md"

# 11. After the second opinion on the scan: a line pattern cannot tell added from moved, or a
# conditional skip from a switched-off test, so the scan keeps only two plain facts (a focused
# test, a deleted test file). The rest is named under NOT CHECKED for the full review.
LOWERED_BAR_NOTE='new suppressions, skipped tests, removed assertions, loosened tool settings, lowered coverage thresholds and swallowed errors (run the full review)'
r="$(new_repo safety-ordinary)"
put "$r" pkg/a_test.go 'package a\nimport "testing"\nfunc TestA(t *testing.T){\n\tif got:=1; got!=1 { t.Fatal("x") }\n}\n'
put "$r" tests/test_a.py 'def test_a():\n    assert 1\n'
put "$r" tests/test_big.py 'def test_a():\n    assert f(1) == 1\ndef test_b():\n    assert g(1) == 1\n    assert g(2) == 2\n'
put "$r" src/m.py 'x = compute(very_long_argument_one, very_long_argument_two)  # type: ignore\n'
put "$r" tsconfig.json '{ "extends": "./tsconfig.base.json", "compilerOptions": { "strict": true, "outDir": "dist" } }\n'
put "$r" tsconfig.base.json '{ "compilerOptions": { "target": "es2020" } }\n'
put "$r" pyproject.toml '[tool.mypy]\nstrict = true\n'
put "$r" .golangci.yml 'linters:\n  enable: [govet]\n'
put "$r" jest.config.js 'module.exports = { coverageThreshold: { global: { lines: 80, branches: 70 } } };\n'
base_commit "$r"
put "$r" pkg/a_test.go 'package a\nimport "testing"\nfunc TestA(t *testing.T){\n\tif testing.Short() { t.Skip("integration; needs db") }\n\tif got:=1; got!=1 { t.Fatal("x") }\n}\n'
put "$r" tests/test_a.py 'import sys, pytest\n@pytest.mark.skipif(sys.platform=="win32", reason="posix only")\ndef test_a():\n    assert 1\n'
put "$r" tests/test_big.py 'def test_a():\n    assert f(1) == 1\n'
put "$r" tests/test_other.py 'def test_b():\n    assert g(1) == 1\n    assert g(2) == 2\n'
put "$r" src/m.py 'x = compute(\n    very_long_argument_one,\n    very_long_argument_two,\n)  # type: ignore\n'
put "$r" src/util.py 'try:\n    import yaml\nexcept ImportError:\n    pass\n'
put "$r" src/a.ts 'export const f = () => fetch("/x").catch(() => {});\n'
put "$r" src/user.model.ts "@Index('idx_user_email')\nexport class User {}\n"
put "$r" tsconfig.json '{ "extends": "./tsconfig.base.json", "compilerOptions": { "outDir": "dist" } }\n'
put "$r" tsconfig.base.json '{ "compilerOptions": { "target": "es2020", "strict": true } }\n'
put "$r" pyproject.toml '[tool.mypy]\nstrict = true\n[[tool.mypy.overrides]]\nmodule = "somelib.*"\nignore_missing_imports = true\n'
put "$r" .golangci.yml 'linters:\n  disable-all: true\n  enable: [govet, errcheck, staticcheck]\n'
put "$r" jest.config.js "module.exports = { coverageThreshold: {\n  './src/legacy/': { lines: 50 },\n  global: { lines: 85, branches: 70 } } };\n"
out="$(run scan --repo "$r" --base main)"
check "ordinary change: a conditional skip, moved assertions, a moved strict setting, a mypy override, a per-path threshold, an optional import and a reformatted suppression give no finding" has "$out" '0 findings'
check "ordinary change: the run passes" test "$(rc scan --repo "$r" --base main)" = 0
check "ordinary change: what the scan left to the reviewer is named" grep -qF "NOT CHECKED: design, logic and edge cases (run the full review); $LOWERED_BAR_NOTE" <<<"$out"
check "ordinary change: the changed settings files are named" grep -qE '^NOT CHECKED: .*tool settings \(\.golangci\.yml, jest\.config\.js, pyproject\.toml and 2 more\): read the change' <<<"$out"
check "the scan checks two things only" grep -qxF 'NO FINDINGS: BAR-FOCUS-TEST, BAR-TEST-DELETED' <<<"$out"
check "the script has only the rules it can back" bash -c '! grep -rqE "BAR-(SUPPRESSION|SKIP-TEST|ASSERT-REMOVED|CONFIG-LOOSENED|THRESHOLD-LOWERED|EMPTY-CATCH)|NAME-HARDCODED" "$1"' _ "$CHECK_SKILL/scripts"
check "no document names a rule the scan no longer has" bash -c '! grep -rqE "BAR-(SUPPRESSION|SKIP-TEST|ASSERT-REMOVED|CONFIG-LOOSENED|THRESHOLD-LOWERED|EMPTY-CATCH)|NAME-HARDCODED" "$1/skills" "$1/README.md" "$1/evals" "$2/llms.txt"' _ "$PACK" "$HUB"
# The two facts it keeps.
r="$(new_repo safety-two-facts)"
put "$r" tests/test_old.py 'def test_x():\n    assert 1\n'
put "$r" web/b.test.ts "it('b', () => {});\n"
base_commit "$r"
git -C "$r" rm -q tests/test_old.py
put "$r" web/b.test.ts "it.only('b', () => {});\n"
out="$(run scan --repo "$r" --base main)"
check "kept: a deleted test file is blocking" grep -qF '🔴 BLOCKING · BAR-TEST-DELETED · tests/test_old.py' <<<"$out"
check "kept: a focused test is blocking" grep -qF '🔴 BLOCKING · BAR-FOCUS-TEST · web/b.test.ts:1' <<<"$out"
check "kept: the run fails" test "$(rc scan --repo "$r" --base main)" = 1
# A focused test is a JavaScript or TypeScript fact: the same text in another kind of file is data.
r="$(new_repo safety-focus-forms)"
put "$r" tests/helper.sh 'echo start\n'
put "$r" tests/test_a.py 'def test_a():\n    assert 1\n'
put "$r" web/c.test.ts "it('c', () => {});\n"
put "$r" jest.config.js 'module.exports = { coverageThreshold: { global: { lines: 80 } } };\n'
base_commit "$r"
put "$r" tests/helper.sh 'echo "it.only(\\"x\\", () => {});" > sample.test.ts\n'
put "$r" tests/test_a.py 'def test_a():\n    s = "describe.only("\n    assert s\n'
put "$r" web/c.test.ts "test.only.each([1])('c', () => {});\nit.concurrent.only('d', () => {});\ndescribe.only.each([1])('e', () => {});\nconst only = it.onlyIf;\n"
put "$r" jest.config.js 'module.exports = { coverageThreshold: { global: { lines: 60 } } };\n'
out="$(run scan --repo "$r" --base main)"
check "focus: the text in a shell file is not a focused test" lacks "$out" 'tests/helper.sh'
check "focus: the text in a Python file is not a focused test" lacks "$out" 'tests/test_a.py'
check "focus: .only.each is a focused test" has "$out" 'BAR-FOCUS-TEST · web/c.test.ts:1'
check "focus: .only after another modifier is a focused test" has "$out" 'BAR-FOCUS-TEST · web/c.test.ts:2'
check "focus: describe.only.each is a focused test" has "$out" 'BAR-FOCUS-TEST · web/c.test.ts:3'
check "focus: a longer name that starts with only is not" lacks "$out" 'web/c.test.ts:4'
check "settings: a test runner's settings file is named as not checked" grep -qE '^NOT CHECKED: .*tool settings \(jest\.config\.js\): read the change' <<<"$out"
# The lockfile check's two limits are written down.
check "README: a lockfile that git ignores is a stated limit" grep -qF 'lockfile that git ignores' "$PACK/README.md"
check "README: the scan's two facts are stated" grep -qF 'a focused test and a deleted test file' "$PACK/README.md"
