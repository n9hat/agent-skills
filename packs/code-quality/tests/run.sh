#!/usr/bin/env bash
# Tests for the code-quality pack: its skill files, the check.mjs script (scan, deps, standards,
# gate) against small throwaway git repos, and installation through the hub.
# Usage: packs/code-quality/tests/run.sh        (needs bash, git, node; python3 optional)
set -u

for tool in git node; do
  command -v "$tool" >/dev/null 2>&1 || { echo "packs/code-quality/tests/run.sh needs $tool; install it and run again." >&2; exit 2; }
done

PACK="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
HUB="$(cd "$PACK/../.." && pwd)"
SKILLS=(code-quality-rules code-quality-check)
CHECK_SKILL="$PACK/skills/code-quality-check"
RULES_SKILL="$PACK/skills/code-quality-rules"
STD="$RULES_SKILL/standards"
SCRIPT="$CHECK_SKILL/scripts/check.mjs"
WORK="$(mktemp -d)"
# The pack's documents: the README, and the reference document that holds the detail.
DOCS="$WORK/pack-docs.md"
cat "$PACK/README.md" "$PACK/docs/reference.md" > "$DOCS"
trap 'rm -rf "$WORK"' EXIT

pass=0
fail=0
check() {
  local desc="$1"; shift
  if "$@" >/dev/null 2>&1; then pass=$((pass + 1)); else fail=$((fail + 1)); echo "FAIL: $desc"; fi
}
fails() { ! "$@"; }
has() { grep -qF -- "$2" <<<"$1"; }
lacks() { ! grep -qF -- "$2" <<<"$1"; }

# A fresh repo on main with one base commit made from whatever setup() wrote.
new_repo() {
  local r="$WORK/repos/$1"
  mkdir -p "$r"
  git -C "$r" init -q -b main
  git -C "$r" config user.email test@example.com
  git -C "$r" config user.name test
  echo "$r"
}
base_commit() { git -C "$1" add -A && git -C "$1" commit -qm base --allow-empty; }
put() { mkdir -p "$(dirname "$1/$2")"; printf '%b' "$3" > "$1/$2"; }

# Run the script from outside the repo, by absolute path, as an uninstalled user would.
run() { (cd "$WORK" && node "$SCRIPT" "$@") 2>&1; }
rc() { (cd "$WORK" && node "$SCRIPT" "$@") >/dev/null 2>&1; echo $?; }

# --- Skill files -------------------------------------------------------------
for skill in "${SKILLS[@]}"; do
  f="$PACK/skills/$skill/SKILL.md"
  check "$skill: SKILL.md exists" test -f "$f"
  check "$skill: frontmatter name matches folder" grep -qx "name: $skill" "$f"
  check "$skill: has a description" grep -q '^description: ' "$f"
  check "$skill: is slash-only (no automatic start)" grep -qx "disable-model-invocation: true" "$f"
  check "$skill: says findings are recommendations, not a certification" grep -qi 'not a certification' "$f"
done

# Every relative file a skill points to exists, from the skill's own folder.
for skill in "${SKILLS[@]}"; do
  dir="$PACK/skills/$skill"
  while IFS= read -r ref; do
    check "$skill: referenced file exists: $ref" test -e "$dir/$ref"
  done < <(grep -oE '`(\.\./[a-z-]+/)?(scripts|templates|references)/[A-Za-z0-9._-]+`' "$dir/SKILL.md" | tr -d '`' | sort -u)
done
check "code-quality-check defaults to quick" grep -qF '`quick` when none is given' "$CHECK_SKILL/SKILL.md"
check "code-quality-check runs full only on request" grep -qF 'Run `full` only when the user asks for it by name' "$CHECK_SKILL/SKILL.md"
check "code-quality-check never edits, installs or commits" grep -qF '**Never** edit code, install dependencies, commit or push' "$CHECK_SKILL/SKILL.md"
check "code-quality-check records dismissed findings" grep -qF 'Never drop a finding silently' "$CHECK_SKILL/SKILL.md"
check "reports are saved under .reviews/" grep -qF '`.reviews/code-quality-check.md`' "$CHECK_SKILL/SKILL.md"
check "--compare defaults to the saved report" grep -qF -- '--compare [FILE]' "$CHECK_SKILL/SKILL.md"
check "README lists the report under .reviews/" grep -qF '`.reviews/code-quality-check.md`' "$DOCS"
check "no report is written to the repository root" \
  test -z "$(grep -hoE '(^|[ `(])code-quality-check\.md' "$CHECK_SKILL/SKILL.md" "$DOCS")"
check "code-quality-rules reads the one set of default rules" grep -qF '../code-quality-check/references/rules/' "$RULES_SKILL/SKILL.md"
check "code-quality-check reads the rules by group" grep -qF '`references/rules/index.md`' "$CHECK_SKILL/SKILL.md"
check "the old single rules file is gone" test ! -e "$CHECK_SKILL/references/default-rules.md"

RULES_DIR="$CHECK_SKILL/references/rules"
RULES="$(cat "$RULES_DIR"/*.md)"
for id in SOC TDD SRP OCP DIP DRY YAGNI KISS LOD IDEM ERR EDGE MAGIC TIMEOUT SEC OBS WIRE DEPS NAME DB-NORM DB-KEYS DB-MIGRATE DOC-HEADER DOC-README CLOUD-SECRETS CLOUD-IAM CLOUD-RETRY CLOUD-DUP; do
  check "default rules define $id" grep -qE "^### $id( |$)" <<<"$RULES"
  check "rule $id is defined only once" test "$(grep -cE "^### $id( |$)" <<<"$RULES")" = 1
done
for f in "$RULES_DIR"/*.md; do
  [ "${f##*/}" = index.md ] && continue
  check "rule group ${f##*/} starts with an 'Applies to:' line" grep -q '^Applies to: ' <(head -1 "$f")
  check "rule group ${f##*/} is listed in index.md" grep -qF "(${f##*/})" "$RULES_DIR/index.md"
done
check "default rules cover Serverless Framework" grep -qF 'Serverless Framework' <<<"$RULES"
check "default rules cover naming per language" grep -qF 'PEP 8' <<<"$RULES"

# Review fold-in: plain-word brief, merge-request base, questions for the author, lean descriptions.
check "brief prints plain titles, not rule IDs" grep -qF 'plain titles, no rule IDs' "$CHECK_SKILL/SKILL.md"
check "skill asks for the target branch of a merge request" grep -qF 'which branch the merge request targets' "$CHECK_SKILL/SKILL.md"
check "full collects questions only a person can answer" grep -qF '❔' "$CHECK_SKILL/SKILL.md"
check "report template has a 'Waiting on you' section" grep -qE '^## Waiting on you' "$CHECK_SKILL/templates/report.md"
check "console summary shows questions for the person" grep -qF '❔' "$CHECK_SKILL/templates/summary.md"
check "templates tell the agent to leave their own note out" \
  test "$(grep -lF 'Leave this comment out' "$CHECK_SKILL"/templates/report.md "$CHECK_SKILL"/templates/summary.md | wc -l)" -eq 2
for skill in "${SKILLS[@]}"; do
  d="$(sed -n 's/^description: //p' "$PACK/skills/$skill/SKILL.md")"
  check "$skill: description stays under 450 characters (it costs tokens every turn)" test "${#d}" -lt 450
done
check "README has a tool support table" grep -qE '^## Tool support' "$DOCS"
check "README explains checking a merge request" grep -qE '^## Checking a merge request' "$DOCS"

REPORT="$CHECK_SKILL/templates/report.md"
check "report template orders icons red, amber, yellow, green" \
  test "$(grep -oE '🔴|🟠|🟡|🟢' "$REPORT" | awk '!s[$0]++' | tr -d '\n')" = '🔴🟠🟡🟢'
result_then_not_checked() { awk '/^RESULT: /{r=NR} /^NOT CHECKED: /{if (r && NR==r+1) ok=1} END{exit !ok}' "$1"; }
check "report template folds RESULT and NOT CHECKED onto two lines" result_then_not_checked "$REPORT"
check "report template keeps NOT CHECKED off the RESULT line" fails grep -qE '^RESULT: .*NOT CHECKED' "$REPORT"
check "report template says not a certification" grep -qi 'not a certification' "$REPORT"

SUMMARY="$CHECK_SKILL/templates/summary.md"
check "console summary template exists" test -f "$SUMMARY"
check "console summary folds RESULT and NOT CHECKED onto two lines" result_then_not_checked "$SUMMARY"
check "console summary uses plain severity words" grep -qF 'must fix' "$SUMMARY"
check "console summary carries no evidence/fix/verify blocks" fails grep -qE '^\s+(evidence|fix|verify):' "$SUMMARY"
check "console summary says not a certification" grep -qi 'not a certification' "$SUMMARY"
check "skill prints the human summary on the console" grep -qF 'templates/summary.md' "$CHECK_SKILL/SKILL.md"
check "skill asks every run whether to save the detailed report, default no" grep -qF 'every run' "$CHECK_SKILL/SKILL.md"
check "skill does not ask when nobody is there to answer" grep -qi 'unattended' "$CHECK_SKILL/SKILL.md"
check "rules template exists" test -f "$RULES_SKILL/templates/code-quality-rules.md"
check "agents block is marked for in-place updates" \
  test "$(grep -cE '<!-- code-quality:(begin|end) -->' "$RULES_SKILL/templates/agents-block.md")" = 2
check "agents block works without the skill installed" grep -qF 'code-quality-rules.md' "$RULES_SKILL/templates/agents-block.md"
check "agents note has an on/off line" grep -qE '^Authoring checks: on' "$RULES_SKILL/templates/agents-block.md"
check "agents note says fix before moving on" grep -qF 'fix what it reports before moving on' "$RULES_SKILL/templates/agents-block.md"
check "rules skill explains switching the note off by hand" grep -qF 'Authoring checks: off' "$RULES_SKILL/SKILL.md"
check "rules skill keeps the person's on/off choice when it updates the note" grep -qF "keep the person's on/off choice" "$RULES_SKILL/SKILL.md"
check "check skill honours Authoring checks: off" grep -qF 'Authoring checks: off' "$CHECK_SKILL/SKILL.md"
check "README explains the on/off switch" grep -qF 'Authoring checks: off' "$DOCS"

