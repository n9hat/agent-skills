#!/usr/bin/env bash
# Tests for the hub's installers (install.sh, install.js), using small fixture packs.
# Usage: tests/installer.sh        (needs bash and node)
set -u

command -v node >/dev/null 2>&1 || { echo "tests/installer.sh needs node; install it and run again." >&2; exit 2; }

HUB="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

pass=0
fail=0
check() {
  local desc="$1"; shift
  if "$@" >/dev/null 2>&1; then pass=$((pass + 1)); else fail=$((fail + 1)); echo "FAIL: $desc"; fi
}

run_installer() {
  local kind="$1" cwd="$2"; shift 2
  case "$kind" in
    sh) (cd "$cwd" && bash "$HUB/install.sh" "$@") ;;
    js) (cd "$cwd" && node "$HUB/install.js" "$@") ;;
  esac
}

fails() { ! "$@"; }

new_target() {
  local t="$WORK/targets/$1"
  mkdir -p "$t"
  echo "$t"
}

skill() {
  mkdir -p "$1"
  printf -- '---\nname: %s\ndescription: test skill\n---\n' "${1##*/}" > "$1/SKILL.md"
}

# --- Fixture packs -----------------------------------------------------------
EXTRA="$WORK/extra"
skill "$EXTRA/demo/skills/demo-skill"
mkdir -p "$EXTRA/demo/skills/not-a-skill"
skill "$EXTRA/extras/skills/extras-skill"
printf '%s\n' 'shift; echo "$@" > "$1/extras-sh"' > "$EXTRA/extras/install.sh"
printf '%s\n' 'const a = process.argv.slice(2); require("fs").writeFileSync(a[1] + "/extras-js", a.join(" ") + "\n");' > "$EXTRA/extras/install.js"

ONE_SIDED="$WORK/one-sided"
skill "$ONE_SIDED/sh-only/skills/sh-only-skill"
echo 'true' > "$ONE_SIDED/sh-only/install.sh"
skill "$ONE_SIDED/js-only/skills/js-only-skill"
echo '' > "$ONE_SIDED/js-only/install.js"

CLASH="$WORK/clash"
skill "$CLASH/bridge/skills/fake-bridge"

for kind in sh js; do
  # --list
  out="$(run_installer "$kind" "$WORK" --list)"
  check "$kind --list: shows bridge" grep -q "^bridge	$HUB/packs/bridge$" <<<"$out"
  out="$(run_installer "$kind" "$WORK" --packs-dir "$EXTRA" --list)"
  check "$kind --list: shows packs from --packs-dir" grep -q '^demo	' <<<"$out"
  out="$(run_installer "$kind" "$WORK" --packs-dir "$CLASH" --list)"
  check "$kind --list: built-in pack wins a name clash" grep -q "^bridge	$HUB/packs/bridge$" <<<"$out"

  # One pack without its own installer
  t="$(new_target "$kind-demo")"
  check "$kind demo: installer exits 0" run_installer "$kind" "$t" --packs-dir "$EXTRA" demo
  for dir in .agents/skills .claude/skills; do
    check "$kind demo: $dir/demo-skill matches source" diff -r "$EXTRA/demo/skills/demo-skill" "$t/$dir/demo-skill"
  done
  check "$kind demo: folder without SKILL.md skipped" test ! -e "$t/.claude/skills/not-a-skill"
  check "$kind demo: no extras written" test ! -e "$t/AGENTS.md"

  # Several packs; the pack's own installer gets --target and --no-hook
  t="$(new_target "$kind-several")"
  check "$kind several: installer exits 0" run_installer "$kind" "$t" --packs-dir "$EXTRA" --no-hook demo extras
  check "$kind several: first pack installed" test -f "$t/.claude/skills/demo-skill/SKILL.md"
  check "$kind several: second pack installed" test -f "$t/.claude/skills/extras-skill/SKILL.md"
  check "$kind several: pack installer got --no-hook" grep -q -- '--no-hook' "$t/extras-$kind"

  # --all
  t="$(new_target "$kind-all")"
  check "$kind --all: installer exits 0" run_installer "$kind" "$t" --packs-dir "$EXTRA" --all --no-hook
  check "$kind --all: built-in pack installed" test -f "$t/.claude/skills/bridge-takeover/SKILL.md"
  check "$kind --all: extra pack installed" test -f "$t/.claude/skills/demo-skill/SKILL.md"

  # --target from another directory
  t="$(new_target "$kind-target")"
  mkdir -p "$WORK/cwd-$kind"
  check "$kind --target: installer exits 0" run_installer "$kind" "$WORK/cwd-$kind" --packs-dir "$EXTRA" --target "$t" extras
  check "$kind --target: skills land in target" test -f "$t/.agents/skills/extras-skill/SKILL.md"
  check "$kind --target: pack installer got the target" test -f "$t/extras-$kind"
  check "$kind --target: nothing written to cwd" test -z "$(ls -A "$WORK/cwd-$kind")"

  # Errors
  t="$(new_target "$kind-errors")"
  check "$kind no pack named: exits nonzero" fails run_installer "$kind" "$t"
  check "$kind unknown pack: exits nonzero" fails run_installer "$kind" "$t" --packs-dir "$EXTRA" demo nope
  check "$kind unknown pack: nothing installed" test -z "$(ls -A "$t")"
  check "$kind bad option: exits nonzero" fails run_installer "$kind" "$t" --bogus bridge
  check "$kind missing --packs-dir: exits nonzero" fails run_installer "$kind" "$t" --packs-dir "$WORK/nope" --list
