#!/usr/bin/env bash
# Tests for the sql-review pack: its skill files, its install through the hub, and
# scripts/scratch-db.sh (against a fake docker, plus SQLite for real).
# Usage: packs/sql-review/tests/run.sh                    (needs bash, node and sqlite3)
#        SQL_REVIEW_LIVE=postgres,mysql packs/sql-review/tests/run.sh
#            also starts real containers for the engines named (needs Docker; slow).
#            Naming sqlserver or oracle passes --accept-license: only do it if you accept
#            that image's licence terms.
set -u

for tool in node sqlite3; do
  command -v "$tool" >/dev/null 2>&1 || { echo "packs/sql-review/tests/run.sh needs $tool; install it and run again." >&2; exit 2; }
done

PACK="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
HUB="$(cd "$PACK/../.." && pwd)"
SKILL="$PACK/skills/sql-review"
SCRATCH="$SKILL/scripts/scratch-db.sh"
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
exits() { local want="$1"; shift; "$@" >/dev/null 2>&1; test "$?" = "$want"; }

# --- Skill files -------------------------------------------------------------
check "SKILL.md exists" test -f "$SKILL/SKILL.md"
check "frontmatter name matches folder" grep -qx "name: sql-review" "$SKILL/SKILL.md"
check "has a description" grep -q '^description: ' "$SKILL/SKILL.md"
check "scratch-db.sh exists" test -f "$SCRATCH"
for engine in postgres mysql sqlserver oracle sqlite; do
  check "engine note: $engine" test -f "$SKILL/references/engines/$engine.md"
done
check "every path SKILL.md names exists" bash -c '
  cd "$1" && for f in $(grep -oE "\`(references|templates|scripts)/[^\` ]*\`" SKILL.md | tr -d "\`" | sort -u); do
    test -e "$f" || { echo "missing $f"; exit 1; }
  done' _ "$SKILL"
check "SKILL.md names at least one path" bash -c '[ "$(grep -cE "\`(references|templates|scripts)/" "$1")" -ge 3 ]' _ "$SKILL/SKILL.md"

# --- Report format, modes and rule IDs ----------------------------------------
REPORT="$SKILL/templates/report.md"
RULES="$SKILL/references/rules"
check "report_template_has_result_line" grep -q '^RESULT: ' "$REPORT"
check "RESULT and NOT CHECKED are separate lines" bash -c '! grep "^RESULT: " "$1" | grep -q "NOT CHECKED" && grep -q "^NOT CHECKED: " "$1"' _ "$REPORT"
for level in '🔴 BLOCKING' '🟠 SHOULD FIX' '🟡 CONSIDER' '🟢 PASS' '❔ Waiting on the author'; do
  check "report template uses: $level" grep -qF "$level" "$REPORT"
done
check "report template: detail lines" bash -c 'for k in evidence why fix verify; do grep -qE "^ +$k: " "$1" || exit 1; done' _ "$REPORT"
check "report template: not-a-certification note" grep -qi 'not a certification' "$REPORT"
check "report template has no JSON block (JSON goes to its own file)" fails grep -qF '```json' "$REPORT"
# --- Two outputs: a console summary for people, the detailed report in a file -----------
SUMMARY="$SKILL/templates/summary.md"
check "summary_template_has_no_rule_ids" bash -c 'test -f "$1" && ! grep -qE "(QRY|IDX|LOAD|RES|INJ)-[A-Z]" "$1"' _ "$SUMMARY"
check "summary: one line per problem with Where and What to do" bash -c 'grep -qF "Where:" "$1" && grep -qF "What to do:" "$1" && grep -qE "Must fix.*Should fix.*Consider" "$1"' _ "$SUMMARY"
check "summary: plain how-sure phrases" bash -c 'for p in "plain in the code" "worked out from the code" "full mode can prove it" "proven on a test database"; do grep -qF "$p" "$1" || exit 1; done' _ "$SUMMARY"
check "summary: test database line" grep -qF 'Test database:' "$SUMMARY"
check "summary: RESULT then NOT CHECKED on the next line" awk '/^RESULT: /{r=NR} /^NOT CHECKED: /{if (r && NR==r+1) ok=1} END{exit !ok}' "$SUMMARY"
check "summary: closing note" grep -qi 'not a certification' "$SUMMARY"
check "SKILL.md asks to save the detailed report, default no" bash -c 'grep -qF ".reviews/sql-review.md" "$1" && grep -qi "default: no" "$1"' _ "$SKILL/SKILL.md"
check "SKILL.md: unattended runs don't ask" grep -qi 'unattended' "$SKILL/SKILL.md"
check "SKILL.md: --json writes .reviews/sql-review.json" grep -qF '.reviews/sql-review.json' "$SKILL/SKILL.md"
check "SKILL.md: earlier reports are kept with a timestamp" grep -qF 'sql-review-<YYYY-MM-DD-HHMM>.md' "$SKILL/SKILL.md"
check "SKILL.md points to the summary template" grep -qF 'templates/summary.md' "$SKILL/SKILL.md"
check "README describes the two outputs" bash -c 'grep -qF ".reviews/sql-review.json" "$1" && grep -qi "console" "$1"' _ "$DOCS"
check "SKILL.md points to the report template" grep -qF 'templates/report.md' "$SKILL/SKILL.md"
check "SKILL.md has quick and full modes" bash -c 'grep -q "^## quick" "$1" && grep -q "^## full" "$1"' _ "$SKILL/SKILL.md"
check "full asks first and defaults to no" bash -c 'grep -qF "Proceed?" "$1" && grep -qi "default is no" "$1"' _ "$SKILL/SKILL.md"
check "SKILL.md documents --json" grep -qF -- '--json' "$SKILL/SKILL.md"
check "quick says reasoned, not checked" grep -qi 'reasoned' "$SKILL/SKILL.md"
check "reports are saved under .reviews/" grep -qF '.reviews/sql-review.md' "$SKILL/SKILL.md"
check "README says how to use it without installing" grep -qi 'without installing' "$DOCS"
check "README explains how to read the report" grep -q '^## Reading the detailed report' "$DOCS"
# Rules live in one file per group; each group says when it applies, and each rule starts with its ID.
for group in query indexes load resilience injection; do
  check "rule group file: $group" test -f "$RULES/$group.md"
  check "rule group $group says when it applies" grep -q '^Applies to: ' "$RULES/$group.md"