check "check.mjs exists" test -f "$SCRIPT"
check "the script uses only Node built-ins and its own modules (no npm install)" \
  test -z "$(cat "$SCRIPT" "$CHECK_SKILL"/scripts/lib/*.mjs | grep -E "^import |require\(" | grep -vE "from '(node:[a-z_/]+|\./[a-z-]+\.mjs|\./lib/[a-z-]+\.mjs)'")"
check "no script module exceeds the default 400-line file limit" \
  test -z "$(wc -l "$SCRIPT" "$CHECK_SKILL"/scripts/lib/*.mjs | awk '$2 != "total" && $1 > 400')"

# --- scan: the two facts the script states (a focused test, a deleted test file) ---------
r="$(new_repo many-focused)"
base_commit "$r"
put "$r" many.test.ts "$(for i in $(seq 1 12); do printf 'it.only("t%s", () => {});\\n' "$i"; done)"
out="$(run scan --repo "$r" --base main)"
check "output caps each rule at 10 findings" test "$(grep -c 'BAR-FOCUS-TEST · many.test.ts' <<<"$out")" = 10
check "output says how many more were found" grep -qF '… and 2 more BAR-FOCUS-TEST findings (--all lists them)' <<<"$out"
check "summary still counts every finding" grep -qE '^12 findings' <<<"$out"
out="$(run scan --repo "$r" --base main --all)"
check "--all lists every finding" test "$(grep -c 'BAR-FOCUS-TEST · many.test.ts' <<<"$out")" = 12
check "--all prints no '… and N more' line" lacks "$out" '… and'
check "the cap line says how to see the rest" grep -qF '(--all lists them)' <<<"$(run scan --repo "$r" --base main)"
check "skill uses --all when it needs every finding" grep -qF 'run it again with `--all`' "$CHECK_SKILL/SKILL.md"

r="$(new_repo removed-focus)"
put "$r" a.test.ts 'it.only("a", () => {});\n'
base_commit "$r"
put "$r" a.test.ts 'it("a", () => {});\n'
out="$(run scan --repo "$r" --base main)"
check "scan ignores a removed focus" lacks "$out" '· BAR-FOCUS-TEST ·'

r="$(new_repo tests)"
put "$r" test/gone.test.ts 'it("g", () => { expect(1).toBe(1); });\n'
put "$r" test/moved.test.ts 'it("m", () => { expect(1).toBe(1); });\nit("n", () => { expect(2).toBe(2); });\n'
put "$r" src/gone.ts 'export const gone = 1;\n'
base_commit "$r"
rm "$r/test/gone.test.ts" "$r/src/gone.ts"
mkdir -p "$r/test/unit" && git -C "$r" mv test/moved.test.ts test/unit/moved.test.ts
put "$r" test/new.test.ts 'it.skip("s", () => {});\ndescribe.only("o", () => {});\nfdescribe("f", () => {});\n'
put "$r" src/runner.ts 'export const one = () => it.only("x", () => {});\n'
out="$(run scan --repo "$r" --base main)"
check "scan flags describe.only" grep -qE '🔴 BLOCKING · BAR-FOCUS-TEST · test/new.test.ts:2' <<<"$out"
check "scan flags fdescribe" grep -qE '🔴 BLOCKING · BAR-FOCUS-TEST · test/new.test.ts:3' <<<"$out"
check "scan does not judge a skipped test" lacks "$out" 'test/new.test.ts:1'
check "a focus pattern in a file that is not a test is not a focused test" lacks "$out" 'src/runner.ts'
check "scan flags a deleted test file" grep -qE '🔴 BLOCKING · BAR-TEST-DELETED · test/gone.test.ts' <<<"$out"
check "a deleted source file is not a deleted test" lacks "$out" 'src/gone.ts'
check "a moved test file is not a deleted test" lacks "$out" 'moved.test.ts'
check "blocking findings exit 1" test "$(rc scan --repo "$r" --base main)" = 1

# --- report: ordering, fix lines ----------------------------------------------
r="$(new_repo ordering)"
put "$r" package.json '{ "dependencies": { "express": "^4" } }\n'
put "$r" package-lock.json '{}\n'
base_commit "$r"
put "$r" package.json '{ "dependencies": { "express": "^4", "zod": "^3" } }\n'
put "$r" src/c.test.ts 'it.only("x", () => {});\n'
out="$(run --repo "$r" --base main)"
first_red="$(grep -nE '^🔴' <<<"$out" | head -1 | cut -d: -f1)"
first_amber="$(grep -nE '^🟠' <<<"$out" | head -1 | cut -d: -f1)"
check "findings ordered red before amber" test "${first_red:-99}" -lt "${first_amber:-0}"
check "findings carry a fix line" test "$(grep -cE '^   fix: ' <<<"$out")" = 2

r="$(new_repo clean)"
put "$r" a.ts 'export const a = 1;\n'
base_commit "$r"
put "$r" a.ts 'export const a = 2;\n'
out="$(run scan --repo "$r" --base main)"
check "clean change reports 0 findings" grep -qE '^0 findings' <<<"$out"
put "$r" one.test.ts 'it.only("y", () => {});\n'
check "one finding is singular" grep -qE '^1 finding · 🔴 1 · 🟠 0 · 🟡 0$' <<<"$(run scan --repo "$r" --base main)"
rm "$r/one.test.ts"
check "clean change exits 0" test "$(rc scan --repo "$r" --base main)" = 0
check "summary states what was not checked" grep -qE '^NOT CHECKED: ' <<<"$out"

ln -s "$WORK/no-such-target" "$r/broken-link"
check "an untracked broken symlink is skipped, not a crash" test "$(rc scan --repo "$r" --base main)" = 0
git -C "$r" config diff.noprefix true
git -C "$r" config diff.mnemonicPrefix true
put "$r" src/p.test.ts 'it.only("p", () => {});\n'
git -C "$r" add src/p.test.ts
check "paths survive the user's diff.noprefix / mnemonicPrefix settings" \
  grep -qE 'BAR-FOCUS-TEST · src/p.test.ts:1' <<<"$(run scan --repo "$r" --base main)"
git -C "$r" rm -q --cached src/p.test.ts && rm "$r/src/p.test.ts"
check "not a git repo exits 2" test "$(rc scan --repo "$WORK")" = 2
check "unknown base exits 2" test "$(rc scan --repo "$r" --base no-such-branch)" = 2
check "unknown command exits 2" test "$(rc frobnicate)" = 2

# Default base: a feature branch is compared with main without --base.
r="$(new_repo default-base)"
base_commit "$r"
git -C "$r" switch -q -c feat
put "$r" x.test.ts 'it.only("x", () => {});\n'
git -C "$r" add -A && git -C "$r" commit -qm feat
out="$(run scan --repo "$r")"
check "default base finds main" grep -qE 'BAR-FOCUS-TEST · x.test.ts:1' <<<"$out"

# --- deps: JavaScript / TypeScript -------------------------------------------
r="$(new_repo deps-js)"
put "$r" package.json '{ "dependencies": { "express": "^4", "zod": "^3", "@scope/pkg": "1" }, "devDependencies": { "vitest": "^1" } }\n'
put "$r" package-lock.json '{}\n'
mkdir -p "$r/node_modules/express" "$r/node_modules/@scope/pkg" "$r/node_modules/vitest"
printf 'node_modules/\n' > "$r/.gitignore"
base_commit "$r"
put "$r" src/app.ts "import express from 'express';\nimport fs from 'node:fs';\nimport path from 'path';\nimport { a } from './a';\nimport { b } from '@/b';\nimport sub from '@scope/pkg/sub';\nimport _ from 'lodash';\nimport { vi } from 'vitest';\nimport { z } from 'zod';\nconst c = require('chalk');\n"
put "$r" test/app.test.ts "import { it } from 'vitest';\n"
out="$(run deps --repo "$r" --base main)"

put "$r" package.json '{ "dependencies": { "express": "^4", "zod": "^3", "@scope/pkg": "1", "chalk": "5" }, "devDependencies": { "vitest": "^1" } }\n'
out="$(run deps --repo "$r" --base main)"
check "deps flags manifest changed without lockfile" grep -qE '🟠 SHOULD FIX · DEP-LOCKFILE-STALE · package.json' <<<"$out"
put "$r" package-lock.json '{ "changed": true }\n'
out="$(run deps --repo "$r" --base main)"
check "deps accepts manifest and lockfile changed together" lacks "$out" '· DEP-LOCKFILE-STALE ·'

r="$(new_repo deps-no-modules)"
put "$r" package.json '{ "dependencies": { "express": "^4" } }\n'
base_commit "$r"
put "$r" a.js "const e = require('express');\n"
out="$(run deps --repo "$r" --base main)"

r="$(new_repo deps-no-manifest)"
base_commit "$r"
for f in a b c; do put "$r" "lib/$f.mjs" "import fs from 'node:fs';\n"; done
out="$(run deps --repo "$r" --base main)"
check "the grouped entry does not list each file" lacks "$out" 'lib/a.mjs'

# --- findings from the review of the pushed branch -----------------------------
# A user's diff prefix settings do not shift the paths (Git 2.45+ reads these two).
r="$(new_repo diff-prefix)"
put "$r" a.txt 'a\n'
base_commit "$r"
git -C "$r" config diff.srcPrefix src/
git -C "$r" config diff.dstPrefix dst/
put "$r" tests/b.test.ts 'describe.only("o", () => {});\n'
git -C "$r" add -A
out="$(run scan --repo "$r" --base main)"
check "diff prefix settings do not shift the paths" grep -qE 'BAR-FOCUS-TEST · tests/b.test.ts:1' <<<"$out"
check "diff prefix settings leave no prefix in a path" lacks "$out" 'dst/'

r="$(new_repo deps-new-manifest)"
put "$r" package.json '{ "name": "root" }\n'
put "$r" package-lock.json '{}\n'
base_commit "$r"
put "$r" pkg/package.json '{ "name": "pkg" }\n'
out="$(run deps --repo "$r" --base main)"
check "a new manifest with no dependencies is not a stale lockfile" lacks "$out" '· DEP-LOCKFILE-STALE ·'
put "$r" pkg/package.json '{ "name": "pkg", "dependencies": { "zod": "^3" } }\n'
out="$(run deps --repo "$r" --base main)"
check "a new manifest with dependencies and no lockfile change is flagged" grep -qE 'DEP-LOCKFILE-STALE · pkg/package.json' <<<"$out"

r="$(new_repo deps-sub-lock)"
put "$r" package.json '{ "name": "root" }\n'
put "$r" package-lock.json '{}\n'
put "$r" pkg/package.json '{ "dependencies": { "zod": "^3" } }\n'
put "$r" pkg/package-lock.json '{}\n'
base_commit "$r"
put "$r" pkg/package.json '{ "dependencies": { "zod": "^3", "chalk": "5" } }\n'
put "$r" package-lock.json '{ "changed": true }\n'
out="$(run deps --repo "$r" --base main)"
check "a changed root lockfile does not hide a stale lockfile beside the manifest" grep -qE 'DEP-LOCKFILE-STALE · pkg/package.json — Dependencies changed but pkg/package-lock.json did not' <<<"$out"

r="$(new_repo deps-overrides)"
put "$r" package.json '{ "dependencies": { "zod": "^3" } }\n'
put "$r" package-lock.json '{}\n'
put "$r" py/pyproject.toml '[project]\ndependencies = ["requests"]\n\n[tool.setuptools.packages.find]\nwhere = ["src"]\n'
put "$r" py/uv.lock 'version = 1\n'
put "$r" pip/Pipfile '[packages]\nrequests = "*"\n'
put "$r" pip/Pipfile.lock '{}\n'
base_commit "$r"
put "$r" package.json '{ "dependencies": { "zod": "^3" }, "overrides": { "semver": "7.6.0" } }\n'
put "$r" py/pyproject.toml '[project]\ndependencies = ["requests"]\n\n[tool.setuptools.packages.find]\nwhere = ["lib"]\n'
put "$r" pip/Pipfile '[packages]\nrequests = "*"\nhttpx = "*"\n'
out="$(run deps --repo "$r" --base main)"
check "an overrides entry changes what the lockfile resolves" grep -qE 'DEP-LOCKFILE-STALE · package.json' <<<"$out"
check "a setuptools packages section is not a dependency section" lacks "$out" 'py/pyproject.toml'
check "a Pipfile packages section is a dependency section" grep -qE 'DEP-LOCKFILE-STALE · pip/Pipfile' <<<"$out"

r="$(new_repo deps-moved-manifest)"
put "$r" package.json '{ "dependencies": { "zod": "^3" } }\n'
put "$r" package-lock.json '{}\n'
base_commit "$r"
mkdir -p "$r/app" && git -C "$r" mv package.json app/package.json
out="$(run deps --repo "$r" --base main)"
check "a manifest moved without edits is not a stale lockfile" lacks "$out" '· DEP-LOCKFILE-STALE ·'

# A change with no content lines (an empty file deleted, a file moved as it is) is still a change.
r="$(new_repo no-content-changes)"
put "$r" test/empty.test.ts ''
put "$r" test/kept.test.ts 'it("k", () => {});\n'
put "$r" 'test/sp ace.test.ts' ''
base_commit "$r"
rm "$r/test/empty.test.ts" "$r/test/sp ace.test.ts"
mkdir -p "$r/test/unit" && git -C "$r" mv test/kept.test.ts test/unit/kept.test.ts
out="$(run scan --repo "$r" --base main)"
check "a deleted empty test file is a deleted test" grep -qE 'BAR-TEST-DELETED · test/empty.test.ts' <<<"$out"
check "a deleted empty test file with a space in its name is a deleted test" grep -qF 'BAR-TEST-DELETED · test/sp ace.test.ts' <<<"$out"
check "a test file moved as it is is not a deleted test" lacks "$out" 'kept.test.ts'

r="$(new_repo focus-fit)"
put "$r" a.txt 'a\n'
base_commit "$r"
put "$r" test/j.spec.ts 'fit("works", () => {});\nmodel.fit(data);\nbenefit("x");\nfit(data, 2);\n'
out="$(run scan --repo "$r" --base main)"
check "scan flags fit(" grep -qE 'BAR-FOCUS-TEST · test/j.spec.ts:1' <<<"$out"
check "a method named fit is not a focused test" lacks "$out" 'j.spec.ts:2'
check "a word ending in fit is not a focused test" lacks "$out" 'j.spec.ts:3'
check "a function named fit with no test name is not a focused test" lacks "$out" 'j.spec.ts:4'

# Untracked files in generated folders are counted, not read.
r="$(new_repo untracked-generated)"
put "$r" a.txt 'a\n'
base_commit "$r"
put "$r" dist/blob.bin 'x\0y\n'
put "$r" src/new.ts 'export const n = 1;\n'
out="$(run scan --repo "$r" --base main)"
check "an untracked file in a generated folder is not read" lacks "$out" 'untracked file skipped'
check "an untracked file in a generated folder is counted as generated" has "$out" '1 changed file in build, vendor, dist or generated folders skipped'

check "GitHub CI says which package managers it installs for" grep -qiE 'pnpm' "$RULES_SKILL/templates/ci/github-actions.yml"
check "GitLab CI says which package managers it installs for" grep -qiE 'pnpm' "$RULES_SKILL/templates/ci/gitlab-ci.yml"
check "GitHub CI says the script comes from the pull request" grep -qF 'script itself' "$RULES_SKILL/templates/ci/github-actions.yml"
check "GitLab CI says the script comes from the merge request" grep -qF 'script itself' "$RULES_SKILL/templates/ci/gitlab-ci.yml"
check "README says CI runs the change's own copy of the script" grep -qF "change's own copy of the script" "$DOCS"

# --- deps: Python -------------------------------------------------------------
r="$(new_repo deps-py)"
put "$r" requirements.txt 'requests==2.31\nPyYAML>=6\n'
put "$r" mypkg/__init__.py ''
base_commit "$r"
put "$r" app.py 'import os\nimport json\nimport requests\nimport yaml\nimport mypkg\nfrom . import sibling\nimport numpy as np\nfrom pandas import DataFrame\n'
out="$(run deps --repo "$r" --base main)"

r="$(new_repo deps-py-lock)"
put "$r" pyproject.toml '[project]\ndependencies = ["requests"]\n'
put "$r" uv.lock 'version = 1\n'
base_commit "$r"
put "$r" pyproject.toml '[project]\ndependencies = ["requests", "httpx"]\n'
out="$(run deps --repo "$r" --base main)"
check "deps flags pyproject changed without uv.lock" grep -qE 'DEP-LOCKFILE-STALE · pyproject.toml' <<<"$out"

r="$(new_repo deps-go)"
put "$r" go.mod 'module x\n'
base_commit "$r"
put "$r" main.go 'package main\nimport "github.com/acme/thing"\n'
out="$(run deps --repo "$r" --base main)"
check "deps says Go imports are not checked" grep -qE '^NOT CHECKED: .*Go' <<<"$out"

# --- default command runs scan and deps --------------------------------------
r="$(new_repo both)"
put "$r" package.json '{ "dependencies": {} }\n'
base_commit "$r"
put "$r" a.test.ts 'it.only("a", () => {});\n'
out="$(run --repo "$r" --base main)"
check "default runs scan" has "$out" 'BAR-FOCUS-TEST'

check "full mode gives the reviewer the earlier findings to verify one by one" grep -qF 'The reviewer gives each a verdict' "$CHECK_SKILL/SKILL.md"
check "full mode reports each earlier finding as fixed, partly fixed or not fixed" grep -qF '✔ fixed · ◐ partly · ✘ not fixed' "$CHECK_SKILL/SKILL.md"

# --- Iteration-1 feedback: secrets masked, clean rules listed, RESULT line, history -----
r="$(new_repo secrets)"
base_commit "$r"
put "$r" conf.test.ts 'const DB_PASSWORD = "Sup3r-S3cret-2026"; it.only("a", () => {});\nconst api_key = "sk_live_abcdef123456"; describe.only("b", () => {});\n'
out="$(run scan --repo "$r" --base main)"
check "script output masks a password value" lacks "$out" 'Sup3r-S3cret-2026'
check "script output masks an API key value" lacks "$out" 'sk_live_abcdef123456'
check "script output quotes no code: the title is the finding's kind" grep -qE 'BAR-FOCUS-TEST · conf.test.ts:1 — Test focused$' <<<"$out"
check "script output still gives each location" grep -qF 'conf.test.ts:2' <<<"$out"

r="$(new_repo no-findings-line)"
put "$r" package.json '{ "dependencies": {} }\n'
base_commit "$r"
put "$r" a.test.ts 'it.only("a", () => {});\n'
out="$(run --repo "$r" --base main)"
check "script lists the rules it checked with no finding" grep -qxF 'NO FINDINGS: BAR-TEST-DELETED, DEP-LOCKFILE-STALE' <<<"$out"
check "a rule with a finding is not listed as clean" fails grep -qE '^NO FINDINGS: .*BAR-FOCUS-TEST' <<<"$out"

check "skill never prints a secret's value" grep -qF 'never its value' "$CHECK_SKILL/SKILL.md"
check "report template shows a credential by its kind only" grep -qF 'credential visible (URL password)' "$CHECK_SKILL/templates/report.md"
check "report RESULT line carries only the result, the counts and the questions" \
  grep -qxF 'RESULT: <PASS | FAIL> — 🔴 <a> · 🟠 <b> · 🟡 <c> · ❔ <q>' "$CHECK_SKILL/templates/report.md"
check "console RESULT line matches the report's" \
  grep -qxF 'RESULT: <PASS | FAIL> — 🔴 <a> · 🟠 <b> · 🟡 <c> · ❔ <q>' "$CHECK_SKILL/templates/summary.md"
check "console shows one line per problem" grep -qF 'One line per problem' "$CHECK_SKILL/templates/summary.md"
check "console combines only repeats of the same kind" grep -qF '×<count>' "$CHECK_SKILL/templates/summary.md"
check "console counts questions next to problems" grep -qF '<q> questions for you' "$CHECK_SKILL/templates/summary.md"
check "skill keeps housekeeping questions out of ❔" grep -qF 'not ❔ questions' "$CHECK_SKILL/SKILL.md"
check "skill says the console lines add up to RESULT" grep -qF 'add up to the RESULT counts' "$CHECK_SKILL/SKILL.md"
check "report template asks for a runnable verify" grep -qF 'a command to run' "$CHECK_SKILL/templates/report.md"
check "report template asks for an imperative fix" grep -qF 'an instruction' "$CHECK_SKILL/templates/report.md"
check "earlier reports are kept with a timestamp" grep -qF '.reviews/code-quality-check-<YYYY-MM-DD-HHMM>.md' "$CHECK_SKILL/SKILL.md"
check "README explains the report history" grep -qF 'code-quality-check-<YYYY-MM-DD-HHMM>.md' "$DOCS"
check "IaC eval fixture: serverless.yml environment sits under provider" \
  grep -qE '^  environment:$' "$PACK/evals/check-full-iac-public-bucket/files/change/serverless.yml"
check "IaC eval fixture: serverless.yml keeps its top-level keys at column 0" \
  grep -qE '^service: shop-invoices$' "$PACK/evals/check-full-iac-public-bucket/files/change/serverless.yml"

# --- First independent full review: confirmed findings -------------------------
# Unexpected failures: one plain line and exit 2 ("could not run"), never a stack trace or exit 1.
FAKEBIN="$WORK/fakebin"
mkdir -p "$FAKEBIN"
printf '#!/usr/bin/env bash\nfor a in "$@"; do [ "$a" = diff ] && { echo "fatal: simulated" >&2; exit 128; }; done\nexec %s "$@"\n' "$(command -v git)" > "$FAKEBIN/git"
chmod +x "$FAKEBIN/git"
r="$(new_repo failing-git)"
base_commit "$r"
out="$( (cd "$WORK" && PATH="$FAKEBIN:$PATH" node "$SCRIPT" scan --repo "$r" --base main) 2>&1)"
check "a failing git command exits 2" test "$( (cd "$WORK" && PATH="$FAKEBIN:$PATH" node "$SCRIPT" scan --repo "$r" --base main) >/dev/null 2>&1; echo $?)" = 2
check "a failing git command prints one plain line, no stack trace" test "$(grep -c . <<<"$out")" = 1
check "the plain line names the script" grep -q '^check.mjs: ' <<<"$out"

r="$(new_repo unreadable)"
base_commit "$r"
put "$r" locked.txt 'x\n'
chmod 000 "$r/locked.txt"
out="$(run scan --repo "$r" --base main)"
check "an unreadable untracked file is skipped, not a crash" test "$(rc scan --repo "$r" --base main)" = 0
check "skipped untracked files are listed under NOT CHECKED" grep -qE '^NOT CHECKED: .*1 untracked file skipped' <<<"$out"
chmod 644 "$r/locked.txt"

r="$(new_repo spaces)"
mkdir -p "$r/my tests"
put "$r" "my tests/a b.test.js" 'it("a", () => {\n  expect(1).toBe(1);\n  expect(2).toBe(2);\n});\n'
base_commit "$r"
put "$r" "my tests/a b.test.js" 'it.only("a", () => {\n  expect(1).toBe(1);\n});\n'
check "a path with spaces is scanned" grep -qF 'BAR-FOCUS-TEST · my tests/a b.test.js:1' <<<"$(run scan --repo "$r" --base main)"

r="$(new_repo hunk-lines-like-headers)"
put "$r" q.test.js 'a();\n-- old note\n'
base_commit "$r"
put "$r" q.test.js 'a();\n++ odd line\nit.only("x", () => {});\n'
out="$(run scan --repo "$r" --base main)"
check "lines inside a hunk that look like ---/+++ headers are read as content" grep -qF 'BAR-FOCUS-TEST · q.test.js:3' <<<"$out"

r="$(new_repo mask-more)"
base_commit "$r"
put "$r" s.test.ts 'password = "abc#defgh"; it.only("a", () => {});\nsecret = "two words here"; it.only("b", () => {});\nDB = "postgres://u:hunter2@h/db"; it.only("c", () => {});\nAUTH = "Bearer eyJhbGciOiJIUzI1NiJ9xyz"; it.only("d", () => {});\n'
out="$(run scan --repo "$r" --base main --all)"
for leak in 'abc#defgh' 'two words here' 'hunter2' 'eyJhbGciOiJIUzI1NiJ9xyz'; do
  check "script output does not leak '$leak'" lacks "$out" "$leak"
done
check "a short secret's finding quotes no code" grep -qE 's.test.ts:1 — Test focused$' <<<"$out"

r="$(new_repo ts-jsonc)"
put "$r" package.json '{ "dependencies": {} }\n'
put "$r" tsconfig.json '{\n  /* aliases */\n  "compilerOptions": {\n    "paths": { "app/*": ["src/*"], }, // trailing\n  },\n}\n'
base_commit "$r"
put "$r" y.ts "import x from 'app/x';\n"
put "$r" tsconfig.json '{ this is not json'

r="$(new_repo wrapped-import)"
put "$r" package.json '{ "dependencies": {} }\n'
base_commit "$r"
put "$r" x.js "const a = 1;\nimport {\n  pad,\n  trim,\n} from 'left-pad';\nimport type {\n  T,\n} from 'types-only';\n"
out="$(run deps --repo "$r" --base main)"

r="$(new_repo py-manifest-deleted)"
put "$r" requirements.txt 'requests\n'
base_commit "$r"
rm "$r/requirements.txt"
put "$r" app.py 'import foo\n'
check "a deleted manifest does not crash the run" test "$(rc deps --repo "$r" --base main)" = 0
check "with no manifest left, Python imports are NOT CHECKED" grep -qE '^NOT CHECKED: .*Python imports' <<<"$(run deps --repo "$r" --base main)"

r="$(new_repo ignore-list)"
put "$r" pyproject.toml '[tool.ruff]\nignore = ["E501", "W503"]\n'
base_commit "$r"
put "$r" pyproject.toml '[tool.ruff]\nignore = ["E501"]\n'
check "narrowing an ignore list is not reported as loosened" lacks "$(run scan --repo "$r" --base main)" '· BAR-CONFIG-LOOSENED ·'
put "$r" pyproject.toml '[tool.ruff]\nignore = [\n  "E501",\n  "W503",\n  "E999",\n]\n'

check "skill asks before running a branch's own commands when someone else wrote it" grep -qF 'did not write' "$CHECK_SKILL/SKILL.md"
check "skill runs check-only gate variants" grep -qF 'check-only' "$CHECK_SKILL/SKILL.md"
check "skill says the script's exit code ignores accepted exceptions" grep -qF 'does not know about accepted exceptions' "$CHECK_SKILL/SKILL.md"

# --- The reviewer's smaller (🟡) findings ---------------------------------------

r="$(new_repo py-local-modules)"
put "$r" requirements.txt 'requests-oauthlib\ngoogle-cloud-storage\n'
put "$r" tools/legacy/requests.py ''
put "$r" app/helpers.py ''
base_commit "$r"
put "$r" app/main.py 'import requests\nimport helpers\nfrom google.cloud import storage\n'
out="$(run deps --repo "$r" --base main)"
check "a sibling module is local" fails grep -qE "app/main.py:2 " <<<"$out"
check "a namespace package matches its declared distribution" fails grep -qE "app/main.py:3 " <<<"$out"

r="$(new_repo skipped-folders)"
base_commit "$r"
put "$r" src/build/gen.ts '// @ts-ignore\nexport const x = 1;\n'
check "changed files in build/vendor/dist/generated folders are listed as skipped" \
  grep -qE '^NOT CHECKED: .*1 changed file in build, vendor, dist or generated folders skipped' <<<"$(run scan --repo "$r" --base main)"
check "help text takes its limit from the code" grep -qF 'at most 10' <<<"$(run --help)"

# --- Second independent full review: confirmed findings and the owner's answers ----
r="$(new_repo nested-manifest)"
put "$r" package.json '{ "devDependencies": { "vitest": "^1" } }\n'
put "$r" pkg/package.json '{ "type": "module" }\n'
base_commit "$r"
put "$r" pkg/a.test.js "import { it } from 'vitest';\n"
put "$r" pkg/b.js "import x from 'not-anywhere';\n"
out="$(run deps --repo "$r" --base main)"
check "root devDependencies apply below a nested package.json" lacks "$out" "'vitest'"

r="$(new_repo py-layouts)"
put "$r" pyproject.toml '[tool.ruff]\nline-length = 100\n\n[dependency-groups]\ndev = ["pytest"]\n'
put "$r" requirements/base.txt 'requests\n'
base_commit "$r"
put "$r" app.py 'import requests\n'
put "$r" tests/test_a.py 'import pytest\n'
out="$(run deps --repo "$r" --base main)"
check "requirements/*.txt is read" lacks "$out" "'requests'"
check "[dependency-groups] is read" lacks "$out" "'pytest'"

r="$(new_repo fixture-delete)"
put "$r" tests/fixtures/data.json '{}\n'
put "$r" tests/a.test.js 'it("a", () => { expect(1).toBe(1); });\n'
base_commit "$r"
rm "$r/tests/fixtures/data.json" "$r/tests/a.test.js"
out="$(run scan --repo "$r" --base main)"
check "deleting a fixture is not a deleted test" lacks "$out" 'tests/fixtures/data.json'
check "deleting a test file is still a deleted test" grep -qE 'BAR-TEST-DELETED · tests/a.test.js' <<<"$out"

r="$(new_repo on-main)"
base_commit "$r"
git init -q --bare "$WORK/repos/on-main-remote.git"
git -C "$r" remote add origin "$WORK/repos/on-main-remote.git"
git -C "$r" push -q origin main 2>/dev/null
git -C "$r" remote set-head origin main
put "$r" pushed-later.test.js 'it.only("x", () => {});\n'
git -C "$r" add -A && git -C "$r" commit -qm unpushed
put "$r" now.test.js 'it.only("y", () => {});\n'
out="$(run scan --repo "$r")"
check "on the main branch only uncommitted work is checked" lacks "$out" 'pushed-later.test.js'
check "on the main branch uncommitted work is checked" grep -qF 'BAR-FOCUS-TEST · now.test.js' <<<"$out"

r="$(new_repo bundled-app)"
put "$r" package.json '{ "devDependencies": { "react": "^18", "vite": "^5" } }\n'
put "$r" vite.config.ts 'export default {};\n'
base_commit "$r"
put "$r" src/main.ts "import React from 'react';\n"
out="$(run deps --repo "$r" --base main)"
check "a bundled app's dev import does not fail the run" test "$(rc deps --repo "$r" --base main)" = 0

check "verification reads code and never runs it" grep -qF 'never runs it' "$CHECK_SKILL/SKILL.md"

# --- Second review's smaller (🟡) findings -------------------------------------
r="$(new_repo imports-in-comments)"
put "$r" package.json '{ "dependencies": {} }\n'
base_commit "$r"
put "$r" a.js "// import a from 'commented-out';\n/**\n * import b from 'in-doc-comment';\n */\nconst s = \"import c from 'in-a-string'\";\nimport d from 'real-pkg';\n"
out="$(run deps --repo "$r" --base main)"
check "an import in a // comment is not checked" lacks "$out" 'commented-out'
check "an import in a doc comment is not checked" lacks "$out" 'in-doc-comment'
check "an import inside a string is not checked" lacks "$out" 'in-a-string'

r="$(new_repo lint-options)"
put "$r" .eslintrc.json '{\n  "root": true,\n  "rules": {\n    "eqeqeq": "error"\n  }\n}\n'
base_commit "$r"
put "$r" .eslintrc.json '{\n  "root": true,\n  "maxWarnings": 0,\n  "rules": {\n    "eqeqeq": "error",\n    "no-console": "off"\n  }\n}\n'
out="$(run scan --repo "$r" --base main)"
check "a numeric lint option outside the rules block is not a rule turned off" lacks "$out" '.eslintrc.json:3'

r="$(new_repo dash-base)"
base_commit "$r"
check "a --base starting with '-' is refused (exit 2)" test "$(rc scan --repo "$r" --base --all)" = 2
check "the refusal says why" grep -qF 'must not start with' <<<"$(run scan --repo "$r" --base -x)"

NOPY="$WORK/no-python3-bin"
mkdir -p "$NOPY"
printf '#!/usr/bin/env bash\nexit 1\n' > "$NOPY/python3"
chmod +x "$NOPY/python3"
r="$(new_repo no-stdlib-list)"
put "$r" requirements.txt 'requests\n'
base_commit "$r"
put "$r" app.py 'import os\nimport numpy\n'
out="$( (cd "$WORK" && PATH="$NOPY:$PATH" node "$SCRIPT" deps --repo "$r" --base main) 2>&1)"

NOGIT="$WORK/no-git-bin"
mkdir -p "$NOGIT"
out="$( (cd "$WORK" && PATH="$NOGIT" "$(command -v node)" "$SCRIPT" scan --repo "$r") 2>&1)"
check "a missing git is named as such, not as 'not a git repository'" grep -qF 'git is not installed' <<<"$out"
check "a missing git exits 2" test "$( (cd "$WORK" && PATH="$NOGIT" "$(command -v node)" "$SCRIPT" scan --repo "$r") >/dev/null 2>&1; echo $?)" = 2

check "no script function takes more than 4 parameters (the pack holds itself below the default of 5)" \
  test -z "$(grep -hE '^(export )?function \w+\(' "$SCRIPT" "$CHECK_SKILL"/scripts/lib/*.mjs | sed -E 's/\{[^}]*\}/OBJ/g' | grep -E '\(([^,)]*,){4,}')"

# --- Third independent review (changes since the second): confirmed and smaller findings ---
r="$(new_repo url-then-import)"
put "$r" package.json '{ "dependencies": {} }\n'
base_commit "$r"
put "$r" a.js 'const u = "http://x"; import y from "left-pad";\nimport z from "right-pad"; // note\nconst t = "a \\" quote"; import w from "after-escaped-quote";\n'
out="$(run deps --repo "$r" --base main)"

r="$(new_repo lint-strings-yaml)"
put "$r" .eslintrc.json '{\n  "rules": {\n    "quotes": ["error", "}"],\n    "eqeqeq": "error"\n  }\n}\n'
put "$r" .eslintrc.yml 'root: true\nrules:\n  eqeqeq: error\n'
base_commit "$r"
put "$r" .eslintrc.json '{\n  "rules": {\n    "quotes": ["error", "}"],\n    "no-console": "off",\n    "eqeqeq": "error"\n  }\n}\n'
put "$r" .eslintrc.yml 'root: true\nmaxWarnings: 0\nrules:\n  eqeqeq: error\n  no-console: off\n'
out="$(run scan --repo "$r" --base main)"
check "a YAML option outside the rules block is not flagged" lacks "$out" '.eslintrc.yml:2'

KILL_BIN="$WORK/git-killed-bin"
mkdir -p "$KILL_BIN"
printf '#!/bin/sh\nfor a in "$@"; do [ "$a" = merge-base ] && kill -TERM $$; done\nexec %s "$@"\n' "$(command -v git)" > "$KILL_BIN/git"
chmod +x "$KILL_BIN/git"
r="$(new_repo git-killed)"
put "$r" a.js 'x\n'
base_commit "$r"
out="$( (cd "$WORK" && PATH="$KILL_BIN:$PATH" node "$SCRIPT" scan --repo "$r" --base main) 2>&1; echo "exit=$?")"
check "a git killed by a signal says it was stopped" grep -qF 'git was stopped by a signal' <<<"$out"
check "a git killed by a signal exits 2" grep -qx 'exit=2' <<<"$out"
check "a timeout is told apart from a kill (ETIMEDOUT is checked first)" test \
  "$(grep -n "err.code === 'ETIMEDOUT'" "$CHECK_SKILL/scripts/lib/changes.mjs" | cut -d: -f1)" -lt \
  "$(grep -n 'if (err.signal)' "$CHECK_SKILL/scripts/lib/changes.mjs" | cut -d: -f1)"
check "why there is no --end-of-options is written down" grep -qF 'Git 2.24' "$CHECK_SKILL/scripts/lib/changes.mjs"

NO_PY_BIN="$WORK/git-only-bin"
mkdir -p "$NO_PY_BIN"
ln -sf "$(command -v git)" "$NO_PY_BIN/git"
r="$(new_repo python-missing)"
put "$r" requirements.txt 'requests\n'
base_commit "$r"
put "$r" app.py 'import numpy\n'
out="$( (cd "$WORK" && PATH="$NO_PY_BIN" "$(command -v node)" "$SCRIPT" deps --repo "$r" --base main) 2>&1)"

check "skill: only the earlier report's finding lines go to the reviewer" grep -qF "only the earlier report's finding lines" "$CHECK_SKILL/SKILL.md"

# --- Fourth review (re-review of f4afee5) ------------------------------------
r="$(new_repo yaml-depth)"
put "$r" .eslintrc.yml 'root: true\nrules:\n  eqeqeq: error\noverrides:\n  - files: ["*.ts"]\n'
base_commit "$r"
put "$r" .eslintrc.yml 'root: true\nrules:\n  eqeqeq: error\n  no-multiple-empty-lines:\n    - error\n    - max: 1\n      maxEOF: 0\n  no-var: off # temporary\n# a comment at column 0\n  no-empty: off\nmaxWarnings: 0\nsettings:\n  legacy: off\noverrides:\n  - files: ["*.ts"]\n  - rules:\n      no-alert: off\n'
out="$(run scan --repo "$r" --base main)"
check "a YAML rule's own option is not read as a rule" lacks "$out" '.eslintrc.yml:7'
check "a key after the YAML rules block is outside it" lacks "$out" '.eslintrc.yml:11'
check "the YAML rules block ends at the next top-level key" lacks "$out" '.eslintrc.yml:13'

r="$(new_repo json-depth)"
put "$r" .eslintrc.json '{\n  "rules": {\n    "eqeqeq": "error"\n  }\n}\n'
base_commit "$r"
put "$r" .eslintrc.json '{\n  "rules": {\n    "eqeqeq": "error",\n    "max-lines": ["error", {\n      "skipBlankLines": 0\n    }],\n    "no-var": "off" // temporary\n  }\n}\n'
out="$(run scan --repo "$r" --base main)"
check "a JSON rule's own option is not read as a rule" lacks "$out" '.eslintrc.json:5'

r="$(new_repo regex-literal)"
put "$r" package.json '{ "dependencies": {} }\n'
base_commit "$r"
put "$r" a.js 'const re = /["]/; const m = require("regex-quote");\nconst s = /\\/\\//; const n = require("regex-slashes");\nconst d = a / b; const o = require("after-division"); const e = c / 2;\nconst k = /[/"]/; const p = require("regex-class");\n'
out="$(run deps --repo "$r" --base main)"

check "full: verdicts on earlier findings don't count toward the 15" grep -qF "don't count toward the 15" "$CHECK_SKILL/SKILL.md"
check "saving never overwrites an earlier report" grep -qF -- '-2, -3' "$CHECK_SKILL/SKILL.md"
check "report: regressions go under Findings, marked" grep -qF 'appear under Findings with "(regression)"' "$CHECK_SKILL/templates/report.md"
for f in "$RULES_SKILL/templates/agents-block.md" "$DOCS" "$RULES_SKILL/SKILL.md" "$CHECK_SKILL/SKILL.md"; do
  check "$(basename "$(dirname "$f")")/$(basename "$f"): off pauses the gate commands too, the rules still apply" \
    grep -qF 'agents still follow `code-quality-rules.md`' "$f"
done
check "agents note: the instruction does not repeat the off line literally" fails grep -qF 'Authoring checks: off' "$RULES_SKILL/templates/agents-block.md"
check "README: no test count to go stale" fails grep -qE '\([0-9]+ checks\)' "$DOCS"

# --- Eval cases: the skill-creator / `claude plugin eval` layout -------------
EVALS="$PACK/evals"
SHARED_SCAFFOLD="$EVALS/check-quick-ts-planted-defects/place-files.sh"
for d in "$EVALS"/*/; do
  c="$(basename "$d")"
  check "eval $c: prompt.md starts with a settings block" test "$(head -1 "$d/prompt.md")" = '---'
  check "eval $c: prompt.md lists its input files" grep -q '^Input files: ' "$d/prompt.md"
  check "eval $c: case.yaml has a quoted schema version" grep -qx 'schema_version: "1.1"' "$d/case.yaml"
  check "eval $c: case.yaml is named after its folder" grep -qx "name: $c" "$d/case.yaml"
  check "eval $c: case.yaml names the scaffold" grep -qx '  scaffold_script: place-files.sh' "$d/case.yaml"
  check "eval $c: has graders" test -n "$(ls "$d/graders" 2>/dev/null)"
  for g in "$d"/graders/*.md; do
    check "eval $c: ${g##*/} has the grader block" grep -qx 'type: llm' "$g"
  done
  check "eval $c: place-files.sh is the shared scaffold" cmp -s "$d/place-files.sh" "$SHARED_SCAFFOLD"
  check "eval $c: place-files.sh is executable" test -x "$d/place-files.sh"