done

# A pack installer for only one shell is run by that installer and refused by the other.
t="$(new_target sh-one-sided)"
check "sh: runs a bash-only pack" run_installer sh "$t" --packs-dir "$ONE_SIDED" sh-only
check "sh: refuses a Node-only pack" fails run_installer sh "$t" --packs-dir "$ONE_SIDED" js-only
check "sh: refused pack not copied" test ! -e "$t/.claude/skills/js-only-skill"
t="$(new_target js-one-sided)"
check "js: runs a Node-only pack" run_installer js "$t" --packs-dir "$ONE_SIDED" js-only
check "js: refuses a bash-only pack" fails run_installer js "$t" --packs-dir "$ONE_SIDED" sh-only
check "js: refused pack not copied" test ! -e "$t/.claude/skills/sh-only-skill"

# A project may be someone else's clone: a symlink where the installer writes must never be
# followed, or the write lands outside the project. Refused before anything is written.
for kind in sh js; do
  t="$(new_target "$kind-link-dir")"; mkdir -p "$WORK/outside-$kind-dir"
  ln -s "$WORK/outside-$kind-dir" "$t/.claude"
  check "$kind: a symlinked .claude is refused" fails run_installer "$kind" "$t" --packs-dir "$EXTRA" demo
  check "$kind: nothing written through the .claude link" test -z "$(ls -A "$WORK/outside-$kind-dir")"
  check "$kind: nothing written beside the refused link" test ! -e "$t/.agents"

  t="$(new_target "$kind-link-skills")"; mkdir -p "$t/.agents" "$WORK/outside-$kind-skills"
  ln -s "$WORK/outside-$kind-skills" "$t/.agents/skills"
  check "$kind: a symlinked skills folder is refused" fails run_installer "$kind" "$t" --packs-dir "$EXTRA" demo
  check "$kind: nothing written through the skills link" test -z "$(ls -A "$WORK/outside-$kind-skills")"

  t="$(new_target "$kind-link-file")"; mkdir -p "$t/.claude/skills/demo-skill"
  echo keep > "$WORK/outside-$kind-file"
  ln -s "$WORK/outside-$kind-file" "$t/.claude/skills/demo-skill/SKILL.md"
  out="$(run_installer "$kind" "$t" --packs-dir "$EXTRA" demo 2>&1)"; code=$?
  check "$kind: a symlinked file in a skill folder is refused" test "$code" = 1
  check "$kind: the refusal names the link" grep -qF '.claude/skills/demo-skill/SKILL.md' <<<"$out"
  check "$kind: the file behind the link is untouched" test "$(cat "$WORK/outside-$kind-file")" = keep

  # Re-installing says what it replaced, and what it found that the pack does not ship
  t="$(new_target "$kind-reinstall")"
  run_installer "$kind" "$t" --packs-dir "$EXTRA" demo >/dev/null 2>&1
  echo "local edit" >> "$t/.claude/skills/demo-skill/SKILL.md"; echo mine > "$t/.claude/skills/demo-skill/notes.txt"
  out="$(run_installer "$kind" "$t" --packs-dir "$EXTRA" demo 2>&1)"
  check "$kind reinstall: says a file that differed was replaced" grep -qE '\.claude/skills/demo-skill: replaced 1 file that differed from the pack' <<<"$out"
  check "$kind reinstall: names a file the pack does not ship" grep -qF 'notes.txt' <<<"$out"
  check "$kind reinstall: that file is left in place" test -f "$t/.claude/skills/demo-skill/notes.txt"
  check "$kind reinstall: an unchanged folder gets no note" fails grep -qF '.agents/skills/demo-skill: replaced' <<<"$out"

  # Files the pack does not ship are named one by one, and a name cannot put an escape code or a
  # line break into the installer's output.
  t="$(new_target "$kind-extras")"
  run_installer "$kind" "$t" --packs-dir "$EXTRA" demo >/dev/null 2>&1
  d="$t/.claude/skills/demo-skill"; mkdir -p "$d/extra/deep"
  echo a > "$d/extra/deep/a.txt"; echo b > "$d/we: ird.txt"; echo c > "$d/$(printf 'x\033[2Jevil')"
  out="$(run_installer "$kind" "$t" --packs-dir "$EXTRA" demo 2>&1)"
  check "$kind reinstall: a file in an extra folder is named with its folder" grep -qF 'extra/deep/a.txt' <<<"$out"
  check "$kind reinstall: a name with a colon is named whole" grep -qF 'we: ird.txt' <<<"$out"
  check "$kind reinstall: no escape code from a file name reaches the output" fails grep -q "$(printf '\033')" <<<"$out"
  grep -F 'left in place' <<<"$out" > "$WORK/extras-note-$kind"
  ln -s "$WORK/outside-$kind-file" "$d/$(printf 'link\033[2J')"
  out="$(run_installer "$kind" "$t" --packs-dir "$EXTRA" demo 2>&1)"
  check "$kind: a refused link's name puts no escape code into the output" fails grep -q "$(printf '\033')" <<<"$out"