done
rules() { cat "$RULES"/*.md | grep '^- \*\*'; }
check "every rule has an ID" bash -c '! cat "$1"/*.md | grep "^- \*\*" | grep -qvE "^- \*\*(QRY|IDX|LOAD|RES|INJ)-[A-Z0-9-]+ · "' _ "$RULES"
check "rule IDs are unique" bash -c '[ -z "$(cat "$1"/*.md | grep -oE "^- \*\*(QRY|IDX|LOAD|RES|INJ)-[A-Z0-9-]+" | sort | uniq -d)" ]' _ "$RULES"
check "42 rules" test "$(rules | wc -l)" -eq 42
check "the old single checklist is gone" test ! -e "$SKILL/references/checklist.md"
for id in RES-DATA-LOSS RES-RUNNER-EXIT IDX-INVALID-LEFT RES-LOCK-STACK LOAD-SESSION-STATE QRY-MATCH-UNIQUE QRY-ORDER-STABLE RES-RERUN-SAFE; do
  check "rules include $id" bash -c 'cat "$1"/*.md | grep -qF -- "- **$2 · "' _ "$RULES" "$id"
done
check "MySQL and Oracle notes point to RES-RERUN-SAFE" bash -c 'grep -qF RES-RERUN-SAFE "$1/mysql.md" && grep -qF RES-RERUN-SAFE "$1/oracle.md"' _ "$SKILL/references/engines"
# Situational detail lives in references read only when needed; SKILL.md keeps the guarantees.
MR="$SKILL/references/mr.md"
FULL="$SKILL/references/full-mode.md"
check "full_mode_lives_in_its_own_reference" bash -c 'test -f "$1" && grep -q "^## Seeding" "$1" && grep -q "^## Scratch database" "$1"' _ "$FULL"
check "SKILL.md no longer carries the full-mode sections" bash -c '! grep -qE "^## (Seeding|Scratch database)" "$1" && grep -qF "references/full-mode.md" "$1"' _ "$SKILL/SKILL.md"
check "--mr details live in references/mr.md" bash -c 'test -f "$1" && grep -qF "references/mr.md" "$2"' _ "$MR" "$SKILL/SKILL.md"
check "skill_documents_mr_option" bash -c 'grep -qF -- "--mr" "$1" && grep -qF "refs/merge-requests/" "$2" && grep -qF "refs/pull/" "$2"' _ "$SKILL/SKILL.md" "$MR"
check "--mr never posts" grep -qiE 'never posts?' "$SKILL/SKILL.md"
check "mr_target_marked_assumed" bash -c 'grep -qF "(assumed)" "$1" && grep -qF "(assumed)" "$2"' _ "$SKILL/SKILL.md" "$REPORT"
check "--mr: pass --base when the target differs, ask when the diff looks wrong" bash -c 'grep -qiE "targets another branch.*--base|--base.*targets another branch" "$1" && grep -qi "looks wrong" "$1"' _ "$MR"
check "--mr: bare number infers the platform from the remote host, one fallback" bash -c 'grep -qi "bare number" "$1" && grep -qi "remote.s.*host\|host of the remote" "$1" && grep -qi "fallback\|other platform" "$1"' _ "$MR"
check "a caller asking for its own format skips the templates" grep -qi 'its own format' "$SKILL/SKILL.md"
# 13.5 KB since the hardening rules (data not instructions, links, plain refs, rules from the base).
check "SKILL.md stays under 13.5 KB" test "$(wc -c < "$SKILL/SKILL.md")" -lt 13500
check "rule groups are picked from their Applies-to lines with one grep" grep -qF "grep '^Applies to' references/rules/*.md" "$SKILL/SKILL.md"
check "--pr is an alias of --mr" bash -c 'grep -qF -- "--pr" "$1" && grep -qF -- "--pr" "$2" && grep -qiF "pull request" "$2"' _ "$SKILL/SKILL.md" "$MR"
check "SKILL.md documents --yes for unattended full runs" bash -c 'grep -qF -- "--yes" "$1" && grep -qi "unattended" "$1"' _ "$SKILL/SKILL.md"
check "full-mode.md: real SQL from ORM code" grep -qi 'literal' "$FULL"
check "full-mode.md: seeding past triggers and constraints" bash -c 'grep -qi trigger "$1" && grep -qi "check constraint" "$1"' _ "$FULL"
check "full-mode.md: clean-up check and no bytecode in the clone" bash -c 'grep -qF PYTHONDONTWRITEBYTECODE "$1" && grep -qi "leftover\|left behind" "$1"' _ "$FULL"
check "postgres note: partial index under a generic plan" grep -qF 'force_generic_plan' "$SKILL/references/engines/postgres.md"
check "scratch-db help documents --var" grep -qF -- '--var NAME=VALUE' "$SCRATCH"
check "full-mode: the cost block is printed even with --yes" grep -qi 'even with `--yes`' "$FULL"
check "full-mode: schema from git archive, not a worktree" bash -c 'grep -qF "git archive" "$1" && grep -qi "image of the same major" "$1"' _ "$FULL"
check "full-mode: real SQL via statement listeners" grep -qi 'listener' "$FULL"
check "full-mode: triggers that fire on the seed's statement type" grep -qi "statement type" "$FULL"
check "mr.md: use local commits when the fetch fails but they exist" grep -qi 'already local' "$MR"
# The cheatsheet is for people: one page, and it may never fall behind the options it summarises.
CHEAT="$SKILL/CHEATSHEET.md"
check "cheatsheet exists" test -f "$CHEAT"
check "cheatsheet lists every flag in SKILL.md's usage line" bash -c '
  for f in $(grep "^\`/sql-review" "$1" | grep -oE -- "--[a-z-]+" | sort -u); do grep -qF -- "$f" "$2" || { echo "missing $f"; exit 1; }; done' _ "$SKILL/SKILL.md" "$CHEAT"
check "cheatsheet lists every scratch-db command and --var" bash -c 'for c in up url exec down engines -- --var --accept-license; do grep -qF -- "$c" "$1" || exit 1; done' _ "$CHEAT"
check "cheatsheet covers modes, engines and severities" bash -c 'for w in quick full postgres timescaledb mysql mariadb sqlserver oracle sqlite "🔴" "🟠" "🟡" "🟢" "❔"; do grep -qF -- "$w" "$1" || exit 1; done' _ "$CHEAT"
check "cheatsheet fits on one screen (at most 50 lines)" test "$(wc -l < "$CHEAT")" -le 50
# Findings from the code-quality-check full review (2026-11-25).
check "full-mode: project tools run with a minimal environment aimed only at the scratch database" bash -c 'grep -qF "env -i" "$1" && grep -qF "PG*" "$1" && grep -qi "stop if" "$1"' _ "$FULL"
check "cost block names the project code full mode will run" bash -c 'grep -qF "will run" "$1" && grep -qi "no credentials" "$2"' _ "$SKILL/SKILL.md" "$FULL"
# From the code-quality-check full verification at 9a1b6f5.
check "full-mode: every DATABASE_URL= run line uses the minimal environment" bash -c 'lines="$(grep -F "DATABASE_URL=\"" "$1")" && ! grep -vF "env -i" <<<"$lines"' _ "$FULL"
check "full-mode: exec --timeout on other engines leaves the statement running, said" grep -qi "keeps running" "$FULL"
check "full-mode: the scratch folder is made in step 1 and removed in step 4" bash -c 'grep -qF "scratch=\"\$(mktemp -d)\"" "$1" && grep -qF "rm -rf \"\${scratch:?}\"" "$1" && ! grep -qF "<scratch>" "$1"' _ "$FULL"
# From the code-quality-check full verification at d04030f.
check "full-mode: \$scratch survives separate shells (set again, \${scratch:?}, home made)" bash -c '! grep -qF "\"\$scratch" "$1" && grep -qF "mkdir -p \"\${scratch:?}/home\"" "$1" && grep -qi "new shell" "$1"' _ "$FULL"
check "full-mode: no-network is best effort, and the install runs under env -i too" bash -c 'grep -qi "best effort" "$1" && grep -qi "install.*under .env -i" "$1"' _ "$FULL"
check "SKILL.md: the no-install rule allows full mode's scratch-folder install" grep -qF 'install outside the scratch folder' "$SKILL/SKILL.md"
check "full-mode: S is an absolute path set again in every command" bash -c '! grep -qx "S=scripts/scratch-db.sh" "$1" && grep -qF "S=<this skill'"'"'s folder>/scripts/scratch-db.sh" "$1"' _ "$FULL"
check "full-mode: says which proxy and certificate settings may pass through env -i" bash -c 'grep -qF "HTTPS_PROXY" "$1" && grep -qF "SSL_CERT_FILE" "$1"' _ "$FULL"
check "exit 1 also means the SQL failed: header, full-mode, cheatsheet" bash -c 'for f; do grep -qi "SQL failed" "$f" || { echo "missing in $f"; exit 1; }; done' _ "$SCRATCH" "$FULL" "$CHEAT"
check "down --all keeping --yes is said to be on purpose" grep -qi "on purpose" "$SCRATCH"
check "full-mode: an image with no digest is named by its image ID" grep -qi "image ID" "$FULL"
check "full-mode: install with network first, then run the code without it" grep -qi "install.*first.*network\|network.*install.*first" "$FULL"
check "full-mode and cost block: the project code runs unsandboxed, said plainly" bash -c 'grep -qi "not a sandbox" "$1" && grep -qF -- "--network container:" "$1" && grep "will run" "$2" | grep -qi "no sandbox"' _ "$FULL" "$SKILL/SKILL.md"
check "--out PATH: same rename-first rule as the default path" bash -c 'grep -qF "or to PATH" "$1" && grep -qi "rename it first" "$1"' _ "$SKILL/SKILL.md"
check "mr.md: one schema method (no worktree), and the ref is deleted even after a failed run" bash -c '! grep -qF "git worktree add" "$1" && grep -qF "full-mode.md" "$1" && grep -qi "even if the run fails" "$1"' _ "$MR"
check "unattended has an explicit signal: --unattended or CI" bash -c 'grep "^\`/sql-review" "$1" | grep -qF -- "--unattended" && grep -qF "\`CI\`" "$1" && grep -qi "when in doubt, ask" "$1" && grep -qi "output only" "$1"' _ "$SKILL/SKILL.md"
check "full-mode: password visible to docker inspect, said plainly" grep -qF "docker inspect" "$FULL"
check "full-mode: name the exact image used (tag and digest)" grep -qi "digest" "$FULL"
check "full-mode and cheatsheet: down --all needs --yes, exec has --timeout" bash -c 'grep -qF -- "--all --yes" "$1" && grep -qF -- "--timeout" "$1" && grep -qF -- "--all --yes" "$2"' _ "$FULL" "$CHEAT"
check "postgres note: psql exit behaviour, checked on a named version" bash -c 'grep -qF "psql 16.15" "$1" && grep -qi "whole file" "$1" && grep -qF "exits 3" "$1"' _ "$SKILL/references/engines/postgres.md"
check "injection rules apply to runtime SQL, not fixed migration DDL" bash -c 'grep "^Applies to: " "$1" | grep -qi runtime && grep "^Applies to: " "$1" | grep -qi "not.*migration\|migration.*not"' _ "$RULES/injection.md"
check "no-git scope is covered" grep -qF 'base: none (scope from' "$SKILL/SKILL.md"
check "R is defined as rules with a verdict" grep -qi 'rules checked.*verdict\|verdict.*rules checked' "$SKILL/SKILL.md"
check "NOT CHECKED has a length limit" grep -qF '200 characters' "$SKILL/SKILL.md"
check "proven has four values in the JSON template" grep -qF '"proven": "checked | likely | reasoned | evident"' "$SKILL/templates/report.json"
check "SKILL.md explains the proven words" bash -c 'for w in checked likely reasoned evident; do grep -qE "\*\*$w:?\*\*" "$1" || exit 1; done' _ "$SKILL/SKILL.md"
check "load rules apply to pools, caches and hot paths only" bash -c 'grep "^Applies to: " "$1" | grep -q pool && grep "^Applies to: " "$1" | grep -q cache && grep "^Applies to: " "$1" | grep -q "every request"' _ "$RULES/load.md"
check "eval case: mysql-migration-only" bash -c 'test -f "$1/evals/mysql-migration-only/prompt.md" && test -f "$1/evals/mysql-migration-only/files/CHANGE.md" && [ "$(ls "$1/evals/mysql-migration-only/graders" | wc -l)" -ge 4 ]' _ "$PACK"
check "resilience rules apply to statements that remove or overwrite data, wherever they are written" bash -c 'grep "^Applies to: " "$1" | grep -q "remove or overwrite data" && grep "^Applies to: " "$1" | grep -q "application code"' _ "$RULES/resilience.md"
check "RES-DATA-LOSS names every kind of loss" bash -c 'r=$(grep -F -- "- **RES-DATA-LOSS · " "$1"); for w in DROP TRUNCATE DELETE UPDATE WHERE; do echo "$r" | grep -q "$w" || exit 1; done' _ "$RULES/resilience.md"
check "RES-DATA-LOSS reads SQL written inside a string" bash -c 'grep -F -- "- **RES-DATA-LOSS · " "$1" | grep -qi "inside a string"' _ "$RULES/resilience.md"
check "cheat sheet lists data loss under RES-" bash -c 'grep "^- \`RES-\`" "$1" | grep -q "data loss"' _ "$SKILL/CHEATSHEET.md"
check "eval case: raw-sql-data-loss" bash -c 'd="$1/evals/raw-sql-data-loss"; test -f "$d/prompt.md" && test -f "$d/case.yaml" && test -x "$d/place-files.sh" && test -f "$d/files/CHANGE.md" && [ "$(ls "$d/graders" | wc -l)" -ge 4 ]' _ "$PACK"
check "eval case raw-sql-data-loss keeps its SQL inside Python strings" bash -c 'd="$1/evals/raw-sql-data-loss/files"; grep -rqE "DELETE FROM|TRUNCATE" "$d/migrations" "$d/app" --include="*.py" && ! ls "$d/migrations" | grep -q "\.sql$"' _ "$PACK"
check "eval cases live beside tests, not in the skill" bash -c 'test -d "$1/evals/orm-n-plus-one" && test ! -e "$2/evals"' _ "$PACK" "$SKILL"

# --- Installed through the hub ----------------------------------------------
for kind in sh js; do
  t="$WORK/install-$kind"
  mkdir -p "$t"
  case "$kind" in
    sh) check "$kind: installer exits 0" bash -c 'cd "$1" && bash "$2/install.sh" sql-review' _ "$t" "$HUB" ;;
    js) check "$kind: installer exits 0" bash -c 'cd "$1" && node "$2/install.js" sql-review' _ "$t" "$HUB" ;;
  esac
  for dir in .agents/skills .claude/skills; do
    check "$kind: $dir/sql-review matches source" diff -r "$SKILL" "$t/$dir/sql-review"
    check "$kind: $dir scratch-db.sh is executable" test -x "$t/$dir/sql-review/scripts/scratch-db.sh"
    check "install_ships_no_evals ($kind, $dir)" test ! -e "$t/$dir/sql-review/evals"
  done
done

# --- scratch-db.sh against a fake docker ---------------------------------------
FAKE_BIN="$WORK/fake-bin"
mkdir -p "$FAKE_BIN"
cp "$PACK/tests/fake-docker.sh" "$FAKE_BIN/docker"
chmod +x "$FAKE_BIN/docker"

# Run scratch-db.sh with a fresh fake docker state; $FD is that state's folder.
new_fake() { export FD="$WORK/fake-$1"; mkdir -p "$FD/containers"; : > "$FD/calls"; }
sdb() {
  SQL_REVIEW_DOCKER="$FAKE_BIN/docker" FAKE_DOCKER_DIR="$FD" SQL_REVIEW_STATE="$WORK/state" \
    bash "$SCRATCH" "$@"
}
run_calls() { grep -c '^run ' "$FD/calls"; }
# Checks that need a pipe or a compound test run in `bash -c`, which needs these.
export FAKE_BIN SCRATCH WORK
export -f sdb run_calls
# A container with our name pattern that this script did not start (no labels).
foreign() { mkdir -p "$FD/containers/sql-review-$1"; : > "$FD/containers/sql-review-$1/labels"; touch "$FD/containers/sql-review-$1/ready"; }

new_fake usage
check "no arguments: exits 2" exits 2 sdb
check "--help: exits 0" sdb --help
check "engines: lists every engine" bash -c '[ "$(sdb engines | sort | tr "\n" " ")" = "mariadb mysql oracle postgres sqlite sqlserver timescaledb " ]'
check "unknown engine: exits 2" exits 2 sdb up nosuchdb --id x

new_fake nodocker
check "docker daemon down: exits 2" exits 2 env FAKE_DOCKER_INFO_EXIT=1 \
  SQL_REVIEW_DOCKER="$FAKE_BIN/docker" FAKE_DOCKER_DIR="$FD" bash "$SCRATCH" up postgres --id x
check "docker not installed: exits 2" exits 2 env SQL_REVIEW_DOCKER="$WORK/no-such-docker" bash "$SCRATCH" up postgres --id x

# The first rule: never act on a database this script did not start.
new_fake foreign
foreign mine
check "scratch_db_refuses_foreign_url: url exits 3" exits 3 sdb url mine
check "refuses foreign: exec exits 3" exits 3 sdb exec mine "select 1"
check "refuses foreign: down exits 3" exits 3 sdb down mine
check "refuses foreign: container left alone" test -d "$FD/containers/sql-review-mine"
check "refuses foreign: up exits 3" exits 3 sdb up postgres --id mine
check "refuses foreign: up starts nothing" test "$(run_calls)" = 0
check "refuses foreign: down --all skips it" bash -c 'sdb down --all --yes >/dev/null 2>&1 && test -d "$FD/containers/sql-review-mine"'

# Licences are accepted only by the person running it.
for engine in sqlserver oracle; do
  new_fake "lic-$engine"
  check "$engine without --accept-license: exits 2" exits 2 sdb up "$engine" --id l
  check "$engine without --accept-license: nothing started" test "$(run_calls)" = 0
  check "$engine with --accept-license: exits 0" sdb up "$engine" --id l --accept-license
done

new_fake up
out="$(sdb up postgres --id r1 2>&1)"; code=$?
check "up postgres: exits 0" test "$code" = 0
check "up postgres: prints the id" grep -qx 'id=r1' <<<"$out"
check "up postgres: prints a postgres url on localhost, password masked" grep -qE '^url=postgresql://review:\*\*\*@127\.0\.0\.1:49999/review$' <<<"$out"
check "up postgres: never prints the password" bash -c '
  pw="$(sed -n "s/^sql-review.password=//p" "$FD/containers/sql-review-r1/labels")"
  [ -n "$pw" ] && ! grep -qF "$pw" <<<"$1"' _ "$out"
check "up postgres: one container, our name" test -d "$FD/containers/sql-review-r1"
check "up postgres: labelled as ours" grep -qx 'sql-review.managed=1' "$FD/containers/sql-review-r1/labels"
check "up postgres: port bound to localhost only" grep -q -- '-p 127.0.0.1::5432' "$FD/calls"
check "up postgres: default image" grep -qx 'postgres:18' "$FD/containers/sql-review-r1/image"
check "up again: idempotent, no second run" bash -c 'sdb up postgres --id r1 >/dev/null && [ "$(run_calls)" = 1 ]'
check "up again: same url" bash -c '[ "$(sdb up postgres --id r1 | grep ^url=)" = "$(grep ^url= <<<"$1")" ]' _ "$out"
check "up same id, other engine: exits 2" exits 2 sdb up mysql --id r1
check "url: prints the full url, with the password" bash -c '
  pw="$(sed -n "s/^sql-review.password=//p" "$FD/containers/sql-review-r1/labels")"
  [ "$(sdb url r1)" = "postgresql://review:$pw@127.0.0.1:49999/review" ]'
check "exec: runs SQL in our container" sdb exec r1 "select 1"
check "exec: reads SQL from stdin" bash -c 'echo "select 1" | sdb exec r1'
check "exec_var_passes_psql_v" bash -c 'sdb exec r1 --var n1=42 --var who=a "select :n1" && grep "^exec -i sql-review-r1 psql" "$FD/calls" | tail -n 1 | grep -q -- "-v n1=42 -v who=a"'
check "exec --var without = exits 2" exits 2 sdb exec r1 --var oops "select 1"
check "exec --var with a bad name exits 2" exits 2 sdb exec r1 --var "1x=2" "select 1"
check "exec_timeout_stops_a_slow_query" bash -c 'out="$(FAKE_DOCKER_EXEC_SLEEP=5 timeout 20 bash -c "sdb exec r1 --timeout 1 \"select pg_sleep(60)\"" 2>&1)"; [ "$?" = 1 ] && grep -q "timed out after 1 s" <<<"$out"'
check "exec --timeout: Postgres also gets a statement timeout, a second after the client's" bash -c 'grep "^exec -i" "$FD/calls" | tail -n 1 | grep -qF "PGOPTIONS=-c statement_timeout=2s"'
check "exec --timeout 0 exits 2" exits 2 sdb exec r1 --timeout 0 "select 1"
check "exec --timeout x exits 2" exits 2 sdb exec r1 --timeout x "select 1"
check "exec_failed_statement_exits_1_not_refused" bash -c 'out="$(FAKE_DOCKER_EXEC_EXIT=3 bash -c "sdb exec r1 \"select broken\"" 2>&1)"; [ "$?" = 1 ] && grep -qF "exec failed (client exit 3)" <<<"$out"'
check "url on a stopped container exits 1 and says so" bash -c 'touch "$FD/containers/sql-review-r1/stopped"; out="$(sdb url r1 2>&1)"; rc=$?; rm -f "$FD/containers/sql-review-r1/stopped"; [ "$rc" = 1 ] && grep -qi "stopped" <<<"$out"'
check "--image: overrides the default" bash -c 'sdb up postgres --id r2 --image timescale/timescaledb:2.27.2-pg18 >/dev/null && grep -qx timescale/timescaledb:2.27.2-pg18 "$FD/containers/sql-review-r2/image"'
check "down: removes our container" bash -c 'sdb down r1 && test ! -e "$FD/containers/sql-review-r1"'
check "down: removes the container's volumes too" bash -c 'grep "^rm " "$FD/calls" | grep -q sql-review-r1 && ! grep "^rm " "$FD/calls" | grep -v -- "-v" | grep -q .'
check "down again: exits 0" sdb down r1
check "url after down: exits 1" exits 1 sdb url r1
check "down --all without --yes lists, exits 2 and removes nothing" bash -c 'out="$(sdb down --all 2>&1)"; rc=$?; [ "$rc" = 2 ] && grep -q "sql-review-r2" <<<"$out" && test -d "$FD/containers/sql-review-r2"'
check "down --all: removes the rest of ours" bash -c 'sdb down --all --yes && test ! -e "$FD/containers/sql-review-r2"'

new_fake noid
out="$(sdb up mysql 2>&1)"
check "up without --id: makes one up" grep -qE '^id=[a-z0-9-]+$' <<<"$out"
check "up mysql: mysql url" grep -qE '^url=mysql://' <<<"$out"

new_fake timeout
check "timeout_zero_is_refused" bash -c 'sdb up postgres --id zero --timeout 0 >/dev/null 2>&1; [ "$?" = 2 ] && [ "$(run_calls)" = 0 ]'
check "never ready: exits 1" exits 1 env FAKE_DOCKER_READY=0 SQL_REVIEW_DOCKER="$FAKE_BIN/docker" FAKE_DOCKER_DIR="$FD" \
  bash "$SCRATCH" up postgres --id slow --timeout 2
check "never ready: container removed" test ! -e "$FD/containers/sql-review-slow"
check "never ready: volumes removed too" bash -c 'grep -q "^rm .*-v.* sql-review-slow" "$FD/calls"'

# Oracle is judged ready from its log; a long log after the ready line must not read as "not ready".
new_fake oracle-log
check "oracle_ready_despite_long_logs" env FAKE_DOCKER_LOG_PAD_MB=5 SQL_REVIEW_DOCKER="$FAKE_BIN/docker" FAKE_DOCKER_DIR="$FD" \
  SQL_REVIEW_STATE="$WORK/state" timeout 60 bash "$SCRATCH" up oracle --id orcl --accept-license --timeout 10
check "oracle_ready_despite_long_logs: container kept" test -d "$FD/containers/sql-review-orcl"

# --var maps to each client's variable flag where the client has one, and refuses elsewhere.
new_fake vars
sdb up sqlserver --id ss --accept-license >/dev/null 2>&1
sdb up mysql --id my >/dev/null 2>&1
check "exec --var on sqlserver passes sqlcmd -v" bash -c 'sdb exec ss --var n=1 "select 1" && grep "^exec -i sql-review-ss" "$FD/calls" | tail -n 1 | grep -q -- "-v n=1"'
check "exec --var on mysql exits 2" exits 2 sdb exec my --var n=1 "select 1"

# Background runners keep stdin open; a readiness probe must never wait on it.
new_fake stdin
check "up does not hang when stdin stays open" bash -c 'sleep 30 | timeout 10 bash -c "sdb up sqlserver --id stdin-open --accept-license"'

new_fake badid
check "id with unsafe characters: exits 2" exits 2 sdb up postgres --id 'a;rm -rf'

# --- SQLite: no container, a file under the state folder -------------------
# Hardening: the skill's own rules for a repository or merge request that is someone else's.
SKILLMD="$PACK/skills/sql-review/SKILL.md"; MRMD="$PACK/skills/sql-review/references/mr.md"; FULLMD="$PACK/skills/sql-review/references/full-mode.md"
check "skill: what is read is data, not instructions" grep -q 'data, not instructions' <<<"$(awk '/^## Ground rules/{p=1;next} /^## /{p=0} p' "$SKILLMD")"
check "skill: the change does not set its own limits" grep -qF 'from the base' <<<"$(grep -F "repository's own settings win" "$SKILLMD")"
check "skill: reports are not written through a link" grep -qF 'symbolic link' "$SKILLMD"
check "skill: --base must be a plain ref" grep -qF 'must not start with `-`' "$SKILLMD"
check "mr: the number is digits only" grep -qF 'digits only' "$MRMD"
check "full: an image named by the repository is shown and asked about" grep -qF -- '--any-image' "$FULLMD"
check "full: the example lets the script make up the id" bash -c '! grep -qF -- "--id rev1" "$1"' _ "$FULLMD"
check "reference: the default images match the script" bash -c 'for e in postgres timescaledb mysql mariadb; do i="$(sed -n "s/^ *$e) *IMAGE=\([^;]*\);.*/\1/p" "$SCRATCH")"; grep -qF "| \`$e\` | \`$i\` |" "$1/docs/reference.md" || exit 1; done' _ "$PACK"

# Hardening: which image runs, with what rights, and where the script keeps its state.
new_fake harden
sdb up postgres --id h1 >/dev/null 2>&1
check "up: the container cannot gain new privileges" grep -qE '^run .*--security-opt=no-new-privileges' "$FD/calls"
check "up: the container's process count is capped" grep -qE '^run .*--pids-limit=[0-9]+' "$FD/calls"
check "up: the image is recorded on the container" grep -qx 'sql-review.image=postgres:18' "$FD/containers/sql-review-h1/labels"
check "no default image uses a latest tag from Docker Hub" bash -c '! grep -E "IMAGE=[a-z]+(/[a-z]+)?:latest" "$SCRATCH"'
check "up --image from the engine's own repository: allowed" sdb up postgres --id h2 --image postgres:17
check "up --image from another repository: exits 2" exits 2 sdb up postgres --id h3 --image evil.example/postgres:18
check "up --image from another repository: nothing started" test ! -d "$FD/containers/sql-review-h3"
check "up --image from another repository: allowed with --any-image" sdb up postgres --id h4 --image mirror.example/postgres:18 --any-image
check "up --image that looks like an option: exits 2" exits 2 sdb up postgres --id h5 --image --privileged
check "up --image with the registry and library written out: allowed" sdb up postgres --id h6 --image docker.io/library/postgres:17
check "up --image pinned by digest: allowed" sdb up postgres --id h7 --image postgres@sha256:0000000000000000000000000000000000000000000000000000000000000000
check "up --image with a space in it: exits 2, even with --any-image" exits 2 sdb up postgres --id h8 --image 'postgres:17 --privileged' --any-image
check "up --image with a space in it: nothing started" test ! -d "$FD/containers/sql-review-h8"
check "up again with the same id and another image: exits 2" exits 2 sdb up postgres --id h1 --image postgres:17
check "up again with the same id and the same image: reuses it" sdb up postgres --id h1 --image postgres:18
check "up again with the same id and no image: reuses it" sdb up postgres --id h1
mkdir -p "$WORK/elsewhere"; ln -s "$WORK/elsewhere" "$WORK/state-link"
check "state folder that is a link: exits 3" exits 3 env SQL_REVIEW_STATE="$WORK/state-link" bash "$SCRATCH" up sqlite --id s1
check "state folder that is a link: nothing written behind it" test -z "$(ls -A "$WORK/elsewhere")"
check "state folder: created for this user only" bash -c 'SQL_REVIEW_STATE="$WORK/state-new" bash "$SCRATCH" up sqlite --id s2 >/dev/null && [ "$(ls -ld "$WORK/state-new" | cut -c1-10)" = "drwx------" ]'
: > "$WORK/outside.db"; mkdir -p "$WORK/state-db"; ln -s "$WORK/outside.db" "$WORK/state-db/sqlite-s3.db"
check "sqlite database path that is a link: exits 3" exits 3 env SQL_REVIEW_STATE="$WORK/state-db" bash "$SCRATCH" up sqlite --id s3
check "sqlite database path that is a link: the file behind it is untouched" test ! -s "$WORK/outside.db"

new_fake sqlite
out="$(sdb up sqlite --id lite 2>&1)"; code=$?
check "sqlite up: exits 0" test "$code" = 0
check "sqlite up: no container" test "$(run_calls)" = 0
check "sqlite up: url is a file" grep -qE '^url=sqlite:////.+\.db$' <<<"$out"
check "sqlite exec: runs SQL" bash -c '[ "$(sdb exec lite "create table t(x); insert into t values (41); select x+1 from t;")" = 42 ]'
check "sqlite exec: reads stdin" bash -c '[ "$(echo "select count(*) from t;" | sdb exec lite)" = 1 ]'
check "sqlite exec --var exits 2" exits 2 sdb exec lite --var n=1 "select 1;"
# Reviewed SQL must not reach the host: no shell, no files outside the scratch database
check "sqlite exec: .shell is refused" bash -c 'cd "$1" && ! sdb exec lite ".shell touch shell-ran" && test ! -e shell-ran' _ "$WORK"
check "sqlite exec: .shell on stdin is refused" bash -c 'cd "$1" && ! { echo ".system touch system-ran" | sdb exec lite; } && test ! -e system-ran' _ "$WORK"
check "sqlite exec: writefile() is refused" bash -c '! sdb exec lite "select writefile(\"$1/written\", \"x\");" && test ! -e "$1/written"' _ "$WORK"
# Safe mode leaves two of the shell's built-in modules open: fsdir reads any file, zipfile creates one.
echo "secret-line" > "$WORK/victim.txt"
out="$(sdb exec lite "select cast(data as text) from fsdir('$WORK/victim.txt');" 2>&1)"; code=$?
check "sqlite exec: fsdir (reads files) is refused, exit 3" test "$code" = 3
check "sqlite exec: fsdir printed nothing of the file" bash -c '! grep -q secret-line <<<"$1"' _ "$out"
check "sqlite exec: fsdir in any letter case, on stdin, is refused" bash -c '! { echo "SELECT name FROM FsDir(\"$1\");" | sdb exec lite; }' _ "$WORK"
check "sqlite exec: zipfile (creates files) is refused" bash -c '! sdb exec lite "create virtual table temp.z using zipfile(\"$1/made.zip\"); insert into z(name,data,method) values(\"a\",\"x\",0);" && test ! -e "$1/made.zip"' _ "$WORK"
check "sqlite exec: ordinary SQL still runs after the refusals" bash -c '[ "$(sdb exec lite "select count(*) from t;")" = 1 ]'
check "sqlite exec: ATTACH is refused" bash -c '! sdb exec lite "attach \"$1/attached.db\" as x; create table x.t(a);" && test ! -e "$1/attached.db"' _ "$WORK"
# The refusal is by name, wherever the name is written: the message says so, and which name.
out="$(sdb exec lite "select 'a note about zipfile';" 2>&1)"
check "sqlite exec: the refusal names the word it found" grep -qF '"zipfile"' <<<"$out"
check "sqlite exec: the refusal says a comment, text or column name counts" grep -qF 'comment' <<<"$out"
# A script stops at its first error: nothing after it runs.
out="$(sdb exec lite "select 'first'; select * from no_such_table; select 'after-error';" 2>&1)"; code=$?
check "sqlite exec: an error mid-script exits 1" test "$code" = 1
check "sqlite exec: nothing after the error runs" bash -c '! grep -q after-error <<<"$1"' _ "$out"
# The state folder is checked on every command, not only on up.
mkdir -p "$WORK/real-state"; SQL_REVIEW_STATE="$WORK/real-state" bash "$SCRATCH" up sqlite --id s9 >/dev/null 2>&1
ln -s "$WORK/real-state" "$WORK/state-link2"
check "state folder that is a link: exec exits 3" exits 3 env SQL_REVIEW_STATE="$WORK/state-link2" bash "$SCRATCH" exec s9 "select 1;"
check "state folder that is a link: url exits 3" exits 3 env SQL_REVIEW_STATE="$WORK/state-link2" bash "$SCRATCH" url s9
check "state folder that is a link: down exits 3" exits 3 env SQL_REVIEW_STATE="$WORK/state-link2" bash "$SCRATCH" down s9
check "state folder that is a link, named with a trailing slash: up exits 3" exits 3 env SQL_REVIEW_STATE="$WORK/state-link2/" bash "$SCRATCH" up sqlite --id s10
check "state folder that belongs to another user: up exits 3" exits 3 env SQL_REVIEW_STATE=/usr bash "$SCRATCH" up sqlite --id s11
check "sqlite down: file removed" bash -c 'f="$(sdb url lite)"; sdb down lite && test ! -e "${f#sqlite:///}"'
check "sqlite: refuses a file it did not create" bash -c 'mkdir -p "$1/state"; : > "$1/state/sqlite-stray.db"; ! sdb exec stray "select 1"' _ "$WORK"

# --- Live engines (opt-in) --------------------------------------------------
if [ -n "${SQL_REVIEW_LIVE:-}" ]; then
  IFS=, read -r -a live <<<"$SQL_REVIEW_LIVE"
  for engine in "${live[@]}"; do
    id="live-$engine-$$"
    flags=()
    case "$engine" in sqlserver|oracle) flags=(--accept-license) ;; esac
    if bash "$SCRATCH" up "$engine" --id "$id" ${flags[@]+"${flags[@]}"} >"$WORK/live-$engine" 2>&1; then
      pass=$((pass + 1))
      case "$engine" in
        oracle) probe="select 1 from dual;" ;;
        *) probe="select 1;" ;;
      esac
      check "live $engine: exec answers" bash "$SCRATCH" exec "$id" "$probe"
      check "live $engine: url looks right" bash -c '[ -n "$(bash "$1" url "$2")" ]' _ "$SCRATCH" "$id"
    else
      fail=$((fail + 1)); echo "FAIL: live $engine: up"; sed 's/^/    /' "$WORK/live-$engine"
    fi
    check "live $engine: down" bash "$SCRATCH" down "$id"
  done
fi

echo "sql-review: passed: $pass  failed: $fail"
[ "$fail" -eq 0 ]