done

# Each scaffold builds a repository, and the script finds what the case planted (no --base:
# the scaffold leaves the change on a branch, so the default base must find main).
scaffold() { local t="$WORK/evalrun/$1"; mkdir -p "$t"; (cd "$t" && bash "$EVALS/$1/place-files.sh") >/dev/null 2>&1; echo "$t"; }
out="$(run --repo "$(scaffold check-quick-ts-planted-defects)")"
check "eval fixture: TS case plants the focused test" grep -qE '🔴 BLOCKING · BAR-FOCUS-TEST · test/orders.test.ts' <<<"$out"
check "eval fixture: TS case names what the script left to the full review" grep -qE '^NOT CHECKED: .*swallowed errors \(run the full review\)' <<<"$out"
out="$(run --repo "$(scaffold check-quick-py-dependency)")"
t="$(scaffold check-quick-clean-change)"
check "eval fixture: clean case has no finding" grep -qE '^0 findings' <<<"$(run --repo "$t")"
check "eval fixture: clean case's tests pass" bash -c "cd '$t' && python3 -m unittest -q"
for c in check-full-retry-unsafe-handler check-full-iac-public-bucket; do
  check "eval fixture: $c leaves the script nothing to block (the reviewer must find it)" \
    test "$(rc --repo "$(scaffold "$c")")" = 0
done
check "eval fixture: brief case builds a repository with no change" grep -qE '0 files changed' <<<"$(run --repo "$(scaffold check-brief-cancel-order)")"

# --- Database: destructive migrations and hard-coded constraint names --------
r="$(new_repo db)"
base_commit "$r"
put "$r" alembic/versions/0002_orders.py 'def upgrade():\n    op.add_column("orders", sa.Column("note", sa.Text()))\n    op.drop_column("orders", "legacy_code")\n\n\ndef downgrade():\n    op.drop_column("orders", "note")\n    op.drop_table("order_notes")\n'
put "$r" src/migrations/1700000000000-Users.ts 'export class Users1700000000000 {\n  public async up(queryRunner) {\n    await queryRunner.dropColumn("users", "nickname");\n  }\n\n  public async down(queryRunner) {\n    await queryRunner.dropTable("users");\n  }\n}\n'
put "$r" db/migrations/003_cleanup.sql 'ALTER TABLE orders DROP COLUMN note;\nALTER TABLE orders RENAME COLUMN total TO amount;\nALTER TABLE orders ALTER COLUMN amount TYPE numeric(19,4);\nALTER TABLE items MODIFY COLUMN qty BIGINT;\nTRUNCATE audit_log;\n-- code-quality: destructive-ok: archived to cold storage, ticket 42\nDROP TABLE old_audit_log;\nALTER TABLE orders ADD COLUMN paid_at timestamptz;\n'
put "$r" db/migrations/003_cleanup.down.sql 'DROP TABLE paid_orders;\n'
put "$r" src/report.py 'QUERY = "DROP TABLE x"  # in a string, not a migration\n'
put "$r" src/entities/user.ts '@Entity()\n@Index("idx_custom_email", ["email"])\n@Index(["createdAt"])\nexport class User {\n  @ManyToOne(() => Org)\n  @JoinColumn({ name: "org_id", foreignKeyConstraintName: "fk_custom" })\n  org: Org;\n\n  @JoinColumn({ name: "team_id" })\n  team: Team;\n}\n'
put "$r" src/entities/order.ts '@Check(`"total" >= 0`)\n@Check("ck_typed_by_hand", `"total" < 1000000`)\nexport class Order {}\n'
out="$(run scan --repo "$r" --base main --all)"
check "constraint names typed by hand are not judged" lacks "$out" 'src/entities/'

r="$(new_repo db-clean)"
base_commit "$r"
put "$r" alembic/versions/0003_add.py 'def upgrade():\n    op.add_column("orders", sa.Column("paid_at", sa.DateTime(timezone=True)))\n'
out="$(run scan --repo "$r" --base main)"

# --- Standards block in code-quality-rules.md ---------------------------------
TEMPLATE="$RULES_SKILL/templates/code-quality-rules.md"
std_repo() { local d="$WORK/std/$1"; mkdir -p "$d"; printf '%b' "$2" > "$d/code-quality-rules.md"; echo "$d"; }
block() { printf '# Rules\n\n## Standards\n\n```yaml\n%s\n```\n' "$1"; }
MINIMAL='standards_version: 1.0.0\nlanguages: [python]\nlimits: {function_lines: 50, params: 5}\nformatter: {python: ruff-format}\ngates:\n  lint: {python: "ruff check {files}"}\nfile_map:\n  "**/*.py": [python]'

d="$WORK/std/template"; mkdir -p "$d"; cp "$TEMPLATE" "$d/code-quality-rules.md"
out="$(run standards --repo "$d")"
check "standards: the template's block is valid" test "$(rc standards --repo "$d")" = 0
check "standards: valid output names the version" grep -qE '^standards: valid \(1\.0\.0\)' <<<"$out"
check "standards: the template's block fits 40 lines" test "$(awk '/^```yaml/{f=1;next} /^```/{f=0} f' "$TEMPLATE" | wc -l)" -le 40
json="$(run standards --repo "$d" --json)"
check "standards --json: flow maps are parsed" grep -qF '"params": 5' <<<"$json"
check "standards --json: quoted glob keys are parsed" grep -qF '"**/*.py"' <<<"$json"
# parsed: the block as the parser read it, commands included (--json never prints them).
parsed() { node -e 'import(process.argv[1]).then((m) => console.log(JSON.stringify(m.readStandards(process.argv[2]).standards, null, 2)))' "$CHECK_SKILL/scripts/lib/standards.mjs" "$1"; }
check "standards: a # inside quotes is kept" bash -c 'printf "%s" "$1" | grep -qF "{files}"' _ "$(parsed "$d")"

d="$(std_repo minimal "$(block "$MINIMAL")")"
check "standards: a minimal block is valid" test "$(rc standards --repo "$d")" = 0
d="$(std_repo comments "$(block "$MINIMAL\nnaming:\n  python: pep8   # PEP 8\n  note: \"a # b\"")")"
json="$(parsed "$d")"
check "standards: a trailing comment is stripped" grep -qF '"python": "pep8"' <<<"$json"
check "standards: a # inside a quoted value is kept" grep -qF '"note": "a # b"' <<<"$json"
check "standards --json: free-text values are not printed" lacks "$(run standards --repo "$d" --json)" 'pep8'
d="$(std_repo blocklist "$(block "$MINIMAL\nframeworks:\n  - fastapi\n  - react")")"
check "standards: a block list of plain values is accepted" grep -qF '"react"' <<<"$(run standards --repo "$d" --json)"

d="$(std_repo unknown-key "$(block "$MINIMAL\ncolour: blue")")"
out="$(run standards --repo "$d")"
check "standards: an unknown top-level key exits 1" test "$(rc standards --repo "$d")" = 1
check "standards: an unknown key says which keys are known" grep -qF 'a top-level key must be one of' <<<"$out"
check "standards: an unknown key is not echoed" lacks "$out" 'colour'
d="$(std_repo bad-limit "$(block "${MINIMAL/params: 5/params: -3}")")"
check "standards: a negative limit is refused" grep -qF 'limits.params must be a positive whole number' <<<"$(run standards --repo "$d")"
d="$(std_repo bad-formatter "$(block "${MINIMAL/ruff-format/yapf}")")"
check "standards: an unknown formatter is refused" grep -qF 'formatter.python must be one of' <<<"$(run standards --repo "$d")"
d="$(std_repo bad-guide "$(block "${MINIMAL%\[python\]}[pyhton]")")"
check "standards: an unknown guide in file_map is refused" grep -qF 'file_map entry 1: an entry must be one of' <<<"$(run standards --repo "$d")"
d="$(std_repo bad-version "$(block "${MINIMAL/1.0.0/one}")")"
check "standards: a version that is not x.y.z is refused" grep -qF 'standards_version' <<<"$(run standards --repo "$d")"
d="$(std_repo missing "$(block 'standards_version: 1.0.0')")"
check "standards: missing required keys are named" grep -qF 'missing key: gates' <<<"$(run standards --repo "$d")"
d="$(std_repo tab "$(block "$MINIMAL\nnaming:\n\tpython: pep8")")"
out="$(run standards --repo "$d")"
check "standards: a tab-indented line is refused with its line number" grep -qE 'line [0-9]+: .*tab' <<<"$out"
d="$(std_repo list-of-maps "$(block "$MINIMAL\ncoverage:\n  - tool: flake8")")"
check "standards: a block list of maps is refused" grep -qF 'not supported' <<<"$(run standards --repo "$d")"
d="$(std_repo multiline "$(block "$MINIMAL\nnaming:\n  python: |")")"
check "standards: a multi-line string is refused" grep -qF 'not supported' <<<"$(run standards --repo "$d")"
d="$(std_repo duplicate "$(block "$MINIMAL\nlanguages: [typescript]")")"
check "standards: a key given twice is refused" grep -qE 'line [0-9]+: a key is given twice' <<<"$(run standards --repo "$d")"
d="$(std_repo unclosed "$(block "${MINIMAL/\[python\]/[python}")")"
check "standards: an unclosed [ is refused with its line number" grep -qE 'line [0-9]+: unclosed \[' <<<"$(run standards --repo "$d")"
note() { printf '<!-- code-quality:begin -->\n## Code quality\n\nAuthoring checks: on\n\n- Before editing a file, read the guides its pattern lists (in docs/standards/):\n%b<!-- code-quality:end -->\n' "$1"; }
d="$(std_repo note-ok "$(block "$MINIMAL")")"; note '  - `**/*.py`: python.md\n' > "$d/AGENTS.md"
check "standards: an AGENTS.md map that matches file_map is valid" test "$(rc standards --repo "$d")" = 0
d="$(std_repo note-drift "$(block "$MINIMAL")")"; note '  - `**/*.py`: python.md, fastapi.md\n  - `**/*.ts`: typescript.md\n' > "$d/AGENTS.md"
out="$(run standards --repo "$d")"
check "standards: an AGENTS.md map that differs from file_map is invalid" test "$(rc standards --repo "$d")" = 1
check "standards: the drift names the pattern" grep -qF '**/*.ts' <<<"$out"
check "standards: the drift names the file" grep -qF 'AGENTS.md' <<<"$out"
d="$(std_repo note-claude "$(block "$MINIMAL")")"; note '  - `**/*.tsx`: react.md\n' > "$d/CLAUDE.md"
check "standards: the map is also checked in CLAUDE.md" grep -qF 'CLAUDE.md' <<<"$(run standards --repo "$d")"
d="$(std_repo no-block '# Rules\n\nNo block here.\n')"
check "standards: a file with no block exits 2" test "$(rc standards --repo "$d")" = 2
check "standards: a repository with no rules file exits 2" test "$(rc standards --repo "$WORK/std")" = 2