done
check "reinstall: both installers name the same files in the same words" cmp -s "$WORK/extras-note-sh" "$WORK/extras-note-js"
check "reinstall: and that note is not empty" test -s "$WORK/extras-note-sh"

# Every pack carries the same three documents: a README, a one-page cheat sheet that is installed
# with a skill, and a diagram the README shows (in docs/, which is not installed).
for pack in "$HUB"/packs/*/; do
  name="$(basename "$pack")"
  cheat="$(find "$pack/skills" -maxdepth 2 -name CHEATSHEET.md | head -n 1)"
  check "$name: has a README" test -f "$pack/README.md"
  check "$name: has one cheat sheet, in a skill folder" test "$(find "$pack/skills" -maxdepth 2 -name CHEATSHEET.md | wc -l)" -eq 1
  check "$name: the cheat sheet fits on one page (at most 50 lines)" test "$(wc -l < "$cheat")" -le 50
  check "$name: the README links the cheat sheet" grep -qF "(${cheat#"$pack"/})" "$pack/README.md"
  check "$name: has its diagram" test -s "$pack/docs/$name-flow.svg"
  check "$name: the README shows the diagram" grep -qF "docs/$name-flow.svg" "$pack/README.md"
  check "$name: the diagram has a title and a description for screen readers" bash -c 'grep -q "<title" "$1" && grep -q "<desc" "$1"' _ "$pack/docs/$name-flow.svg"
  check "$name: the diagram stands still for people who ask for less motion" grep -qF 'prefers-reduced-motion' "$pack/docs/$name-flow.svg"
  # The README holds what a user needs; the detail lives in docs/reference.md beside the diagram.
  check "$name: the README is short (at most 160 lines)" test "$(wc -l < "$pack/README.md")" -le 160
  check "$name: the README says what it installs and uses" grep -qx '## What it installs and uses' "$pack/README.md"
  check "$name: the README has one table of what runs, what it can change and its network use" \
    grep -qxF '| Script or hook | What it does | Can change | Network |' "$pack/README.md"
  check "$name: that table names every script the pack ships" bash -c '
    for s in "$1"/skills/*/scripts/*.*; do grep -qE "^\| .*\`[^\`]*$(basename "$s")\`" "$1/README.md" || { echo "not in the table: $s"; exit 1; }; done' _ "${pack%/}"
  check "$name: has a reference document" test -s "$pack/docs/reference.md"
  check "$name: the README links the reference document" grep -qF '(docs/reference.md' "$pack/README.md"
  check "$name: the README carries no pack layout or self-test, and at most three FAQ questions" bash -c '
    ! grep -qE "^## (Pack layout|Self-test|Works alongside|What this is not)" "$1" && test "$(awk "/^## /{p = (\$0 == \"## FAQ\")} p && /^### /" "$1" | wc -l)" -le 3' _ "$pack/README.md"
  check "$name: every slash command the cheat sheet names is a skill of the pack" bash -c '
    for c in $(grep -oE "\`/[a-z][a-z-]+" "$1" | tr -d "\`/" | sort -u); do [ -f "$2/skills/$c/SKILL.md" ] || { echo "no skill $c"; exit 1; }; done' _ "$cheat" "$pack"
done

# The release the documents name is the newest one in the changelog, and every pack is in it.
latest="$(grep -m1 -oE '^## [0-9]+\.[0-9]+\.[0-9]+' "$HUB/CHANGELOG.md" | cut -c4-)"
check "the changelog's newest section is a release" test -n "$latest"
check "nothing waits under an Unreleased heading at a release" fails grep -qx '## Unreleased' "$HUB/CHANGELOG.md"
check "README.md: the clone line pins a release" grep -q -- '--branch v' "$HUB/README.md"
for doc in "$HUB/README.md" "$HUB"/packs/*/README.md "$HUB"/packs/*/docs/reference.md; do
  check "${doc#"$HUB"/}: no clone line pins an older release" bash -c '
    ! grep -oE -- "--branch v[0-9.]+[0-9]" "$1" | grep -vqx -- "--branch v$2"' _ "$doc" "$latest"
done
check "the root README is short (at most 100 lines)" test "$(wc -l < "$HUB/README.md")" -le 100
check "contributor notes live in CONTRIBUTING.md, and the README links them" bash -c '
  grep -q "^## Adding a pack" "$1/CONTRIBUTING.md" && grep -qF "(CONTRIBUTING.md)" "$1/README.md" && ! grep -qE "^## (Adding a pack|Repository layout)" "$1/README.md"' _ "$HUB"
check "llms.txt names the newest release" grep -qF "Current release: v$latest." "$HUB/llms.txt"
check "no pack is marked unreleased" bash -c '! grep -qi "unreleased" "$1" "$2"' _ "$HUB/README.md" "$HUB/llms.txt"
for pack in "$HUB"/packs/*/; do
  check "llms.txt describes the $(basename "$pack") pack" grep -qF "\`$(basename "$pack")\` pack" "$HUB/llms.txt"