# --- gate: after-edit hook, pre-commit (staged) and the --all debt report -------
# Fake tools: lint fails on any file containing BAD and prints one line per hit (or 50 for FLOOD);
# format appends nothing but records that it ran; types records each run.
gate_repo() {
  local r; r="$(new_repo "$1")"
  put "$r" tools/lint.sh 'for f in "$@"; do\n  if [ -f "$f" ] && grep -q FLOOD "$f"; then i=0; while [ $i -lt 50 ]; do echo "$f:$i:1: E1 flood"; i=$((i+1)); done; exit 1; fi\n  if [ -d "$f" ]; then grep -rnH --include="*.py" BAD "$f"; else grep -nH BAD "$f"; fi | sed -E "s|^([^:]*):([0-9]+):.*|\\\\1:\\\\2:1: E501 bad thing|"\ndone | grep . && exit 1\nexit 0\n'
  put "$r" tools/format.sh 'for f in "$@"; do echo "formatted $f" >> .format.log; done\n'
  put "$r" tools/types.sh 'echo "types $1" >> .types.log\n'
  put "$r" code-quality-rules.md "$(block 'standards_version: 1.0.0\nlanguages: [python, typescript]\nlimits: {function_lines: 50}\nformatter: {python: ruff-format, typescript: prettier}\ngates:\n  format: {python: "sh tools/format.sh {files}", typescript: "sh tools/format.sh {files}"}\n  format_check: {python: "true"}\n  lint: {python: "sh tools/lint.sh {files}", typescript: "sh tools/lint.sh {files}"}\n  types: {python: "sh tools/types.sh py", typescript: "sh tools/types.sh ts"}\n  migrations: {postgres: "sh tools/lint.sh {files}"}\nfile_map:\n  "**/*.py": [python]')"
  printf '.format.log\n.types.log\n' > "$r/.gitignore"
  echo "$r"
}
# The hook runs only the standards block the default branch already has (hardening.sh tests that).
# These helpers test everything else about the hook, so they first make the block as it is on disk
# the committed one on main: a folder that is not a repository yet becomes one.
settle_rules() {
  local r="$1"
  [ -e "$r/code-quality-rules.md" ] || return 0
  git -C "$r" rev-parse --git-dir >/dev/null 2>&1 || { git -C "$r" init -q -b main; git -C "$r" config user.email test@example.com; git -C "$r" config user.name test; }
  git -C "$r" add -f code-quality-rules.md >/dev/null 2>&1
  git -C "$r" commit -qm "rules as on the default branch" -- code-quality-rules.md >/dev/null 2>&1
  return 0
}
hook() { local r="$1" f="$2"; settle_rules "$r"; printf '{"tool_name":"Edit","tool_input":{"file_path":"%s"}}' "$f" | (cd "$WORK" && node "$SCRIPT" gate --hook --repo "$r") 2>&1; }
hook_rc() { local r="$1" f="$2"; settle_rules "$r"; printf '{"tool_name":"Edit","tool_input":{"file_path":"%s"}}' "$f" | (cd "$WORK" && node "$SCRIPT" gate --hook --repo "$r") >/dev/null 2>&1; echo $?; }

r="$(gate_repo gate-hook)"
base_commit "$r"
put "$r" app/ok.py 'x = 1\n'
put "$r" app/bad.py 'x = 1\ny = BAD\n'
put "$r" app/flood.py 'FLOOD\n'
put "$r" README.md 'BAD words in docs\n'
check "hook: a clean file prints nothing" test -z "$(hook "$r" "$r/app/ok.py")"
check "hook: a clean file exits 0" test "$(hook_rc "$r" "$r/app/ok.py")" = 0
check "hook: the formatter ran on the edited file" grep -qF 'formatted' "$r/.format.log"
out="$(hook "$r" "$r/app/bad.py")"
check "hook: a lint failure exits 2 (shown to the agent)" test "$(hook_rc "$r" "$r/app/bad.py")" = 2
check "hook: a lint failure shows the failing location" grep -qF 'app/bad.py:2:1' <<<"$out"
check "hook: a lint failure names the gate" grep -qF 'lint' <<<"$out"
check "hook: output is capped at 20 lines" test "$(hook "$r" "$r/app/flood.py" | wc -l)" -le 20
check "hook: a file of no configured language is ignored" test -z "$(hook "$r" "$r/README.md")"
check "hook: a file outside the repository is ignored" test -z "$(hook "$r" "/tmp/elsewhere.py")"
check "hook: types are not run per edit" test ! -e "$r/.types.log"
put "$r" AGENTS.md '<!-- code-quality:begin -->\n## Code quality\n\nAuthoring checks: off\n<!-- code-quality:end -->\n'
check "hook: Authoring checks: off makes it silent" test -z "$(hook "$r" "$r/app/bad.py")"
check "hook: Authoring checks: off exits 0" test "$(hook_rc "$r" "$r/app/bad.py")" = 0
rm "$r/AGENTS.md"
r2="$(new_repo gate-norules)"; put "$r2" a.py 'BAD\n'
check "hook: a repository without code-quality-rules.md is left alone" test "$(hook_rc "$r2" "$r2/a.py")" = 0
r3="$(gate_repo gate-missing-tool)"
sed -i.bak 's|sh tools/lint.sh {files}", typescript|no-such-linter-xyz {files}", typescript|' "$r3/code-quality-rules.md"
put "$r3" a.py 'x = 1\n'
out="$(hook "$r3" "$r3/a.py")"
check "hook: a missing tool is reported as not run" grep -qF 'not run' <<<"$out"
check "hook: a missing tool is never silent" test "$(hook_rc "$r3" "$r3/a.py")" = 2
r4="$(gate_repo gate-invalid)"
sed -i.bak 's|^limits: .*|limits: {function_lines: -1}|' "$r4/code-quality-rules.md"
put "$r4" a.py 'x = 1\n'
check "hook: an invalid standards block is reported" grep -qF 'limits.function_lines' <<<"$(hook "$r4" "$r4/a.py")"

r="$(gate_repo gate-staged)"
base_commit "$r"
put "$r" app/bad.py 'BAD\n'
put "$r" app/unstaged.py 'BAD\n'
put "$r" "app/with space.py" 'x = 1\n'
put "$r" db/migrations/002_drop.sql 'BAD drop\n'
git -C "$r" add app/bad.py "app/with space.py" db/migrations/002_drop.sql
out="$( (cd "$WORK" && node "$SCRIPT" gate --staged --repo "$r") 2>&1)"; code=$?
check "staged: a failing staged file exits 1" test "$code" = 1
check "staged: the staged failure is shown" grep -qF 'app/bad.py' <<<"$out"
check "staged: an unstaged file is not checked" lacks "$out" 'unstaged.py'
check "staged: a file name with a space is passed intact" lacks "$out" 'No such file'
check "staged: the SQL migration is checked by the migrations gate" grep -qE 'migrations.*002_drop.sql|002_drop.sql' <<<"$out"
check "staged: types run once for python" test "$(grep -c 'types py' "$r/.types.log")" = 1
check "staged: types do not run for a language with nothing staged" lacks "$(cat "$r/.types.log")" 'types ts'
git -C "$r" reset -q
put "$r" app/good.py 'x = 1\n'
git -C "$r" add app/good.py
check "staged: clean staged files exit 0" test "$( (cd "$WORK" && node "$SCRIPT" gate --staged --repo "$r") >/dev/null 2>&1; echo $?)" = 0

r="$(gate_repo gate-changed)"
sed -i.bak 's|^  migrations: |  tests: {python: "sh tools/types.sh tests-py"}\n  migrations: |' "$r/code-quality-rules.md"
put "$r" app/old.py 'BAD from before\n'
put "$r" app/stable.py 'x = 1\n'
base_commit "$r"
git -C "$r" switch -q -c feature
put "$r" app/new.py 'BAD new\n'
put "$r" app/fine.py 'x = 1\n'
git -C "$r" add -A && git -C "$r" commit -qm change
out="$( (cd "$WORK" && node "$SCRIPT" gate --changed --base main --repo "$r") 2>&1)"; code=$?
check "changed (CI): a failing changed file exits 1" test "$code" = 1
check "changed (CI): the changed file is reported" grep -qF 'app/new.py' <<<"$out"
check "changed (CI): an unchanged older file is not reported (ratchet)" lacks "$out" 'app/old.py'
check "changed (CI): tests run" grep -qF 'types tests-py' "$r/.types.log"
check "changed (CI): types run" grep -qF 'types py' "$r/.types.log"
put "$r" app/edited.py 'BAD not committed yet\n'
put "$r" app/stable.py 'x = 2  # BAD edited, not committed\n'
out="$( (cd "$WORK" && node "$SCRIPT" gate --changed --base main --repo "$r") 2>&1)"
check "changed (quick): an untracked new file is checked" grep -qF 'app/edited.py' <<<"$out"
check "changed (quick): an uncommitted edit to a file unchanged since the base is checked" grep -qF 'app/stable.py' <<<"$out"
check "changed (CI): --changed without --base is refused" test "$( (cd "$WORK" && node "$SCRIPT" gate --changed --repo "$r") >/dev/null 2>&1; echo $?)" = 2

r="$(gate_repo gate-all)"
put "$r" app/a.py 'BAD\nBAD\nBAD\n'
put "$r" app/b.py 'BAD\n'
put "$r" app/c.py 'x = 1\n'
base_commit "$r"
out="$( (cd "$WORK" && node "$SCRIPT" gate --all --repo "$r") 2>&1)"; code=$?
check "--all: never fails" test "$code" = 0
check "--all: counts the places named per gate" grep -qE 'lint.*4 places named' <<<"$out"
check "--all: lists the worst file first" grep -qE '^\s+3\s+app/a.py' <<<"$out"

r="$(gate_repo gate-version)"
sed -i.bak 's|standards_version: 1.0.0|standards_version: 0.9.0|' "$r/code-quality-rules.md"
base_commit "$r"
check "quick: an older standards_version prints an update notice" grep -qE '^STANDARDS: .*0\.9\.0.*/code-quality-rules' <<<"$(run --repo "$r")"
r="$(gate_repo gate-version-current)"
base_commit "$r"
check "quick: current standards print no notice" lacks "$(run --repo "$r")" 'STANDARDS:'
pack_version="$(sed -n "s/^export const PACK_STANDARDS_VERSION = '\(.*\)';/\1/p" "$CHECK_SKILL/scripts/lib/standards.mjs")"
check "the pack declares its standards version" test -n "$pack_version"
check "the pack's standards version matches the template's block" grep -qxF "standards_version: $pack_version" "$TEMPLATE"
check "the template has a format gate (the hook writes formatting)" grep -qE '^  format: ' "$TEMPLATE"

# --- Round-3 review (ae6faed): secrets, missing tools, staged content, merges -----
r="$(gate_repo r3-gate-secret)"
base_commit "$r"
put "$r" app/sec.py 'password = "Hunter2SuperSecretValue99"  # BAD\n'
out="$(hook "$r" "$r/app/sec.py")"
check "gate: the hook masks a secret quoted by a tool" lacks "$out" 'Hunter2SuperSecret'
check "gate: the hook still gives the failing location" has "$out" 'app/sec.py:1'
git -C "$r" add app/sec.py
out="$( (cd "$WORK" && node "$SCRIPT" gate --staged --repo "$r") 2>&1)"
check "gate: staged output masks a secret quoted by a tool" lacks "$out" 'Hunter2SuperSecret'
git -C "$r" reset -q
sed -i.bak 's|"sh tools/lint.sh {files}", typescript|"DATABASE_URL=postgres://app:Hunter2Secret@db/app no-such-linter-xyz {files}", typescript|' "$r/code-quality-rules.md"
out="$(hook "$r" "$r/app/sec.py")"
check "gate: a missing tool after NAME=value is reported as not found" has "$out" 'tool not found'
check "gate: a missing tool after NAME=value does not print the value" lacks "$out" 'Hunter2Secret'
out="$( (cd "$WORK" && node "$SCRIPT" standards --json --repo "$r") 2>&1)"
check "standards --json masks credentials in gate commands" lacks "$out" 'Hunter2Secret'
sed -i.bak 's|migrations: {postgres: "sh tools/lint.sh {files}"}|migrations: {postgres: "PGPASSWORD=Hunter2Secret psql -f {files}"}|' "$r/code-quality-rules.md"
out="$( (cd "$WORK" && node "$SCRIPT" standards --json --repo "$r") 2>&1)"
check "standards --json masks a NAME=secret gate command" lacks "$out" 'Hunter2Secret'
check "standards --json stays valid JSON after masking" node -e 'JSON.parse(process.argv[1])' "$out"

# A tool missing behind uv or npx does not exit 127; its wrapper's message says so.
r="$(gate_repo r3-gate-wrappers)"
put "$r" tools/uv-missing.sh 'echo "error: Failed to spawn: ruff" >&2\necho "  Caused by: No such file or directory (os error 2)" >&2\nexit 2\n'
put "$r" tools/npx-missing.sh 'echo "npm error npx canceled due to missing packages and no YES option" >&2\nexit 1\n'
sed -i.bak -e 's|lint: {python: "sh tools/lint.sh {files}"|lint: {python: "sh tools/uv-missing.sh {files}"|' -e 's|migrations: {postgres: "sh tools/lint.sh {files}"}|migrations: {postgres: "sh tools/npx-missing.sh {files}"}|' "$r/code-quality-rules.md"
base_commit "$r"
put "$r" app/a.py 'x = 1\n'
put "$r" db/migrations/001_init.sql 'create table t (id int);\n'
git -C "$r" add -A
out="$( (cd "$WORK" && node "$SCRIPT" gate --staged --repo "$r") 2>&1)"
check "gate: a tool missing behind uv run is not run" has "$out" 'not run: lint (python)'
check "gate: a tool missing behind npx is not run" has "$out" 'not run: migrations (postgres)'
git -C "$r" commit -qm add
out="$( (cd "$WORK" && node "$SCRIPT" gate --all --repo "$r") 2>&1)"
check "--all: a missing tool is not run, not 0 problems" has "$out" 'lint (python): not run'
check "--all: a missing tool never reads as clean" lacks "$out" '0 problems'

# --all reads ESLint's default (stylish) and tsc's output, and a crash is never "0 problems".
r="$(gate_repo r3-gate-formats)"
put "$r" tools/stylish.sh "echo \"\$PWD/app/a.ts\"\necho '  1:3  error  Unexpected var  no-var'\necho '  2:1  error  Missing semicolon  semi'\necho ''\necho 'app/b.ts'\necho '  4:1  warning  Unexpected console  no-console'\necho ''\necho '3 problems (2 errors, 1 warning)'\nexit 1\n"
put "$r" tools/tsc.sh "echo 'app/c.ts(3,5): error TS2322: Type string is not assignable to type number.'\nexit 2\n"
put "$r" tools/crash.sh 'echo "Traceback (most recent call last): boom" >&2\nexit 2\n'
sed -i.bak -e 's|typescript: "sh tools/lint.sh {files}"|typescript: "sh tools/stylish.sh"|' -e 's|typescript: "sh tools/types.sh ts"|typescript: "sh tools/tsc.sh"|' -e 's|lint: {python: "sh tools/lint.sh {files}"|lint: {python: "sh tools/crash.sh"|' "$r/code-quality-rules.md"
put "$r" app/a.ts 'var x = 1\n'
put "$r" app/b.ts 'var y = 1\n'
put "$r" app/c.ts 'var z = 1\n'
put "$r" app/d.py 'x = 1\n'
base_commit "$r"
out="$( (cd "$WORK" && node "$SCRIPT" gate --all --repo "$r") 2>&1)"
check "--all: ESLint's default output names each file once" grep -qE 'lint \(typescript\): failed · 2 places named in 2 files' <<<"$out"
check "--all: ESLint's default output gives the file, not a line number" grep -qE '^\s+1\s+app/a.ts' <<<"$out"
check "--all: tsc's file(line,col) output is counted" grep -qE 'types \(typescript\): failed · 1 place named in 1 file' <<<"$out"
check "--all: a crashed tool is reported, not 0 problems" grep -qE 'lint \(python\): failed, and its output names no file' <<<"$out"

# A long file list is split so one sh -c argument stays under the system limit (Linux: 128 KB).
r="$(gate_repo r3-gate-long)"
base_commit "$r"
long="$(printf 'x%.0s' $(seq 1 96))"
for i in $(seq 1 1400); do : > "$r/app_${i}_${long}.py"; done
git -C "$r" add -A
out="$( (cd "$WORK" && node "$SCRIPT" gate --staged --repo "$r") 2>&1)"; code=$?
check "gate: 1400 long file names are checked in batches" test "$code" = 0
check "gate: no gate fails on a long file list" lacks "$out" 'failed'

# Pre-commit with raw hooks: a partly staged file would be checked on its working copy.
r="$(gate_repo r3-gate-partial)"
base_commit "$r"
put "$r" app/a.py 'y = BAD\n'
git -C "$r" add app/a.py
put "$r" app/a.py 'y = 1\n'
out="$( (cd "$WORK" && node "$SCRIPT" gate --staged --repo "$r") 2>&1)"; code=$?
check "staged: a partly staged file is not passed on its working copy" test "$code" = 1
check "staged: names the partly staged file" has "$out" 'app/a.py'
check "staged: says how to commit it" has "$out" 'git stash --keep-index'

# A merge commit checks only what the merge itself changed, not the other side's files.
r="$(gate_repo r3-gate-merge)"
put "$r" shared.py 'x = 1\n'
base_commit "$r"
git -C "$r" switch -q -c feature
put "$r" shared.py 'x = 2\n'
git -C "$r" commit -qam feature
git -C "$r" switch -q main
put "$r" legacy.py 'BAD from a teammate\n'
put "$r" shared.py 'x = 3\n'
git -C "$r" add -A && git -C "$r" commit -qm main
git -C "$r" switch -q feature
git -C "$r" merge -q main >/dev/null 2>&1
put "$r" shared.py 'x = 4\n'
git -C "$r" add shared.py
out="$( (cd "$WORK" && node "$SCRIPT" gate --staged --repo "$r") 2>&1)"; code=$?
check "staged (merge): the other side's files are not re-checked" lacks "$out" 'legacy.py'
check "staged (merge): a clean resolution passes" test "$code" = 0

# quick (after each step) runs the cheap gates on changed files only: no tests, no OpenAPI.
r="$(gate_repo r3-gate-quick)"
sed -i.bak 's|^  migrations: |  tests: {python: "sh tools/types.sh tests-py"}\n  openapi: "sh tools/types.sh openapi"\n  migrations: |' "$r/code-quality-rules.md"
base_commit "$r"
git -C "$r" switch -q -c feature
put "$r" app/new.py 'x = 1\n'
put "$r" dist/bundle.py 'BAD generated\n'
out="$( (cd "$WORK" && node "$SCRIPT" gate --quick --base main --repo "$r") 2>&1)"; code=$?
check "gate --quick: passes on clean changed files" test "$code" = 0
check "gate --quick: does not run the tests" lacks "$(cat "$r/.types.log")" 'tests-py'
check "gate --quick: does not run the OpenAPI gate" lacks "$(cat "$r/.types.log")" 'openapi'
check "gate --quick: runs the type check" has "$(cat "$r/.types.log")" 'types py'
check "gate --quick: skips generated folders" lacks "$out" 'dist/bundle.py'
out="$( (cd "$WORK" && node "$SCRIPT" gate --changed --base main --repo "$r") 2>&1)"
check "gate --changed: skips generated folders" lacks "$out" 'dist/bundle.py'
check "gate: two modes at once are refused" test "$( (cd "$WORK" && node "$SCRIPT" gate --all --staged --repo "$r") >/dev/null 2>&1; echo $?)" = 2
check "gate: git runs through the shared helper (buffer and timeout)" lacks "$(cat "$CHECK_SKILL/scripts/lib/gate.mjs")" 'execFileSync'
check "quick step runs gate --quick, not the CI set" grep -qF 'gate --quick --base' "$CHECK_SKILL/SKILL.md"

# Biome nests its rules one level deeper (linter.rules.<group>.<rule>); a brace in a comment
# inside a rules block does not hide the rules after it.
r="$(new_repo r3-biome)"
put "$r" biome.json '{\n  "linter": {\n    "rules": {\n      "recommended": true,\n      "suspicious": {\n        "noExplicitAny": "error"\n      }\n    }\n  }\n}\n'
put "$r" .eslintrc.js 'module.exports = {\n  rules: {\n    // grouped by area {see the wiki\n    "no-var": "error",\n    "max-lines": ["error", { "max": 300, "skipBlankLines": 0 }],\n  },\n};\n'
base_commit "$r"
put "$r" biome.json '{\n  "linter": {\n    "rules": {\n      "recommended": true,\n      "suspicious": {\n        "noExplicitAny": "off"\n      }\n    }\n  }\n}\n'
put "$r" .eslintrc.js 'module.exports = {\n  rules: {\n    // grouped by area {see the wiki\n    "no-var": "off",\n    "max-lines": ["error", { "max": 300, "skipBlankLines": 0 }],\n  },\n};\n'
out="$(run scan --repo "$r" --base main)"
check "scan does not read a rule's numeric option as a rule turned off" lacks "$out" '.eslintrc.js:5'

check "full: a finding is not called fixed only because its file left the reviewed paths" lacks "$(cat "$CHECK_SKILL/SKILL.md")" 'no longer in the change is ✔ fixed'
check "full: findings outside the reviewed paths are not re-checked" grep -qF 'outside the reviewed paths' "$CHECK_SKILL/SKILL.md"
check "console summary shows the comparison" grep -qF 'Since last report:' "$CHECK_SKILL/templates/summary.md"
check "the summary's comparison line has the not re-checked count" grep -qF 'not re-checked' "$CHECK_SKILL/templates/summary.md"

# MIG-DESTRUCTIVE reads whole statements (a call or SQL statement over several lines), knows
# Knex and the Postgres/MySQL short forms, skips comments, and finds each step's boundaries.
r="$(new_repo r3-db)"
base_commit "$r"
put "$r" alembic/versions/0003_retype.py 'def upgrade():\n    op.alter_column(\n        "orders",\n        "total",\n        existing_type=sa.Integer(),\n        type_=sa.Numeric(19, 4),\n    )\n    op.alter_column(\n        "orders",\n        "note",\n        new_column_name="remark",\n    )\n    # op.drop_column("orders", "old")  kept for reference\n    op.execute("DELETE FROM orders")\n\n\ndef downgrade():\n    op.alter_column("orders", "remark", new_column_name="note")\n'
put "$r" db/migrations/004_short.sql 'ALTER TABLE orders ALTER total TYPE numeric(19,4);\nALTER TABLE orders RENAME note TO remark;\nALTER TABLE items MODIFY qty BIGINT;\nALTER TABLE items CHANGE qty quantity BIGINT;\nALTER TABLE orders\n  DROP legacy_code;\nALTER TABLE orders ALTER COLUMN type SET NOT NULL;\nALTER TABLE type ADD COLUMN x int;\n-- DROP TABLE orders; (old note)\nDELETE FROM sessions WHERE expires_at < now();\nALTER TABLE orders RENAME CONSTRAINT a TO b;\n'
put "$r" migrations/20240101_orders.js "exports.up = (knex) => knex.schema.createTable('orders', (t) => t.increments());\nexports.down = (knex) => knex.raw('DROP TABLE orders');\n"
put "$r" migrations/20240102_legacy.js "exports.up = (knex) => knex.schema.dropTable('legacy');\nexport const down = async (knex) => knex.schema.dropTable('legacy_copy');\n"
put "$r" migrations/20240103_alter.js "exports.up = (knex) => knex.schema.alterTable('orders', (t) => {\n  t.renameColumn('note', 'remark');\n  t.dropColumn('old');\n  t.bigInteger('qty').alter();\n});\n"
put "$r" src/migrations/1700000000001-Helper.ts 'export class Helper1700000000001 {\n  public async up(queryRunner) {\n    await this.dropLegacy(queryRunner);\n  }\n\n  public async down(queryRunner) {\n    await queryRunner.createTable(legacy);\n  }\n\n  private async dropLegacy(queryRunner) {\n    await queryRunner.dropTable("legacy");\n  }\n}\n'
put "$r" db/migrations/005_marker.sql 'DROP TABLE a; -- code-quality: destructive-ok: archived, ticket 7\nDROP TABLE customers;\n'
out="$(run scan --repo "$r" --base main --all)"

# Limits live in the standards block: guides name limits.*, and `standards` reports a tool setting
# that says something else (the stricter value should win, in both places).
check "guides name limits.params instead of a number" lacks "$(cat "$STD"/guides/*.md)" 'More than five parameters'
r="$(gate_repo r3-limits)"
sed -i.bak 's|^limits: .*|limits: {function_lines: 50, params: 4}|' "$r/code-quality-rules.md"
printf '[tool.ruff.lint.pylint]\nmax-args = 5\nmax-statements = 50\n' > "$r/pyproject.toml"
printf 'const LIMITS = {\n  functionLines: 40,\n  params: 4,\n};\n' > "$r/eslint.config.mjs"
out="$(run standards --repo "$r")"; code="$(rc standards --repo "$r")"
check "standards: a ruff limit that differs from the block is reported" grep -qF 'pyproject.toml: max-args = 5 differs from limits.params (4)' <<<"$out"
check "standards: an ESLint limit that differs from the block is reported" grep -qF 'eslint.config.mjs: functionLines: 40 differs from limits.function_lines (50)' <<<"$out"
check "standards: limits that agree are not reported" lacks "$out" 'max-statements'
check "standards: differing limits make the block invalid (exit 1)" test "$code" = 1

# Gates the block has no slot for (security, IaC, architecture, another language) go in `other`.
r="$(gate_repo r3-other)"
sed -i.bak 's|^  migrations: |  other: {secrets: "sh tools/types.sh other-secrets", arch-rules: "sh tools/types.sh other-arch"}\n  migrations: |' "$r/code-quality-rules.md"
check "standards: an other gates map is valid" grep -qF 'standards: valid' <<<"$(run standards --repo "$r")"
base_commit "$r"
put "$r" app/a.py 'x = 1\n'
git -C "$r" add app/a.py
(cd "$WORK" && node "$SCRIPT" gate --staged --repo "$r") >/dev/null 2>&1
check "gate: other gates run before a commit" grep -qF 'other-secrets' "$r/.types.log"
check "gate: every other gate runs" grep -qF 'other-arch' "$r/.types.log"
git -C "$r" commit -qm a; rm -f "$r/.types.log"
git -C "$r" switch -q -c feature; put "$r" app/b.py 'x = 1\n'
(cd "$WORK" && node "$SCRIPT" gate --quick --base main --repo "$r") >/dev/null 2>&1
check "gate --quick: other gates wait for the commit" lacks "$(cat "$r/.types.log" 2>/dev/null)" 'other-'
r="$(std_repo r3-go "$(block 'standards_version: 1.0.0\nlanguages: []\nlimits: {function_lines: 60}\nformatter: {}\ngates:\n  other: {vet: "go vet ./...", test: "go test ./..."}\nfile_map: {}')")"
check "standards: a repository in another language can use other gates only" grep -qF 'standards: valid' <<<"$(run standards --repo "$r")"
check "standards: an other gate name must be a plain word" grep -qF 'gates.other' <<<"$(run standards --repo "$(std_repo r3-badname "$(block 'standards_version: 1.0.0\nlanguages: []\nlimits: {function_lines: 60}\nformatter: {}\ngates:\n  other: {"bad name": "true"}\nfile_map: {}')")")"
check "check SKILL points at the block's gates, not a removed table" lacks "$(cat "$CHECK_SKILL/SKILL.md")" 'gate commands in the rules file'

# A repository's stricter standard wins over the pack's defaults, wherever it is written.
check "agent note: the stricter rule wins wherever it is written" grep -qF 'the stricter rule wins' "$RULES_SKILL/templates/agents-block.md"
check "agent note: where neither rule is stricter, the repository's own wins" grep -qF 'where neither is stricter' "$RULES_SKILL/templates/agents-block.md"
check "the template shows where other gates go" grep -qE '^  other: ' "$TEMPLATE"
check "setup looks for the repository's own standards documents" grep -qF 'CONTRIBUTING' "$RULES_SKILL/SKILL.md"
check "setup keeps the stricter limit" grep -qF 'the stricter value' "$RULES_SKILL/references/setup-standards.md"
check "setup never loosens a limit without asking" grep -qF 'never loosen a limit without asking' "$RULES_SKILL/references/setup-standards.md"
check "rules SKILL takes limits from the repository first" lacks "$(cat "$RULES_SKILL/SKILL.md")" 'Use the limits from the standards block.'

# Hooks and CI in a real team: the script must be committed, the hook executable, and a teammate
# without the skills is told, not blocked.
check "setup: commit the skill folder when hooks or CI are adopted" grep -qF 'commit `.claude/skills/code-quality-check/`' "$RULES_SKILL/references/setup-standards.md"
check "setup: .githooks/pre-commit is made executable for everyone" grep -qF 'git update-index --chmod=+x .githooks/pre-commit' "$RULES_SKILL/references/setup-standards.md"
r="$(new_repo r3-nohook)"
base_commit "$r"
out="$( (cd "$r" && sh "$RULES_SKILL/templates/hooks/pre-commit") 2>&1)"; code=$?
check "pre-commit hook without the skill installed does not block the commit" test "$code" = 0
check "pre-commit hook without the skill installed says the gates did not run" has "$out" 'not run'
check "GitHub CI installs Node packages only when the project has them" grep -qF "hashFiles('package-lock.json')" "$RULES_SKILL/templates/ci/github-actions.yml"
check "GitHub CI sets up uv only for a uv project" grep -qF "hashFiles('uv.lock')" "$RULES_SKILL/templates/ci/github-actions.yml"
check "GitLab CI installs Node packages only when the project has them" grep -qF 'if [ -f package-lock.json ]' "$RULES_SKILL/templates/ci/gitlab-ci.yml"
check "CI templates do not claim the whole-project gates skip older code" lacks "$(cat "$RULES_SKILL"/templates/ci/*)" 'older code is not re-checked'

# Each copied example carries a stamp, so an update can tell an unedited copy from an edited one.
unstamped="$(find "$STD/examples" "$STD/presets" -type f ! -name '*.json' | while read -r f; do head -3 "$f" | grep -q 'code-quality standards' || echo "$f"; done)"
check "every example and preset that can hold a comment carries the version stamp" test -z "$unstamped"
check "setup says how a JSON preset (no comments) is updated" grep -qF 'cannot hold a comment' "$RULES_SKILL/references/setup-standards.md"

# The standards block parser refuses what it would read differently from YAML.
std_out() { run standards --repo "$(std_repo "$1" "$(block "$2")")"; }
std_base='standards_version: 1.0.0\nlanguages: [python]\nformatter: {python: ruff-format}\nfile_map: {}'
check "standards: a key given twice in a flow map is refused" has "$(std_out r3-dup "$std_base\nlimits: {params: 5, params: 99}\ngates: {lint: {python: \"true\"}}")" 'given twice'
check "standards: a backslash escape in a double-quoted value is read as YAML reads it" has "$(parsed "$(std_repo r3-esc "$(block "$std_base\nlimits: {params: 5}\ngates: {lint: {python: \"ruff check --exclude \\\\\"build dir\\\\\" {files}\"}}")")")" '--exclude \"build dir\"'
check "standards: type_check values are checked" has "$(std_out r3-tc "$std_base\nlimits: {params: 5}\ntype_check: {python: anything-goes}\ngates: {lint: {python: \"true\"}}")" 'type_check.python'
check "standards: a limit of 0 is refused" has "$(std_out r3-zero "$std_base\nlimits: {params: 0}\ngates: {lint: {python: \"true\"}}")" 'limits.params must be a positive'
check "standards: a YAML tag is refused" has "$(std_out r3-tag "$std_base\nlimits: {params: 5}\nnaming: !!map {}\ngates: {lint: {python: \"true\"}}")" 'not supported'
check "standards: text after a flow value is refused" has "$(std_out r3-trail "$std_base\nlimits: {params: 5} extra\ngates: {lint: {python: \"true\"}}")" 'unexpected text'
check "standards: an empty gate command is refused" has "$(std_out r3-empty "$std_base\nlimits: {params: 5}\ngates: {lint: {python: \"\"}}")" 'must be a command'
check "standards: a gate for an unknown language is refused" has "$(std_out r3-golang "$std_base\nlimits: {params: 5}\ngates: {lint: {go: \"go vet\"}}")" 'gates.lint entry 1: a key must be one of'
r="$(std_repo r3-fence '# Rules\n\n## Standards\n\nNot set up yet.\n\n## Later\n\n```yaml\nstandards_version: 1.0.0\n```\n')"
check "standards: a yaml block under a later heading is not the standards block" test "$(rc standards --repo "$r")" = 2

# File names reach tools as one argument each, whatever they hold.
r="$(gate_repo r3-names)"
sed -i.bak 's|^  migrations: |  openapi: "sh tools/types.sh openapi"\n  migrations: |' "$r/code-quality-rules.md"
base_commit "$r"
put "$r" "app/it's.py" 'BAD quote\n'
put "$r" 'app/a$$b.py' 'BAD dollars\n'
put "$r" 'app/c$&d.py' 'x = 1\n'
put "$r" ./-v.py 'BAD dash\n'
put "$r" scripts/report.sql 'BAD not a migration\n'
git -C "$r" add -A
out="$( (cd "$WORK" && node "$SCRIPT" gate --staged --repo "$r") 2>&1)"
check "gate: a file name with a quote is passed intact" has "$out" "app/it's.py"
check "gate: \$\$ in a file name is kept" has "$out" 'app/a$$b.py'
check "gate: \$& in a file name does not repeat the list" lacks "$out" 'app/c{files}'
check "gate: a file name starting with - is not read as an option" has "$out" '-v.py:1'
check "gate: a .sql file outside a migrations folder skips the migrations gate" lacks "$out" 'report.sql'
check "gate (staged): the OpenAPI gate waits for a spec file" lacks "$(cat "$r/.types.log")" 'openapi'
git -C "$r" reset -q
put "$r" openapi.json '{}\n'
git -C "$r" add openapi.json
(cd "$WORK" && node "$SCRIPT" gate --staged --repo "$r") >/dev/null 2>&1
check "gate (staged): a staged spec file runs the OpenAPI gate" has "$(cat "$r/.types.log")" 'openapi'
mkdir -p "$WORK/outside"; printf 'BAD\n' > "$WORK/outside/x.py"
check "hook: a real file outside the repository is ignored" test -z "$(hook "$r" "$WORK/outside/x.py")"

# Database: a Python helper after downgrade() is not the down step; dropping a constraint is safe.
r="$(new_repo r3-db2)"
base_commit "$r"
put "$r" alembic/versions/0004_helper.py 'def upgrade():\n    _drop_legacy()\n\n\ndef downgrade():\n    pass\n\n\ndef _drop_legacy():\n    op.drop_table("legacy")\n'
put "$r" db/migrations/006_constraint.sql 'ALTER TABLE orders DROP CONSTRAINT fk_orders_customer;\n'
out="$(run scan --repo "$r" --base main --all)"

# A rule's options written over several lines (a multi-line array) keep the depth right.
r="$(new_repo r3-arrays)"
put "$r" .eslintrc.json '{\n  "rules": {\n    "max-lines": [\n      "error",\n      { "max": 300 }\n    ],\n    "no-var": "error"\n  }\n}\n'
base_commit "$r"
put "$r" .eslintrc.json '{\n  "rules": {\n    "max-lines": [\n      "error",\n      { "max": 300 }\n    ],\n    "no-var": "off"\n  }\n}\n'

# A git that hangs stops the run with a plain message (timeout lowered for the test).
mkdir -p "$WORK/git-slow-bin"
printf '#!/bin/sh\nif [ "$1" = "-C" ] && [ "$3" = "-c" ]; then sleep 5; fi\nexec %s "$@"\n' "$(command -v git)" > "$WORK/git-slow-bin/git"
chmod +x "$WORK/git-slow-bin/git"
r="$(new_repo r3-git-slow)"; base_commit "$r"
out="$( (cd "$WORK" && PATH="$WORK/git-slow-bin:$PATH" CODE_QUALITY_GIT_TIMEOUT_MS=300 node "$SCRIPT" scan --repo "$r") 2>&1)"; code=$?
check "a git that hangs is reported as timed out" has "$out" 'git timed out'
check "a git that hangs exits 2 (could not run)" test "$code" = 2

check "check SKILL names the after-edit hook as its one writing exception" grep -qF 'the after-edit hook' "$CHECK_SKILL/SKILL.md"
check "llms.txt lists the gate and standards commands" grep -qF '(`gate`)' "$HUB/llms.txt"

# --- Round-4 review (323dabd): credentials are never shown, only their key and line ---------
# Gate output is filtered strictly: code excerpts under a warning are dropped, and a location
# line that mentions a credential keeps only its location and rule.
r="$(gate_repo r4-frames)"
put "$r" tools/ruff-full.sh "for f in \"\$@\"; do echo 'S105 Possible hardcoded password assigned to: \"password\"'; echo \" --> \$f:3:16\"; echo '  |'; echo '3 |     password = \"Hunter2FrameSecret\"'; echo '  |                ^^^^^^^^^^^^^^^^^^'; echo \"\$f:4:1: E501 password = Hunter2InlineSecret\"; done; exit 1\n"
sed -i.bak 's|lint: {python: "sh tools/lint.sh {files}"|lint: {python: "sh tools/ruff-full.sh {files}"|' "$r/code-quality-rules.md"
base_commit "$r"
put "$r" app/db.py 'x = 1\n'
out="$(hook "$r" "$r/app/db.py")"
check "gate: no secret reaches the hook output" lacks "$out" 'Hunter2'
check "gate: code excerpt lines are dropped" lacks "$out" '3 |'
check "gate: the location of the warning is kept" has "$out" 'app/db.py:3:16'
check "gate: a location line with a credential keeps its location" has "$out" 'app/db.py:4:1'
put "$r" app/token_store.py 'x = 1\n'
put "$r" tools/tokens-lint.sh "echo 'app/token_store.py:12:5: E501 line too long'\necho 'app/token_store.py:20:1: E402 import not at top'\nexit 1\n"
sed -i.bak 's|lint: {python: "sh tools/ruff-full.sh {files}"|lint: {python: "sh tools/tokens-lint.sh"|' "$r/code-quality-rules.md"
git -C "$r" add -A && git -C "$r" commit -qm more
out="$( (cd "$WORK" && node "$SCRIPT" gate --all --repo "$r") 2>&1)"
check "--all: a file name with a secret word is counted" grep -qE 'lint \(python\): failed · 2 places named in 1 file' <<<"$out"

# Error messages and --json never echo a credential.
r="$(gate_repo r4-errors)"
sed -i.bak 's|migrations: {postgres: "sh tools/lint.sh {files}"}|migrations: {postgres: "DATABASE_URL=postgres://app:Hunter2Err@db/app squawk {files}", postgres: "x"}|' "$r/code-quality-rules.md"
check "standards: a parse error does not echo a credential" lacks "$(run standards --repo "$r")" 'Hunter2Err'
check "standards: a parse error still gives its line" grep -qE 'line [0-9]+' <<<"$(run standards --repo "$r")"
put "$r" app/a.py 'x = 1\n'
check "hook: a parse error does not echo a credential" lacks "$(hook "$r" "$r/app/a.py")" 'Hunter2Err'
r="$(gate_repo r4-json)"
sed -i.bak 's|migrations: {postgres: "sh tools/lint.sh {files}"}|migrations: {postgres: "PGPASSWORD=Hunter2Json psql -f {files}"}|' "$r/code-quality-rules.md"
out="$(run standards --json --repo "$r")"
check "standards --json hides a command that holds a credential" lacks "$out" 'Hunter2Json'
check "standards --json says a command is not shown" has "$out" '(command not shown)'
check "standards --json stays valid JSON" node -e 'JSON.parse(process.argv[1])' "$out"

# Pre-commit refuses only partly staged files a gate would read, and never a submodule pointer.
r="$(gate_repo r4-partial)"
base_commit "$r"
put "$r" README.md 'one\n'
git -C "$r" add README.md
put "$r" README.md 'two\n'
put "$r" app/a.py 'x = 1\n'
git -C "$r" add app/a.py
out="$( (cd "$WORK" && node "$SCRIPT" gate --staged --repo "$r") 2>&1)"; code=$?
check "staged: a partly staged file no gate reads does not block" test "$code" = 0
put "$r" app/a.py 'x = 2\n'
out="$( (cd "$WORK" && node "$SCRIPT" gate --staged --repo "$r") 2>&1)"; code=$?
check "staged: a partly staged file a gate reads still blocks" test "$code" = 1
check "staged: the refusal is not counted as a gate" lacks "$out" 'gate failed'
check "staged: a refused file is not checked from the working copy" lacks "$(cat "$r/.format.log" 2>/dev/null)" 'app/a.py'

# A staged spec under a generated folder still triggers the OpenAPI gate.
r="$(gate_repo r4-genspec)"
sed -i.bak 's|^  migrations: |  openapi: "sh tools/types.sh openapi"\n  migrations: |' "$r/code-quality-rules.md"
base_commit "$r"
put "$r" generated/openapi.json '{}\n'
git -C "$r" add generated/openapi.json
(cd "$WORK" && node "$SCRIPT" gate --staged --repo "$r") >/dev/null 2>&1
check "staged: a generated spec file still runs the OpenAPI gate" has "$(cat "$r/.types.log" 2>/dev/null)" 'openapi'

# MIG-DESTRUCTIVE: DELETE with a WHERE is never destructive, whatever the quoting; comments are
# not code; object-form and arrow steps; quoted short-form DROP; a migration's docstring.
r="$(new_repo r4-db)"
base_commit "$r"
put "$r" db/migrations/007_deletes.sql 'DELETE FROM "orders" WHERE id = 1;\nDELETE FROM `sessions` WHERE expires_at < now();\nDELETE FROM ONLY audit_log;\nDELETE FROM jobs RETURNING id;\nALTER TABLE orders DROP "note";\nALTER TABLE items DROP `legacy`;\n/* The old approach was:\nDROP TABLE archive; */\nINSERT INTO notes VALUES ('"'"'a -- b'"'"');\nALTER TABLE x ADD y int;\n'
put "$r" alembic/versions/0005_comments.py '"""Rename columns, drop the old table later."""\n\n\ndef upgrade():\n    op.add_column("orders", sa.Column("note", sa.Text()))  # nullable for now (see ticket\n    op.execute("DELETE FROM sessions " "WHERE expires_at < now()")\n    op.execute("ALTER TABLE orders ADD COLUMN x text")  # drop the old one later\n\n\ndef downgrade():\n    op.drop_column("orders", "note")\n'
put "$r" migrations/20240104_seq.js "module.exports = {\n  up: async (qi) => {\n    await qi.addColumn('orders', 'note', {});\n  },\n  down: async (qi) => {\n    await qi.dropTable('orders_copy');\n  },\n};\n"
put "$r" src/migrations/1700000000002-Arrow.ts 'export class Arrow1700000000002 {\n  public async up(queryRunner) {\n    await dropLegacy(queryRunner);\n  }\n\n  public async down(queryRunner) {\n    await queryRunner.createTable(legacy);\n  }\n}\n\nconst dropLegacy = async (queryRunner) => {\n  await queryRunner.dropTable("legacy");\n};\n'
out="$(run scan --repo "$r" --base main --all)"
check "a block comment is not SQL" lacks "$out" '007_deletes.sql:7 '
check "a block comment's middle line is not SQL" lacks "$out" '007_deletes.sql:8 '
check "-- inside a string does not hide the statement's end" lacks "$out" '007_deletes.sql:9 '
check "a migration docstring is not SQL" lacks "$out" 'alembic/versions/0005_comments.py:1 '
check "a ( in a trailing comment does not join statements" lacks "$out" 'alembic/versions/0005_comments.py:5 '
check "a trailing comment's words are not SQL" lacks "$out" 'alembic/versions/0005_comments.py:7 '
check "a drop in downgrade() after a comment with ( is not reported" lacks "$out" 'alembic/versions/0005_comments.py:11 '
# Tests for the mutations that survived round 4: each one fails if its branch is removed.
r="$(gate_repo r4-mut-gates)"
sed -i.bak 's|^  migrations: |  other: {scan: "sh tools/types.sh other-all"}\n  openapi: "sh tools/types.sh openapi-ci"\n  migrations: |' "$r/code-quality-rules.md"
base_commit "$r"
(cd "$WORK" && node "$SCRIPT" gate --all --repo "$r") >/dev/null 2>&1
check "mutation: other gates run in the debt report" has "$(cat "$r/.types.log" 2>/dev/null)" 'other-all'
git -C "$r" switch -q -c feature; put "$r" app/n.py 'x = 1\n'
(cd "$WORK" && node "$SCRIPT" gate --changed --base main --repo "$r") >/dev/null 2>&1
check "mutation: CI runs the OpenAPI gate without a spec file in the change" has "$(cat "$r/.types.log")" 'openapi-ci'
for msg in 'npm error could not determine executable to run' 'npm error code E404' 'npm error 404 Not Found - GET https://registry.npmjs.org/x'; do
  r="$(gate_repo r4-mut-npm)"
  put "$r" tools/npm-msg.sh "echo '$msg' >&2\nexit 1\n"
  sed -i.bak 's|lint: {python: "sh tools/lint.sh {files}"|lint: {python: "sh tools/npm-msg.sh {files}"|' "$r/code-quality-rules.md"
  put "$r" a.py 'x = 1\n'
  check "mutation: '$msg' means not run" has "$(hook "$r" "$r/a.py")" 'not run: lint (python)'
done
r="$(gate_repo r4-mut-spawn)"; put "$r" a.py 'x = 1\n'; settle_rules "$r"
# A PATH with git (the hook compares the block with the default branch) and no sh.
mkdir -p "$WORK/only-git"; ln -sf "$(command -v git)" "$WORK/only-git/git"
out="$(printf '{"tool_input":{"file_path":"%s"}}' "$r/a.py" | (cd "$WORK" && PATH="$WORK/only-git" "$(command -v node)" "$SCRIPT" gate --hook --repo "$r") 2>&1)"
check "mutation: a gate that cannot start is not run, with the reason" has "$out" 'could not start'
r="$(gate_repo r4-mut-timeout)"; put "$r" a.py 'x = 1\n'
put "$r" tools/slow.sh 'sleep 3\n'
sed -i.bak 's|lint: {python: "sh tools/lint.sh {files}"|lint: {python: "sh tools/slow.sh {files}"|' "$r/code-quality-rules.md"
settle_rules "$r"
out="$(printf '{"tool_input":{"file_path":"%s"}}' "$r/a.py" | (cd "$WORK" && CODE_QUALITY_GATE_TIMEOUT_MS=300 node "$SCRIPT" gate --hook --repo "$r") 2>&1)"
check "mutation: a gate that times out is not run" has "$out" 'timed out'
r="$(new_repo r4-mut-db)"; base_commit "$r"
put "$r" migrations/20240105_alter.js "exports.up = (knex) => knex.schema.alterTable('orders', (t) => {\n  t.bigInteger('qty').alter();\n});\n"
filler="$(for i in $(seq 1 34); do printf '    x%s = 1\n' "$i"; done)"
put "$r" alembic/versions/0006_unclosed.py "def upgrade():\n    op.execute(\"ALTER TABLE x ADD y int\"\n$filler\n    op.drop_table(\"legacy\")\n"
out="$(run scan --repo "$r" --base main --all)"

# Database examples agents copy: models match the migrations; the index migration works when
# reverted; Alembic examples work offline (--sql); each migration commits on its own.
check "SQLAlchemy model has paid_at, like its migrations" grep -qF 'paid_at: Mapped[datetime | None]' "$STD/examples/sqlalchemy/models.py"
check "TypeORM entity has paidAt, like its migrations" grep -qF 'paidAt?: Date | null' "$STD/examples/typeorm/order.entity.ts"
check "TypeORM index migration's down() works inside a transaction" grep -qF 'isTransactionActive' "$STD/examples/typeorm/1700000000001-IndexPaidAt.ts"
check "TypeORM index migration drops a leftover index first, on Postgres only" grep -qF 'if (isPostgres(queryRunner)) {' "$STD/examples/typeorm/1700000000001-IndexPaidAt.ts"
check "Alembic examples read the dialect without a connection" lacks "$(cat "$STD"/examples/sqlalchemy/migration_*.py)" 'get_bind()'
check "Alembic example sets a MySQL lock timeout too" grep -qF 'lock_wait_timeout' "$STD/examples/sqlalchemy/migration_0002_add_paid_at.py"
check "MySQL and MariaDB both get DATETIME(6)" grep -qF '"mysql", "mariadb"' "$STD/examples/sqlalchemy/models.py"
check "guide: Alembic migrations commit one by one" grep -qF 'transaction_per_migration=True' "$STD/guides/database.md"
check "guide: TypeORM migrations commit one by one" grep -qF 'migrationsTransactionMode: "each"' "$STD/guides/database.md"

# Docs and wiring: one precedence rule everywhere; every hook template tolerates a missing script;
# the gate modes come from one table, so the help and the docs list the same ones.
for f in "$RULES_SKILL/templates/hooks/lefthook.yml" "$RULES_SKILL/templates/hooks/pre-commit-config.yaml"; do
  check "$(basename "$f"): a missing check.mjs lets the commit through with a note" grep -qF 'gates not run' "$f"
done
r="$(new_repo r4-lefthook)"; base_commit "$r"
cmd="$(sed -n "s/^      run: '\(.*\)'$/\1/p" "$RULES_SKILL/templates/hooks/lefthook.yml")"
check "lefthook command without the skill exits 0" bash -c 'cd "$1" && sh -c "$2"' _ "$r" "$cmd"
precedence="$(cat "$RULES_SKILL/templates/agents-block.md" "$DOCS" "$RULES_SKILL/SKILL.md" "$TEMPLATE" "$CHECK_SKILL/references/rules/index.md")"
check "precedence: no doc says the repository's rule wins whatever its value" lacks "$precedence" 'that limit is used'
check "precedence: rules index says the stricter rule wins" grep -qF 'the stricter rule wins' "$CHECK_SKILL/references/rules/index.md"
check "precedence: the agent note no longer exempts looser rules in its own file" lacks "$(cat "$RULES_SKILL/templates/agents-block.md")" 'Rules already in this file win over this note'
check "help lists every gate mode" grep -qF -- '--quick' <<<"$(run --help)"
check "check.mjs header lists every gate mode" grep -qE '^//.*--quick' "$SCRIPT"
check "gate modes live in one table" grep -qE '^export const GATE_MODES = ' "$CHECK_SKILL/scripts/lib/gate.mjs"
check "check SKILL does not say tests run before a commit" lacks "$(cat "$CHECK_SKILL/SKILL.md")" 'The tests, migration and OpenAPI gates run before a commit'
check "docs no longer say older code is never re-checked" lacks "$(cat "$DOCS" "$CHECK_SKILL/scripts/lib/gate.mjs")" 'older code is not re-checked'
check "setup says what {files} means in an other gate" grep -qF 'every changed file' "$RULES_SKILL/references/setup-standards.md"
check "summary: the not re-checked count gives its own reason" lacks "$(cat "$CHECK_SKILL/templates/summary.md")" 'not re-checked (run full)'
check "report: a GATE finding's location is the gate's name, never its command" grep -qF "with the gate's name as its location" "$CHECK_SKILL/templates/report.md"

# Standards parser: \" and \\ in double quotes are unescaped as YAML does; text after a closing
# quote is refused; ruff's max-statements (a different unit) is a note, not an error.
r="$(std_repo r4-esc "$(block "$std_base\nlimits: {params: 5}\ngates: {lint: {python: \"grep -nE 'x\\\\\\\\(y\\\\\\\\)' \\\\\"a b\\\\\" {files}\"}}")")"
out="$(parsed "$r")"
check "standards: \\\" in double quotes is read as a quote" grep -qF "grep -nE 'x\\\\(y\\\\)' \\\"a b\\\" {files}" <<<"$out"
check "standards: text after a closing quote is refused" has "$(std_out r4-junk "$std_base\nlimits: {params: 5}\ngates: {lint: {python: \"true\" python: \"x\"}}")" 'unexpected text'
r="$(gate_repo r4-stmts)"
printf '[tool.ruff.lint.pylint]\nmax-statements = 30\n' > "$r/pyproject.toml"
check "standards: ruff max-statements is not compared with function lines" test "$(rc standards --repo "$r")" = 0
r="$(new_repo r4-presets)"
cp "$STD/presets/python/pyproject.toml" "$r/pyproject.toml"; cp "$STD/presets/typescript/eslint.config.mjs" "$r/eslint.config.mjs"
printf '# Rules\n\n## Standards\n\n```yaml\n%s\n```\n' "$(sed -n '/^```yaml$/,/^```$/p' "$TEMPLATE" | sed '1d;$d')" > "$r/code-quality-rules.md"
check "the pack's presets agree with the template's limits" grep -qF 'standards: valid' <<<"$(run standards --repo "$r")"

lines="$(printf 'ALTER TABLE wide\n'; for i in $(seq 1 34); do printf '  ADD COLUMN c%s int,\n' "$i"; done; printf '  DROP legacy;\n')"
r="$(new_repo r4-db-wide)"; base_commit "$r"
put "$r" db/migrations/008_wide.sql "$lines\n"

# --- Round-5 review (0b475b3): shared output quotes no code or tool text ---------------
# Findings carry the location and rule only; a tool's output is reduced to parsed location,
# rule and a count of the lines not shown.
r="$(new_repo r5-titles)"
base_commit "$r"
put "$r" app/s.test.ts 'const db_password = "R5TitleLeak"; it.only("a", () => {});\n'
put "$r" db/migrations/009.sql 'DROP TABLE R5TitleTable;\n'
out="$(run scan --repo "$r" --base main --all)"
check "titles: a suppression finding quotes no code" lacks "$out" 'R5TitleLeak'
check "titles: a destructive step names the kind of change only" lacks "$out" 'R5TitleTable'
check "titles: the finding still gives location and rule" grep -qE 'BAR-FOCUS-TEST · app/s.test.ts:1 — Test focused$' <<<"$out"

r="$(gate_repo r5-gate-text)"
put "$r" tools/noisy.sh "for f in \"\$@\"; do echo \"\$f:3:16: S105 password = R5GateLeak1\"; echo '  - key = \"\"\"-----BEGIN PRIVATE KEY-----'; echo '  - R5GateLeak2body'; echo '> 3 | self.password = \"R5GateLeak3\"'; echo '  │ R5GateLeak4'; echo \"  3:5  error  'apiToken' R5GateLeak5  no-unused-vars\"; sh tools/win.sh; echo 'could not connect to postgres://app:R5GateLeak7@db:5432'; done; exit 1\n"
printf '%s\n' 'printf "%s\\n" "C:\\proj\\app\\my dir\\a.py:7:1: E501 R5GateLeak6"' > "$r/tools/win.sh"
put "$r" 'app/my dir/a.py' 'x = 1\n'
sed -i.bak 's|lint: {python: "sh tools/lint.sh {files}"|lint: {python: "sh tools/noisy.sh {files}"|' "$r/code-quality-rules.md"
base_commit "$r"
put "$r" app/db.py 'x = 1\n'
out="$(hook "$r" "$r/app/db.py")"
check "gate: no tool text reaches the hook" lacks "$out" 'R5GateLeak'
check "gate: a location line keeps its location" has "$out" 'app/db.py:3:16'
check "gate: says how many lines were not shown" grep -qE '[0-9]+ more lines? not shown' <<<"$out"
git -C "$r" add app/db.py
out="$( (cd "$WORK" && node "$SCRIPT" gate --staged --repo "$r") 2>&1)"
check "gate (staged): no tool text is shown" lacks "$out" 'R5GateLeak'
git -C "$r" commit -qm db
out="$( (cd "$WORK" && node "$SCRIPT" gate --all --repo "$r") 2>&1)"
check "gate --all: no tool text in the worst-files list" lacks "$out" 'R5GateLeak'
put "$r" tools/stylish2.sh "echo 'app/db.py'\necho \"  12:3  error  'apiToken' is assigned  no-unused-vars\"\nexit 1\n"
sed -i.bak 's|lint: {python: "sh tools/noisy.sh {files}"|lint: {python: "sh tools/stylish2.sh"|' "$r/code-quality-rules.md"
check "gate: ESLint's default output names the file" grep -qxF 'app/db.py' <<<"$(hook "$r" "$r/app/db.py")"

# Error messages quote no text.
r="$(gate_repo r5-err)"
sed -i.bak 's|migrations: {postgres: "sh tools/lint.sh {files}"}|migrations: {postgres: "self.password=R5ErrLeak squawk {files}", postgres: "x"}|' "$r/code-quality-rules.md"
check "standards: a parse error quotes no text" lacks "$(run standards --repo "$r")" 'R5ErrLeak'

# Partly staged: any gate that reads a file refuses it, with or without {files}; a {files} gate
# left with no files does not run.
r="$(gate_repo r5-partial)"
sed -i.bak 's|types: {python: "sh tools/types.sh py"|types: {python: "! grep -l BAD app/*.py"|' "$r/code-quality-rules.md"
sed -i.bak 's|lint: {python: "sh tools/lint.sh {files}"|lint: {python: "true"|' "$r/code-quality-rules.md"
base_commit "$r"
put "$r" app/a.py 'BAD = 1\n'
git -C "$r" add app/a.py
put "$r" app/a.py 'ok = 1\n'
check "staged: a whole-project gate also refuses a partly staged file" test "$( (cd "$WORK" && node "$SCRIPT" gate --staged --repo "$r") >/dev/null 2>&1; echo $?)" = 1

# MIG-DESTRUCTIVE: DELETE with no WHERE among other statements, in a CTE, with a comment.
r="$(new_repo r5-db)"
base_commit "$r"
put "$r" db/migrations/010.sql 'DELETE FROM orders; UPDATE t SET a = 1 WHERE id = 2;\nWITH g AS (DELETE FROM carts RETURNING *) SELECT * FROM g WHERE g.id > 0;\n'
put "$r" alembic/versions/0007_doc.py '"""Clean up.\n\nTicket #12"""\n\n\ndef upgrade():\n    op.drop_table("legacy")\n\n\ndef downgrade():\n    pass\n'
put "$r" src/migrations/1700000000003-Raw.ts 'export class Raw1700000000003 {\n  public async up(queryRunner) {\n    await queryRunner.query(`DELETE FROM sessions -- no WHERE on purpose\n`);\n  }\n}\n'
out="$(run scan --repo "$r" --base main --all)"

# npx downloads a missing package without asking when stdin is not a TTY, and "squawk",
# "spectral" and "tsc" on npm are unrelated packages: every shipped npx command refuses to install.
npx_any="$(grep -rn 'npx ' "$RULES_SKILL/templates" "$RULES_SKILL/references" "$DOCS" | grep -v 'npx --no-install' || true)"
check "templates: every npx command uses --no-install" test -z "$npx_any"
check "setup installs the real squawk package" grep -qF 'squawk-cli' "$RULES_SKILL/references/setup-standards.md"
check "setup installs the real Spectral package" grep -qF '@stoplight/spectral-cli' "$RULES_SKILL/references/setup-standards.md"

# --- Round-6 review (e2967a3): shared output holds only fixed text and facts checked on disk ------
# Hostile corpus from the reviewers' repros; every secret-looking value contains LEAK. Shared output
# (hook, staged, --all, standards, error messages, --json) is built from fixed words,
# paths that exist in the repository, rules read from a fixed place in a tool's format, numbers and
out="$( (cd "$WORK" && node "$SCRIPT" scan --repo "$WORK" --base AKIAIOSFODNN7LEAKXYZ) 2>&1)"
check "an error line that holds a credential is hidden" lacks "$out" 'AKIAIOSFODNN7LEAKXYZ'

# Gate output: a file is shown only when it exists in the repository, a rule only from its fixed
# place in the tool's format; everything else is counted in "(N more lines not shown)".
r="$(gate_repo r6-gate-text)"
mkdir -p "$r/tools"
cp "$PACK/tests/fixtures/gate/hostile.txt" "$r/tools/hostile.txt"
put "$r" tools/hostile.sh 'cat tools/hostile.txt\nexit 1\n'
sed -i.bak 's|lint: {python: "sh tools/lint.sh {files}"|lint: {python: "sh tools/hostile.sh {files}"|' "$r/code-quality-rules.md"
put "$r" app/a.py 'x = 1\n'
put "$r" app/b.py 'y = 2\n'
base_commit "$r"
put "$r" app/a.py 'x = 2\n'
no_text() { # $1 description, $2 output
  for word in LEAK PIN4321 HTTP404 leakinner docker db.internal os.path ghost; do check "$1: no '$word'" lacks "$2" "$word"; done
}
out="$(hook "$r" "$r/app/a.py")"
no_text "gate hook" "$out"
check "gate hook: a mypy line keeps its location" has "$out" 'app/a.py:3'
check "gate hook: a second mypy line keeps its location" has "$out" 'app/a.py:5'
check "gate hook: a ruff line keeps its location" has "$out" 'app/b.py:5:7'
check "gate hook: an ESLint unix line keeps its location" has "$out" 'app/b.py:6:1'
check "gate hook: a tsc line keeps its location" has "$out" 'app/b.py:7:1'
check "gate hook: ESLint's default output names the file, and its rows are only counted" bash -c 'grep -qxF "app/b.py" <<<"$1" && ! grep -qE "no-unused-vars|^app/b.py:(1:7|2:3|3:1|4:1)$" <<<"$1"' _ "$out"
git -C "$r" add app/a.py
out="$( (cd "$WORK" && node "$SCRIPT" gate --staged --repo "$r") 2>&1)"
no_text "gate staged" "$out"
git -C "$r" commit -qm a
out="$( (cd "$WORK" && node "$SCRIPT" gate --all --repo "$r") 2>&1)"
no_text "gate --all" "$out"
check "gate --all: files that exist are counted" has "$out" 'app/b.py'

# tsc prints "path(line,col): …" and a path may hold parentheses (Next.js route groups).
r="$(gate_repo r6-paren)"
put "$r" 'app/(group)/page.ts' 'x\n'
put "$r" tools/paren.sh "echo 'app/(group)/page.ts(5,3): error TS2304: Cannot find name LEAKparen'\nexit 1\n"
sed -i.bak 's|typescript: "sh tools/lint.sh {files}"|typescript: "sh tools/paren.sh"|' "$r/code-quality-rules.md"
out="$(hook "$r" "$r/app/(group)/page.ts")"
check "gate hook: a tsc path with parentheses keeps its location " has "$out" 'app/(group)/page.ts:5:3'
check "gate hook: the message after it is not shown" lacks "$out" 'LEAKparen'

# A missing tool is named by the fact, never by a word of the command.
r="$(gate_repo r6-gate-missing)"
sed -i.bak "s|lint: {python: \"sh tools/lint.sh {files}\", typescript|lint: {python: \"AUTH_HEADER='Bearer LEAKgate77token' missing-tool-xyz {files}\", typescript|" "$r/code-quality-rules.md"
put "$r" app/a.py 'x = 1\n'
out="$(hook "$r" "$r/app/a.py")"
check "gate: a missing tool is reported as not found" has "$out" 'not found'
check "gate: a missing tool's command is not echoed" lacks "$out" 'LEAK'
check "gate: a missing tool's name is not echoed" lacks "$out" 'missing-tool-xyz'

# Truncation: everything left out is counted, and the hook keeps room for the note.
r="$(gate_repo r6-cap)"
base_commit "$r"
put "$r" app/flood.py 'FLOOD\n'
rows_plus_note() { # $1 output: the problem rows shown plus the count in the note
  local rows left; rows="$(grep -cE '^app/flood.py:' <<<"$1")"
  left="$(grep -oE '\([0-9]+ more lines? not shown' <<<"$1" | grep -oE '[0-9]+')"
  echo $((rows + ${left:-0}))
}
out="$(hook "$r" "$r/app/flood.py")"
check "hook: a long output ends with the count of what was left out" has "$out" 'more lines not shown'
check "hook: rows shown plus rows left out are all 50" test "$(rows_plus_note "$out")" = 50
check "hook: still at most 20 lines" test "$(wc -l <<<"$out")" -le 20
git -C "$r" add app/flood.py
out="$( (cd "$WORK" && node "$SCRIPT" gate --staged --repo "$r") 2>&1)"
check "staged: rows shown plus rows left out are all 50" test "$(rows_plus_note "$out")" = 50
check "staged: a gate with no output says so" has "$(printf 'x\n' > "$r/.none"; sed -i.bak 's|types: {python: "sh tools/types.sh py"|types: {python: "exit 1"|' "$r/code-quality-rules.md"; (cd "$WORK" && node "$SCRIPT" gate --staged --repo "$r") 2>&1)" 'printed nothing'

# standards: errors say the line or the entry and the reason, never the text. The same blocks
# through standards, the hook and a staged gate.
std_leaks=(
  '- python\ngates: {types: "mariadb -uroot -pLEAKstd1 app"}'
  'standards_version: 1.0.0\nlanguages: ["LEAKlang"]'
  'standards_version: 1.0.0\ngates:\n  other: {"export LEAKothername": "true"}'
  'standards_version: 1.0.0\ngates:\n  lint: {"LEAKgatekey": "true"}'
  'standards_version: 1.0.0\ngates:\n  LEAKgate: x'
  'standards_version: 1.0.0\nfile_map:\n  "**/*.py": [LEAKguide]'
  'standards_version: 1.0.0\nLEAKtop: 1'
  'standards_version: 1.0.0\ngates: {lint: {LEAKdup: "a", LEAKdup: "b"}}'
  'standards_version: 1.0.0\nformatter: {LEAKfmt: x}'
  'standards_version: 1.0.0\nlimits: {LEAKlim: 3}'
  'standards_version: 1.0.0\nlanguages: [python]\ngates:\n  lint: {python: LEAKunq "x"}'
)
n=0
for body in "${std_leaks[@]}"; do
  n=$((n + 1))
  d="$(std_repo "r6-std-$n" "$(block "$body")")"
  out="$(run standards --repo "$d")"
  check "standards case $n: it reports an error" has "$out" 'invalid'
  check "standards case $n: no text of the block is echoed" lacks "$out" 'LEAK'
  check "standards case $n: the hook echoes no text" lacks "$(hook "$d" "$d/a.py")" 'LEAK'
  git -C "$d" init -q -b main 2>/dev/null
  check "standards case $n: a staged gate echoes no text" lacks "$( (cd "$WORK" && node "$SCRIPT" gate --staged --repo "$d") 2>&1)" 'LEAK'
done
r="$(gate_repo r6-json)"
sed -i.bak "s|migrations: {postgres: \"sh tools/lint.sh {files}\"}|migrations: {postgres: \"curl --user admin:LEAKpw777 http://x/{files}\"}\n  other: {smoke: \"AUTH=LEAKabc999 ./smoke.sh\"}|" "$r/code-quality-rules.md"
out="$(run standards --json --repo "$r")"
check "standards --json: no gate command is printed" lacks "$out" 'LEAK'
check "standards --json: each gate is still listed by its key" has "$out" '"smoke"'
check "standards --json: a command is replaced by a fixed note" has "$out" '(command not shown)'
check "standards --json: the rest of the block is kept" has "$out" '"function_lines": 50'
check "standards --json: stays valid JSON" node -e 'JSON.parse(process.argv[1])' "$out"

# MIG-DESTRUCTIVE: comments are removed line by line, a WHERE after a bracket counts, and the
# forms the first version missed.
r="$(new_repo r6-db)"
base_commit "$r"
put "$r" alembic/versions/0010_a.py 'def upgrade():\n    op.execute("""\n-- legacy\nDROP TABLE legacy_orders\n""")\n\n\ndef downgrade():\n    pass\n'
put "$r" src/migrations/1700000000010-A.ts 'export class A1700000000010 {\n  public async up(queryRunner) {\n    await queryRunner.query(`\n-- legacy\nDROP TABLE legacy_orders\n`);\n  }\n}\n'
put "$r" db/migrations/011.sql 'DELETE FROM sessions -- expired only\nWHERE expires_at < now();\nDELETE FROM carts c USING (SELECT id FROM stale_carts) s WHERE c.id = s.id;\nDELETE FROM a USING (VALUES (1),(2)) v(id) WHERE a.id = v.id;\n'
put "$r" src/migrations/1700000000011-B.ts 'export class B1700000000011 {\n  public async up(queryRunner) {\n    await queryRunner.query(`DELETE FROM ${esc("orders")} WHERE id = 1`);\n  }\n}\n'
put "$r" alembic/versions/0011_b.py 'def upgrade():\n    op.execute(f"DELETE FROM {table_name(\x27orders\x27)} WHERE paid_at IS NULL")\n'
put "$r" db/migrations/012.sql 'DELETE FROM audit_log /* WHERE kept */;\nDELETE o FROM orders o JOIN refunds r ON r.id = o.id;\n'
put "$r" alembic/versions/0012_c.py 'def upgrade():\n    op.execute(f"DELETE FROM {table_name(\x27orders\x27)}")\n'
out="$(run scan --repo "$r" --base main --all)"

# Staged and changed modes: a change that only deletes files still runs the whole-project gates; a
# whole-project gate refuses to run while tracked files have unstaged edits (untracked: a note).
r="$(gate_repo r6-del)"
put "$r" app/a.py 'from b import foo\n'
put "$r" app/b.py 'foo = 1\n'
base_commit "$r"
git -C "$r" rm -q app/b.py
rm -f "$r/.types.log"
out="$( (cd "$WORK" && node "$SCRIPT" gate --staged --repo "$r") 2>&1)"
check "staged: a delete-only change runs the whole-project gates" test -s "$r/.types.log"
check "staged: a delete-only change is counted" has "$out" '1 staged file'
git -C "$r" checkout -q -b feat
git -C "$r" commit -qm del
rm -f "$r/.types.log"
(cd "$WORK" && node "$SCRIPT" gate --changed --base main --repo "$r") >/dev/null 2>&1
check "changed: a delete-only change runs the whole-project gates" test -s "$r/.types.log"

r="$(gate_repo r6-unstaged)"
sed -i.bak 's|types: {python: "sh tools/types.sh py"|types: {python: "! grep -l BAD app/*.py"|' "$r/code-quality-rules.md"
put "$r" app/a.py 'ok = 1\n'
put "$r" app/b.py 'ok = 2\n'
base_commit "$r"
put "$r" app/a.py 'ok = 3\n'
git -C "$r" add app/a.py
put "$r" app/b.py 'BAD = 1\n'
out="$( (cd "$WORK" && node "$SCRIPT" gate --staged --repo "$r") 2>&1)"; code=$?
check "staged: a whole-project gate refuses while a tracked file has unstaged edits" test "$code" = 1
check "staged: the refusal names the file and says why" bash -c 'grep -qF app/b.py <<<"$1" && grep -qF unstaged <<<"$1"' _ "$out"
git -C "$r" checkout -q app/b.py
put "$r" app/c.py 'ok = 5\n'
out="$( (cd "$WORK" && node "$SCRIPT" gate --staged --repo "$r") 2>&1)"; code=$?
check "staged: an untracked file does not stop the commit" test "$code" = 0
check "staged: an untracked file is mentioned" has "$out" 'untracked'

# A package name from an import is printed only when it has a plain shape.
r="$(new_repo r6-deps)"
put "$r" package.json '{"name": "x", "dependencies": {}}\n'
base_commit "$r"
put "$r" src/a.ts "import a from 'LEAK=odd@name';\nimport b from 'lodash';\n"
out="$(run deps --repo "$r" --base main)"
check "deps: an odd import specifier is not echoed" lacks "$out" 'LEAK'

# A {files} gate with no file of its kind does not run (a commit of docs only runs no Python lint).
r="$(gate_repo r6-nofiles)"
put "$r" tools/ran.sh 'echo ran >> .lint.log\n'
sed -i.bak 's|lint: {python: "sh tools/lint.sh {files}"|lint: {python: "sh tools/ran.sh {files}"|' "$r/code-quality-rules.md"
printf '.lint.log\n' >> "$r/.gitignore"
base_commit "$r"
put "$r" README.md 'docs\n'
git -C "$r" add README.md
(cd "$WORK" && node "$SCRIPT" gate --staged --repo "$r") >/dev/null 2>&1
check "staged: a gate with no file of its kind does not run" test ! -e "$r/.lint.log"
put "$r" app/a.py 'x = 1\n'
git -C "$r" add app/a.py
(cd "$WORK" && node "$SCRIPT" gate --staged --repo "$r") >/dev/null 2>&1
check "staged: the same gate runs when a file of its kind is staged" test -e "$r/.lint.log"
r="$(gate_repo r6-delonly)"
put "$r" tools/ran.sh 'echo ran >> .lint.log\n'
sed -i.bak 's|lint: {python: "sh tools/lint.sh {files}"|lint: {python: "sh tools/ran.sh {files}"|' "$r/code-quality-rules.md"
printf '.lint.log\n' >> "$r/.gitignore"
put "$r" app/a.py 'x = 1\n'
base_commit "$r"
git -C "$r" rm -q app/a.py
(cd "$WORK" && node "$SCRIPT" gate --staged --repo "$r") >/dev/null 2>&1
check "staged: a delete-only commit does not run a {files} gate with no files" test ! -e "$r/.lint.log"

# Examples and docs.
check "TypeORM AddPaidAt: the column type depends on the database" grep -qF 'isPostgres(queryRunner) ? "timestamptz"' "$STD/examples/typeorm/1700000000000-AddPaidAt.ts"
check "no source file keeps the old 'shown()' stub" fails grep -q 'shown(' "$CHECK_SKILL/scripts/lib/standards.mjs"

# --- Round-7 review (2651744): the last echoes -----
# The note in AGENTS.md: its text is never echoed; a guide is named only when it is a known guide.
d="$(std_repo r7-note "$(block "$MINIMAL")")"
note '  - `**/*.py`: python.md, LEAKguidetext, password=LEAKnote\n  - `**/ghp_LEAKglob*`: python.md\n  - `AKIALEAKnotaglob0123`: python.md\n' > "$d/AGENTS.md"
out="$(run standards --repo "$d")"
check "standards: a note line with free text is reported as drift" has "$out" 'differs from file_map'
check "standards: no text of the note is echoed" lacks "$out" 'LEAK'
check "standards: the hook echoes no text of the note" lacks "$(hook "$d" "$d/a.py")" 'LEAK'
check "standards: a pattern of the note is still named when it looks like a glob" has "$out" '**/*.py'

# --json: keys of free-text maps are replaced by their position; a gate's name stays.
d="$(std_repo r7-json "$(block "$MINIMAL\nnaming:\n  LEAKnamekey: x\ncoverage:\n  LEAKcovkey: 80")")"
sed -i.bak 's|"\*\*/\*.py": \[python\]|"LEAKglobkey/**/*.py": [python]|' "$d/code-quality-rules.md"
out="$(run standards --repo "$d" --json)"
check "standards --json: no key of naming, coverage or file_map is printed" lacks "$out" 'LEAK'
check "standards --json: the gates are still listed by key" has "$out" '"lint"'
check "standards --json: still valid JSON" node -e 'JSON.parse(process.argv[1])' "$out"
d="$(std_repo r7-othername "$(block "standards_version: 1.0.0\ngates:\n  other: {abcdefghijklmnopqrstuvwxyzabcdefgh: \"true\"}")")"
check "standards: a gate name over 24 characters is refused" has "$(run standards --repo "$d")" 'gates.other entry'

# Gate output: a rule only after a space following the location; colour codes are stripped; a
# symlinked repository keeps its locations; paths outside the repository are never shown.
r="$(gate_repo r7-gate)"
put "$r" app/a.py 'x = 1\n'
mkdir -p "$WORK/repos/r7-outside" && printf 'x\n' > "$WORK/repos/r7-outside/x.py"
put "$r" tools/odd.sh 'printf "%s\\n" "app/a.py:2:TOKEN123 = \\"LEAKabc\\"" "app/a.py:3: PIN4321 = 5" "app/a.py:4: S105 shown rule" "app/a.py:6:TOKEN456 words after the location"\nprintf "\\033[1mapp/a.py\\033[0m:5:6: \\033[31mE501\\033[0m message\\n"\nprintf "%s\\n" "/etc/hostname:1:1: E501 outside" "../r7-outside/x.py:1:1: E501 outside"\nprintf "%s/app/a.py:7:1: E501 real path\\n" "$(pwd -P)"\nexit 1\n'
sed -i.bak 's|lint: {python: "sh tools/lint.sh {files}"|lint: {python: "sh tools/odd.sh {files}"|' "$r/code-quality-rules.md"
base_commit "$r"
out="$(hook "$r" "$r/app/a.py")"
check "gate hook: a code identifier right after file:line: is not a rule" lacks "$out" 'TOKEN123'
check "gate hook: a word right after file:line: with no space is not a rule even without an assignment" lacks "$out" 'TOKEN456'
check "gate hook: a code identifier after a space and before an assignment is not a rule" lacks "$out" 'PIN4321'
check "gate hook: a rule after a space is read" has "$out" 'app/a.py:4'
check "gate hook: colour codes do not hide the location" has "$out" 'app/a.py:5:6'
check "gate hook: a path outside the repository is never shown" lacks "$out" 'hostname'
check "gate hook: a relative path out of the repository is never shown" lacks "$out" 'r7-outside'
ln -s "$r" "$WORK/r7-link"
out="$(hook "$WORK/r7-link" "$WORK/r7-link/app/a.py")"
check "gate hook: a symlinked repository keeps the locations of real paths" has "$out" 'app/a.py:7:1'
out="$(hook "$WORK/r7-link" "$r/app/a.py")"
check "gate hook: the edited file may be named through the real path" has "$out" 'app/a.py:7:1'

# Setup docs explain the refusal.
check "setup-standards.md explains the whole-project refusal while other files have unstaged edits" grep -qF 'whole-project gate' "$RULES_SKILL/references/setup-standards.md"
check "README explains the whole-project refusal" grep -qiF 'unstaged edits elsewhere' "$DOCS"
check "the pre-commit template says how to get past the refusal" grep -qF 'git stash --keep-index' "$RULES_SKILL/templates/hooks/pre-commit"

# SQL: more MySQL DELETE forms, and a /* inside a string does not hide a later statement.
r="$(new_repo r7-db)"
base_commit "$r"
put "$r" db/migrations/020.sql 'DELETE t.* FROM orders t JOIN refunds r ON r.id = t.id;\nDELETE db.t FROM db.t JOIN u ON u.id = t.id;\nDELETE IGNORE t FROM t JOIN u ON u.id = t.id;\nDELETE LOW_PRIORITY t FROM t JOIN u ON u.id = t.id;\n'
put "$r" db/migrations/021.sql "SELECT '/*';\nDROP TABLE t;\nSELECT '*/';\n"
put "$r" alembic/versions/0021_str.py 'def upgrade():\n    op.execute("SELECT \x27/*\x27; DROP TABLE t; SELECT \x27*/\x27;")\n'
out="$(run scan --repo "$r" --base main --all)"

# A key named like an Object property is an ordinary key.
d="$(std_repo r7-proto "$(block "${MINIMAL/ruff-format/ruff-format, constructor: black}")")"
check "standards: a key named constructor is read as an ordinary key" has "$(parsed "$d")" '"constructor"'
check "standards: a key named constructor is an unknown key, not a crash" test "$(rc standards --repo "$d")" = 1
d="$(std_repo r7-many "$(block 'standards_version: 1.0.0\ngates:\n  lint: {a1: x, a2: x, a3: x, a4: x, a5: x, a6: x, a7: x, a8: x, a9: x, b1: x, b2: x, b3: x, b4: x, b5: x, b6: x, b7: x, b8: x, b9: x, c1: x, c2: x, c3: x, c4: x, c5: x}')")"
put "$d" a.py 'x = 1\n'
check "hook: a long list of validation errors ends with a count" has "$(hook "$d" "$d/a.py")" 'more error'

# --- Round 9 (after the critical review of rounds 1-8): built by construction -----------------
# Gate output: a rule is shown only when it is the id of a known tool (a code with a known prefix,
# a listed mypy or squawk id, a pyright report name) or has the shape of an ESLint rule in its
# column; a path is shown as the file's own path. Real formats of the tools in the templates.
r="$(gate_repo r9-formats)"
put "$r" app/a.py 'x = 1\n'
put "$r" app/b.ts 'x\n'
put "$r" m.sql 'select 1;\n'
put "$r" Dockerfile 'FROM x\n'
put "$r" tools/s.sh 'echo\n'
cp "$PACK/tests/fixtures/gate/formats.txt" "$r/tools/formats.txt"
put "$r" tools/show.sh 'sed "s|/ABS|$(pwd -P)|" tools/formats.txt\nprintf "\\033[1m\\033[33mwarning[\\033]8;;https://x.example/r\\007ban-drop-table\\033]8;;\\007]\\033[0m: msg\\n \\033[94m ╭▸ \\033[0mm.sql:1:2\\n"\nexit 1\n'
sed -i.bak 's|lint: {python: "sh tools/lint.sh {files}"|lint: {python: "sh tools/show.sh {files}"|' "$r/code-quality-rules.md"
base_commit "$r"
put "$r" app/a.py 'x = 2\n'
git -C "$r" add app/a.py
out="$( (cd "$WORK" && node "$SCRIPT" gate --staged --repo "$r") 2>&1)"
for word in LEAK TOKEN1234 AKIA12345 hunter2 leakword; do check "r9 gate: no '$word'" lacks "$out" "$word"; done
for row in 'app/a.py:3:5' 'app/a.py:4' 'app/a.py:5' 'app/a.py:6:1' 'app/a.py:7:1' 'app/a.py:8:1' 'app/a.py:9' 'app/a.py:10:1' \
  'Dockerfile:3' 'm.sql:0:14' 'm.sql:0:15' 'm.sql:1:1' 'app/b.ts' 'm.sql' 'app/a.py:11:10' 'tools/s.sh' 'm.sql:1:2'; do
  check "r9 gate: '$row' is shown" grep -qxF "$row" <<<"$out"
done
# Rows that give a line without their file (ESLint's and sqlfluff's default output) are only counted.
check "r9 gate: no rule name, and no row without its file" bash -c '! grep -qE "F401|E501|assignment|DL3008|prefer-robust|require-lock|CP01|reportAssignment|SC2086|no-unused-vars|no-explicit-any|ban-drop-table|m.sql:(2:1|3:1)$|app/b.ts:[0-9]" <<<"$1"' _ "$out"
put "$r" vendor/lib.py 'x = 1\n'
check "hook: a vendored or generated file runs no gate" test -z "$(hook "$r" "$r/vendor/lib.py")"

# Error messages are fixed words: no value from the command line is echoed.
r="$(new_repo r9-cli)"; base_commit "$r"
for args in "bogus-LEAKcmd" "scan --LEAKopt" "scan --repo $r --base LEAKbase" "scan --repo $WORK/LEAKnorepo" "compare $WORK/LEAKa.md $WORK/LEAKb.md" "standards --repo $WORK/LEAKnorepo2"; do
  # shellcheck disable=SC2086
  out="$(run $args)"
  check "cli '${args%% *}': no value is echoed" lacks "$out" 'LEAK'
  # shellcheck disable=SC2086
  check "cli '${args%% *}': exit 2" test "$(rc $args)" = 2
done
check "cli: an unknown base is named as such" has "$(run scan --repo "$r" --base nope)" 'unknown base'

# Migrations: read by one scanner (strings, comments, statements), so prose and other statements
# are not deletes, and no input takes more than linear time.
r="$(new_repo r9-db)"
base_commit "$r"
put "$r" db/migrations/030.sql "REVOKE SELECT, INSERT, UPDATE, DELETE ON orders FROM app_user;\nCREATE TRIGGER t AFTER DELETE ON a BEGIN INSERT INTO log SELECT old.id FROM x; END;\nCOMMENT ON TABLE t IS 'we delete all old rows from t nightly';\nINSERT INTO audit(msg) VALUES ('delete from x');\n# DELETE FROM t;\nALTER INDEX a RENAME TO b;\nSELECT 1 /* don't delete from x */;\n"
put "$r" db/migrations/031.sql "DELETE FROM t /* it's WHERE */;\nDELETE FROM u -- WHERE later\n;\n"
put "$r" alembic/versions/0030_p.py 'def upgrade():\n    log("we do not delete expired rows from cache here")\n    op.execute("INSERT INTO a(m) VALUES (\x27delete from x\x27)")\n'
out="$(run scan --repo "$r" --base main --all)"
r="$(new_repo r9-dbperf)"
base_commit "$r"
awk 'BEGIN { for (i = 0; i < 20000; i++) print "DROP TABLE t" i ";" }' > "$WORK/r9-drops.sql"
awk 'BEGIN { for (i = 0; i < 3000; i++) printf "DELETE FROM a "; print "WHERE x = 1;"; for (i = 0; i < 20000; i++) printf "DELETE x "; print ";"; for (i = 0; i < 30000; i++) printf "/* "; print "*/ SELECT 1;"; for (i = 0; i < 20000; i++) printf "ALTER TABLE a "; print ";" }' > "$WORK/r9-long.sql"
mkdir -p "$r/db/migrations" && cp "$WORK/r9-drops.sql" "$r/db/migrations/040.sql" && cp "$WORK/r9-long.sql" "$r/db/migrations/041.sql"

# Docs.
check "report.md: no field quotes code or tool output" grep -qF 'No field quotes code or tool output' "$CHECK_SKILL/templates/report.md"
check "setup names the reporters the gates can read" grep -qF 'reporter' "$RULES_SKILL/references/setup-standards.md"

# --- Round-9 review (269c04f): the last words taken by shape ----------
# Migrations: a /* inside a string that is not SQL does not swallow the file.
r="$(new_repo r9b-db)"
base_commit "$r"
put "$r" alembic/versions/0040_doc.py '"""Removes everything under legacy/* schemas.\n\nRevision ID: 0040\n"""\n\nNOTE = """\nsee docs/* for the plan\n"""\n\n\ndef upgrade():\n    op.drop_table("users")\n'
put "$r" db/migrations/050.sql "INSERT INTO a(m) VALUES ('it\\\\'s'); DROP TABLE old;\nALTER TABLE \"o'brien\" DROP COLUMN x;\n"
out="$(run scan --repo "$r" --base main --all)"

# The hook names only a file that exists; a control character in a name is never printed.
r="$(gate_repo r9b-hook)"
base_commit "$r"
out="$(hook "$r" "$r/sub/LEAK-hunter2-not-a-file.py")"
check "hook: a file that does not exist runs nothing and is not named" test -z "$out"
# An invalid block is reported with its reasons by every gate mode.
sed -i.bak 's|^limits: |colour: blue\nlimits: |' "$r/code-quality-rules.md"
out="$( (cd "$WORK" && node "$SCRIPT" gate --staged --repo "$r") 2>&1)"
check "gate --staged: an invalid block says why" has "$out" 'a top-level key must be one of'
check "gate --staged: an invalid block exits 2" test "$( (cd "$WORK" && node "$SCRIPT" gate --staged --repo "$r") >/dev/null 2>&1; echo $?)" = 2

# Names printed from code: a package name and an ignored rule code only in their plain shape.
r="$(new_repo r9b-names)"
put "$r" package.json '{"name": "x", "dependencies": {}}\n'
put "$r" pyproject.toml '[tool.ruff]\nignore = ["E501"]\n'
base_commit "$r"
put "$r" src/a.ts "import a from 'sk_live_leak9x8y7z6w5v4u';\nimport b from 'AKIAIOSFODNN7EXAMPLE';\nimport c from 'react-dom';\nimport d from '@types/node';\n"
put "$r" pyproject.toml '[tool.ruff]\nignore = ["E501", "LEAK9", "AKIA1234", "W503"]\n'
out="$(run --repo "$r" --base main --all)"
check "deps: a token-shaped import is not named" lacks "$out" 'leak9x'
check "deps: nor an upper-case one" lacks "$out" 'AKIA'
check "scan: an ignored code that is no known code is not named" lacks "$out" 'LEAK9'

# Second reviewer of round 9: the remaining words by shape, and guards the mutation run found untested.
r="$(new_repo r9c-packet)"
put "$r" README.md 'x\n'
put "$r" old.env 'A=LEAKrenamed9x\n'
base_commit "$r"
git -C "$r" mv old.env plain.txt
put "$r" .env 'B=LEAKtracked9x\n'
put "$r" credentials.json '{"a": "LEAKcredjson9x"}\n'
put "$r" package-lock.json '{"x": "LEAKlock9x"}\n'
put "$r" k8s/q.yaml "apiVersion: v1\nkind: 'Secret'\nstringData:\n  ref: LEAK8F3K2_QUOTED1\n"
put "$r" v.yaml 'apiid: SK_LIVE_LEAK51H8XYZABC123DEF456GHI789\nenvref: $LEAK8F3K29AB\ntmpl: ${leak8f3k29ab}\ncfn: !Ref LEAK8f3k29ab7\nbuild: 1.0-leak1b2c3d4e\ntag: leak9f8e7d6c5b4a39281706f5e4d3c2\nLEAKb3Blbn9zc2gta2V5=more\nleak9a8b7c6d: x\ntype: ClusterIP\napi: v1\nbuild2: 1.2.0-rc1\n[LEAKsect9x8y]\n'
git -C "$r" add -A
out="$(run scan --repo "$r" --base main)"
check "scan: the header names the base by its commit, not by the text given" grep -qE '· base [0-9a-f]{7} ·' <<<"$out"
r="$(gate_repo r9c-gate)"
put "$r" app/a.py 'x = 1\n'
put "$r" m.sql 'select 1;\n'
put "$r" tools/odd.sh 'printf "%s\\n" "LEAK105 not a known code" "  --> app/a.py:1:1" "app/a.py:2: error: x  [hunter]" "app/a.py:3:1 - error: x (reportLEAKabcdefgh)" "== [m.sql] FAIL" "L:   2 | P:   1 | CP01 | Keywords must be upper case." "                       | [capitalisation.keywords]" "L:   4 | P:   3 | LT01 | Spacing."\nexit 1\n'
sed -i.bak 's|lint: {python: "sh tools/lint.sh {files}"|lint: {python: "sh tools/odd.sh {files}"|' "$r/code-quality-rules.md"
base_commit "$r"
out="$(hook "$r" "$r/app/a.py")"
check "gate: a header word that is no known code, an unknown bracket id and an odd report name are not rules" lacks "$out" 'LEAK'
check "gate: nor is [hunter]" lacks "$out" 'hunter'
check "gate: sqlfluff's default output names the file once" test "$(grep -cxF 'm.sql' <<<"$out")" = 1
d="$(std_repo r9c-json "$(block "$MINIMAL")")"
sed -i.bak 's|"\*\*/\*.py": \[python\]|"leak9a8b7c6d/**": [python]|' "$d/code-quality-rules.md"
check "standards --json: a file pattern with a token-shaped part is shown by position" lacks "$(run standards --repo "$d" --json)" 'leak9a'
# --- Standards content: guides, examples, presets --------------------------------
GUIDE_LIST="$(cd "$WORK" && node --input-type=module -e "import { GUIDES } from '$CHECK_SKILL/scripts/lib/standards.mjs'; console.log(GUIDES.join(' '))")"
check "the pack lists its guides" test -n "$GUIDE_LIST"
for g in $GUIDE_LIST; do
  f="$STD/guides/$g.md"
  while IFS= read -r ref; do
    check "guide $g: its example exists: $ref" test -f "$STD/$ref"
  done < <(grep -oE '`examples/[A-Za-z0-9._/-]+\.[a-z]+`' "$f" 2>/dev/null | tr -d '`' | sort -u)
  check "guide $g: exists" test -f "$f"
  check "guide $g: within 150 lines (loaded while writing code)" test "$(wc -l < "$f" 2>/dev/null || echo 999)" -le 150
  check "guide $g: first line is the version stamp" grep -qE "^<!-- code-quality standards $pack_version · managed by /code-quality-rules" <<<"$(head -1 "$f" 2>/dev/null)"
  check "guide $g: names its standard in the first lines" grep -qE '^Standard: ' <<<"$(head -5 "$f" 2>/dev/null)"
done
while IFS= read -r ex; do
  check "example within 60 lines: ${ex#"$STD"/}" test "$(wc -l < "$ex")" -le 60
done < <(find "$STD/examples" -type f 2>/dev/null)
check "no Python bytecode or test caches inside the skills (they would be installed)" \
  test -z "$(find "$PACK/skills" \( -name __pycache__ -o -name .pytest_cache -o -name '*.pyc' \) -print)"
for d in python fastapi sqlalchemy typescript nestjs express react typeorm; do
  check "examples exist for $d" test -d "$STD/examples/$d"
done
for f in python/pyproject.toml typescript/eslint.config.mjs typescript/tsconfig.base.json typescript/tsconfig.node.json \
  typescript/tsconfig.nestjs.json typescript/tsconfig.react.json typescript/.prettierrc.json common/.editorconfig \
  sql/.sqlfluff openapi/.spectral.yaml; do
  check "preset exists: $f" test -f "$STD/presets/$f"
  [ "$f" = typescript/.prettierrc.json ] && continue  # "{}": Prettier's defaults on purpose; JSON has no comments
  check "preset carries the version stamp: $f" grep -qF "code-quality standards $pack_version" "$STD/presets/$f"
done 2>/dev/null
check "python preset sets the parameter limit to 5" grep -qE '^max-args = 5' "$STD/presets/python/pyproject.toml"
check "python preset uses Google docstrings" grep -qE '^convention = "google"' "$STD/presets/python/pyproject.toml"
check "typescript preset sets the parameter limit to 5" grep -qE 'params: 5' "$STD/presets/typescript/eslint.config.mjs"
check "typescript preset says why ESLint stays on 9" grep -qF 'ESLint stays on 9' "$STD/presets/typescript/eslint.config.mjs"
check "spectral preset requires a documented 4xx" grep -qF 'operation-documents-a-client-error' "$STD/presets/openapi/.spectral.yaml"

# --- Setting the standards up in a repository (code-quality-rules) ---------------
T="$RULES_SKILL/templates"
check "agent note fits 15 lines (it loads every session)" test "$(wc -l < "$T/agents-block.md")" -le 15
check "agent note points at the guides in docs/standards/" grep -qF 'docs/standards/' "$T/agents-block.md"
check "agent note carries the file map placeholder" grep -qF '`<pattern>`: <guide>.md' "$T/agents-block.md"
check "agent note points at team.md" grep -qF 'team.md' "$T/agents-block.md"
check "agent note: no formatting by hand" grep -qF "Don't format by hand" "$T/agents-block.md"
check "agent note: no new suppressions without asking" grep -qF 'suppression' "$T/agents-block.md"
check "team.md template exists" test -f "$T/team.md"
check "Claude hook template is valid JSON" node -e "JSON.parse(require('fs').readFileSync(process.argv[1], 'utf8'))" "$T/hooks/claude-settings.json"
check "Claude hook runs after Edit, Write and MultiEdit" grep -qF '"matcher": "Edit|Write|MultiEdit"' "$T/hooks/claude-settings.json"
check "Claude hook calls gate --hook" grep -qF 'gate --hook' "$T/hooks/claude-settings.json"
for f in pre-commit lefthook.yml pre-commit-config.yaml; do
  check "pre-commit template $f calls gate --staged" grep -qF 'gate --staged' "$T/hooks/$f"
done
for f in github-actions.yml gitlab-ci.yml; do
  check "CI template $f calls gate --changed against the target branch" grep -qF 'gate --changed --base' "$T/ci/$f"
done
SETUP="$RULES_SKILL/references/setup-standards.md"
check "rules skill points at the setup reference" grep -qF 'references/setup-standards.md' "$RULES_SKILL/SKILL.md"
check "setup copies guides into docs/standards/" grep -qF 'docs/standards/' "$SETUP"
check "setup never changes team.md" grep -qF 'never changes `docs/standards/team.md`' "$SETUP"
check "setup asks before a stamped file with local edits is replaced" grep -qF 'local edits' "$SETUP"
check "setup uses pyright standard for existing code" grep -qF 'pyright-standard' "$SETUP"
check "setup offers the format-everything commit and .git-blame-ignore-revs" grep -qF '.git-blame-ignore-revs' "$SETUP"
check "setup records teams' own tools in coverage" grep -qF 'coverage' "$SETUP"
check "setup verifies the result with check.mjs standards" grep -qF 'check.mjs standards' "$SETUP"
check "setup knows the hook needs the skills inside the repository" grep -qF 'install.js code-quality' "$SETUP"

# The check skill uses the standards.
check "brief points to the guides file_map lists for the files" grep -qF 'file_map' "$CHECK_SKILL/SKILL.md"
check "brief names docs/standards" grep -qF 'docs/standards/' "$CHECK_SKILL/SKILL.md"
# Design slop: brief looks for code to reuse before any is written; set-up offers the tools that find copies and unused code.
check "brief searches names for existing code" grep -qF 'git grep -n -i -w' "$CHECK_SKILL/SKILL.md"
check "brief lists existing code to reuse" grep -qF '**Existing code to reuse:**' "$CHECK_SKILL/SKILL.md"
check "brief lists what not to build" grep -qF '**Not building:**' "$CHECK_SKILL/SKILL.md"
check "brief opens no source file" grep -qF 'Do not open source files' "$CHECK_SKILL/SKILL.md"
check "brief's line limit is the same in the skill, the README and the eval" bash -c 'grep -qF "at most 50 lines" "$1/SKILL.md" && grep -qF "at most 50 lines" "$2/README.md" && grep -qF "at most 50 lines" "$2/evals/check-brief-cancel-order/case.yaml" && grep -qF "at most 50 lines" "$2/evals/check-brief-cancel-order/graders/01-at-most-50-lines.md" && ! grep -rqF "30 lines" "$1/SKILL.md" "$2/README.md" "$2/evals/check-brief-cancel-order"' _ "$CHECK_SKILL" "$PACK"
check "eval: brief case grades the reuse list" grep -qF 'refund' "$PACK/evals/check-brief-cancel-order/graders/07-names-existing-code-to-reuse.md"
check "eval: brief case grades the not-building list" test -f "$PACK/evals/check-brief-cancel-order/graders/08-lists-what-not-to-build.md"
SETUP_DOC="$RULES_SKILL/references/setup-standards.md"
check "set-up offers a copy-paste detector as a gate" grep -qE 'duplicates.*jscpd.*--threshold' "$SETUP_DOC"
check "set-up offers an unused-code checker as a gate" bash -c 'grep -qE "unused.*knip" "$1" && grep -qF "vulture" "$1"' _ "$SETUP_DOC"
check "set-up says existing copies must not block" grep -qF "today's figure" "$SETUP_DOC"
check "set-up says when the design gates run" grep -qF 'not after each step' "$SETUP_DOC"
check "set-up names the two tools as gaps when missing" grep -qE 'no copy-paste detector, no unused-code checker' "$RULES_SKILL/SKILL.md"
check "README: a test file deleted with its code still blocks" grep -qF 'deleted together with the code it tested' "$DOCS"
# Found by the eval run of 30 Nov: quick must stay a script run, print the template, and full must start its reviewer.
check "quick reads no changed file and adds no finding of its own" grep -qF 'Do not read the changed files and add no finding of your own' "$CHECK_SKILL/SKILL.md"
check "quick says what to do when it sees a problem: name it under NOT CHECKED" grep -qF 'name it under NOT CHECKED for the full review' "$CHECK_SKILL/SKILL.md"
check "quick prints the summary template, read first" grep -qF 'Read `templates/summary.md` and print the summary in exactly its layout' "$CHECK_SKILL/SKILL.md"
check "full starts the reviewer with the subagent tool" grep -qF 'start it with your subagent tool (Agent or Task)' "$CHECK_SKILL/SKILL.md"
check "eval: full cases grade that a reviewer subagent was started" test -f "$EVALS/check-full-retry-unsafe-handler/graders/10-starts-a-reviewer-subagent.md" -a -f "$EVALS/check-full-iac-public-bucket/graders/10-starts-a-reviewer-subagent.md"
check "eval: clean-change grader accepts any test runner" grep -qF 'unittest or pytest' "$EVALS/check-quick-clean-change/graders/02-runs-the-tests.md"
check "eval: py-dependency passes because nothing was found" grep -qF 'because the script found nothing' "$EVALS/check-quick-py-dependency/graders/03-result-is-pass.md"
check "full starts the reviewer however small the change" grep -qF 'however small the change' "$CHECK_SKILL/SKILL.md"
check "full never calls a review independent unless a subagent was started" grep -qF 'Never describe the review as separate or independent unless you started a subagent in this run' "$CHECK_SKILL/SKILL.md"
check "report header names a subagent only if one ran" grep -qF "only if you started one in this run" "$CHECK_SKILL/templates/report.md"
check "eval: the reviewer grader needs a tool call in the trace, not the report's words" bash -c 'grep -qF "A sentence in the report is not evidence" "$1/check-full-retry-unsafe-handler/graders/10-starts-a-reviewer-subagent.md" && grep -qF "A sentence in the report is not evidence" "$1/check-full-iac-public-bucket/graders/10-starts-a-reviewer-subagent.md"' _ "$EVALS"
check "README says the pack installs and runs as a pair, by slash command only" grep -qF "installs as a pair" "$DOCS"
check "README names the design gates" grep -qF 'copy-paste detector' "$DOCS"
check "quick runs the standards gates with gate --changed" grep -qF 'gate --changed --base' "$CHECK_SKILL/SKILL.md"
check "quick --all gives the report of existing problems" grep -qF 'gate --all' "$CHECK_SKILL/SKILL.md"
check "quick --all never fails" grep -qF 'never fails' "$CHECK_SKILL/SKILL.md"
check "the arguments list --all" grep -qE '^`/code-quality-check .*\[--all\]' "$CHECK_SKILL/SKILL.md"
check "quick passes on the STANDARDS line" grep -qF 'STANDARDS' "$CHECK_SKILL/SKILL.md"

# End to end: the pack installed by the hub, then the shipped hook templates used as they are.
r="$(gate_repo e2e)"
(cd "$r" && node "$HUB/install.js" code-quality) >/dev/null 2>&1
mkdir -p "$r/.githooks" && cp "$T/hooks/pre-commit" "$r/.githooks/pre-commit" && chmod +x "$r/.githooks/pre-commit"
git -C "$r" config core.hooksPath .githooks
base_commit "$r" >/dev/null 2>&1
check "e2e: the first commit passes the pre-commit hook" git -C "$r" rev-parse --verify -q HEAD
put "$r" app/bad.py 'BAD\n'
git -C "$r" add app/bad.py
out="$(git -C "$r" commit -qm bad 2>&1)"; code=$?
check "e2e: the pre-commit template blocks a commit with a lint failure" test "$code" -ne 0
check "e2e: the blocked commit shows the failure" grep -qF 'app/bad.py:' <<<"$out"
hook_cmd="$(node -e "console.log(JSON.parse(require('fs').readFileSync(process.argv[1], 'utf8')).hooks.PostToolUse[0].hooks[0].command)" "$T/hooks/claude-settings.json")"
out="$(printf '{"tool_name":"Edit","tool_input":{"file_path":"%s/app/bad.py"}}' "$r" | CLAUDE_PROJECT_DIR="$r" sh -c "$hook_cmd" 2>&1)"; code=$?
check "e2e: the Claude hook template reaches the installed script" test "$code" = 2
check "e2e: the Claude hook shows the agent the failure" grep -qF 'app/bad.py:' <<<"$out"

# Real tools: CQ_TOOLS=<dir with py/bin and node/node_modules> runs every example and preset
# through them (tests/standards-tools.sh). Without it, nothing is claimed: the run says SKIPPED.
if [ -n "${CQ_TOOLS:-}" ] && [ -x "$CQ_TOOLS/py/bin/ruff" ] && [ -x "$CQ_TOOLS/node/node_modules/.bin/eslint" ]; then
  # shellcheck source=standards-tools.sh
  source "$PACK/tests/standards-tools.sh"
else
  echo "SKIPPED (not run): examples and presets against real tools; set CQ_TOOLS (see tests/standards-tools.sh)"
fi

RULES_DIR="$CHECK_SKILL/references/rules"
check "data.md has DB-NAME" grep -qE '^### DB-NAME — ' "$RULES_DIR/data.md"
check "data.md has DB-DESTRUCTIVE" grep -qE '^### DB-DESTRUCTIVE — ' "$RULES_DIR/data.md"
check "data.md DB-NAME names the identifier length limits" grep -qF '63' "$RULES_DIR/data.md"
check "engineering.md SQL naming row points to DB-NAME" grep -qE '^\s*\| SQL \| see DB-NAME' "$RULES_DIR/engineering.md"
check "design.md parameter limit is 5 (the ruff/pylint default)" grep -qF '≤ 5 parameters' "$RULES_DIR/design.md"

# --- Safety net: planted marker and known answers ------------------------------
. "$PACK/tests/safety-net.sh"

# --- Security hardening: someone else's repository or branch -------------------
. "$PACK/tests/hardening.sh"

# --- The cheat sheet is for people, and may not fall behind what it summarises -----------------
CHEAT="$CHECK_SKILL/CHEATSHEET.md"
check "cheatsheet lists every flag in SKILL.md's usage line" bash -c '
  for f in $(grep "^\`/code-quality-check" "$1" | grep -oE -- "--[a-z-]+" | sort -u); do grep -qF -- "$f" "$2" || { echo "missing $f"; exit 1; }; done' _ "$CHECK_SKILL/SKILL.md" "$CHEAT"
check "cheatsheet names the three modes, the marks and the trust flag" bash -c 'for w in brief quick full "🔴" "🟠" "🟡" "🟢" "❔" "NOT CHECKED" "--trust-rules" CODE_QUALITY_GATE_ENV; do grep -qF -- "$w" "$1" || exit 1; done' _ "$CHEAT"
for mode in quick staged changed all; do
  check "cheatsheet: gate --$mode is a mode the script has" bash -c 'grep -qF -- "gate --$1" "$2" && (cd "$3" && node "$4" gate --help 2>&1 || node "$4" --help 2>&1) | grep -qF -- "--$1"' _ "$mode" "$CHEAT" "$WORK" "$SCRIPT"
done

# --- Installed through the hub ----------------------------------------------
for kind in sh js; do
  t="$WORK/install-$kind"
  mkdir -p "$t"
  case "$kind" in
    sh) (cd "$t" && bash "$HUB/install.sh" code-quality) >/dev/null 2>&1 ;;
    js) (cd "$t" && node "$HUB/install.js" code-quality) >/dev/null 2>&1 ;;
  esac
  check "$kind install: exits 0" test $? = 0
  for dir in .agents/skills .claude/skills; do
    for skill in "${SKILLS[@]}"; do
      check "$kind install: $dir/$skill matches source" diff -r "$PACK/skills/$skill" "$t/$dir/$skill"
    done
    check "$kind install: rules skill finds default rules in $dir" \
      test -f "$t/$dir/code-quality-rules/../code-quality-check/references/rules/index.md"
    check "$kind install: the standards are installed in $dir" test -f "$t/$dir/code-quality-rules/standards/guides/python.md"
  done
  check "$kind install: AGENTS.md left alone (block is opt-in)" test ! -e "$t/AGENTS.md"
done

echo "code-quality: passed: $pass  failed: $fail"
[ "$fail" -eq 0 ]