done
check "README says what works from a personal (home) install" grep -qF '~/.claude/skills/' "$HUB/README.md"

# The public documents stay simple: no measurements, no test counts, no list of where things were
# run or with which versions. One plain line says where it runs.
simple_docs=("$HUB/README.md" "$HUB/CONTRIBUTING.md" "$HUB/llms.txt" "$HUB"/packs/*/README.md "$HUB"/packs/*/docs/reference.md "$HUB"/packs/*/skills/*/CHEATSHEET.md "$HUB"/packs/*/skills/*/SKILL.md)
check "documents: no 'Tested so far' section or 'Tested' column" bash -c '! grep -lE "Tested so far|\| Tested \|" "$@"' _ "${simple_docs[@]}"
check "documents: no measured figures" bash -c '! grep -liE "in trials|as measured|measured so far|measured:|[0-9],[0-9]{3} tokens|[0-9]k tokens|[0-9] ?min and|sample project|in a real session|(jscpd|knip|vulture) [0-9]" "$@"' _ "${simple_docs[@]}"
for doc in "$HUB/README.md" "$HUB"/packs/*/README.md; do
  check "${doc#"$HUB"/}: one plain line says where it runs" grep -qF 'Runs on Linux, macOS and WSL.' "$doc"
  check "${doc#"$HUB"/}: says other tools follow their documentation" grep -qF 'support for other tools follows their documentation' "$doc"
done

echo "installer: passed: $pass  failed: $fail"
[ "$fail" -eq 0 ]
