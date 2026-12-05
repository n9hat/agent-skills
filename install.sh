#!/usr/bin/env bash
# Install skill packs into a project.
# Usage: install.sh [options] PACK...   |   install.sh --all   |   install.sh --list
#   PACK             name of a pack in packs/ or in a --packs-dir
#   --all            install every pack found
#   --list           list the packs found, then exit
#   --packs-dir DIR  also look for packs in DIR (repeatable), e.g. a private repo
#   --target DIR     project to install into (default: current directory)
#   --no-hook        skip startup hooks (passed on to each pack's own installer)
set -euo pipefail

HUB="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PACK_DIRS=("$HUB/packs")
SKILL_DIRS=(.agents/skills .claude/skills)

TARGET="$PWD"
ALL=0
LIST=0
PACKS=()
PASS=()

while [ $# -gt 0 ]; do
  case "$1" in
    --packs-dir)
      [ -d "${2:-}" ] || { echo "--packs-dir needs an existing directory" >&2; exit 2; }
      PACK_DIRS+=("$(cd "$2" && pwd)"); shift 2 ;;
    --target) TARGET="${2:?--target needs a directory}"; shift 2 ;;
    --no-hook) PASS+=(--no-hook); shift ;;
    --all) ALL=1; shift ;;
    --list) LIST=1; shift ;;
    -h|--help) sed -n '2,9p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    -*) echo "Unknown option: $1 (see --help)" >&2; exit 2 ;;
    *) PACKS+=("$1"); shift ;;
  esac
done

# Print "name<TAB>dir" for every pack; the first directory wins on a name clash.
find_packs() {
  local seen=" " dir pack name
  for dir in "${PACK_DIRS[@]}"; do
    for pack in "$dir"/*/; do
      [ -d "$pack/skills" ] || continue
      pack="${pack%/}"; name="${pack##*/}"
      case "$seen" in *" $name "*) continue ;; esac
      seen="$seen$name "
      printf '%s\t%s\n' "$name" "$pack"
    done
  done
}

if [ "$LIST" -eq 1 ]; then find_packs; exit 0; fi

if [ "$ALL" -eq 1 ]; then
  PACKS=()
  while IFS=$'\t' read -r name _; do PACKS+=("$name"); done < <(find_packs)
fi
[ "${#PACKS[@]}" -gt 0 ] || { echo "Name at least one pack, or use --all (see --list)" >&2; exit 2; }

[ -d "$TARGET" ] || { echo "Target is not a directory: $TARGET" >&2; exit 2; }
TARGET="$(cd "$TARGET" && pwd)"

pack_dir() {
  find_packs | awk -F'\t' -v n="$1" '$1 == n { print $2; exit }'
}

# The target may be someone else's clone. A symbolic link where the installer writes would send
# the write outside the project, so every such link is listed before anything is written.
links_in_the_way() {
  local dir part path name pack skill dest
  for dir in "${SKILL_DIRS[@]}"; do
    path=""
    for part in ${dir//\// }; do
      path="${path:+$path/}$part"
      [ ! -L "$TARGET/$path" ] || echo "$path"
    done
    for name in "${PACKS[@]}"; do
      pack="$(pack_dir "$name")"
      for skill in "$pack"/skills/*/; do
        skill="${skill%/}"
        [ -f "$skill/SKILL.md" ] || continue
        dest="$dir/${skill##*/}"
        if [ -L "$TARGET/$dest" ]; then echo "$dest"; continue; fi
        [ -d "$TARGET/$dest" ] || continue
        (cd "$TARGET" && find "$dest" -type l)
      done
    done
  done | sort -u
}

# A file name from the target goes into the installer's output: every byte outside printable
# ASCII is shown as "?", so a name cannot put an escape code or a line break there.
shown() { printf '%s' "$1" | LC_ALL=C tr -c '\40-\176' '?'; }

# What a re-install is about to replace, and what it finds that the pack does not ship. A file
# differs after a local edit and also after a pack upgrade; the installer cannot tell which.
replaced_note() {
  local source="$1" destination="$2" changed=0 extra="" f
  [ -d "$destination" ] || return 0
  while IFS= read -r -d '' f; do
    f="${f#./}"
    if [ -e "$source/$f" ] && [ ! -d "$source/$f" ]; then
      cmp -s "$source/$f" "$destination/$f" || changed=$((changed + 1))
    else
      extra="${extra:+$extra, }$(shown "$f")"
    fi
  done < <(cd "$destination" && find . ! -type d -print0 | LC_ALL=C sort -z)
  local parts=""
  if [ "$changed" -eq 1 ]; then parts="replaced 1 file that differed from the pack (local edits, if any, are gone; see git diff)"
  elif [ "$changed" -gt 1 ]; then parts="replaced $changed files that differed from the pack (local edits, if any, are gone; see git diff)"; fi
  [ -z "$extra" ] || parts="${parts:+$parts; }not in the pack, left in place: $extra"
  printf '%s' "$parts"
}

install_pack() {
  local name="$1" pack skill dir
  pack="$(pack_dir "$name")"
  [ -n "$pack" ] || { echo "Unknown pack: $name (see --list)" >&2; exit 2; }
  if [ -f "$pack/install.js" ] && [ ! -f "$pack/install.sh" ]; then
    echo "Pack $name has only a Node installer; run install.js instead." >&2; exit 1
  fi
  local note
  for skill in "$pack"/skills/*/; do
    skill="${skill%/}"
    [ -f "$skill/SKILL.md" ] || continue
    for dir in "${SKILL_DIRS[@]}"; do
      note="$(replaced_note "$skill" "$TARGET/$dir/${skill##*/}")"
      mkdir -p "$TARGET/$dir/${skill##*/}"
      cp -R "$skill/." "$TARGET/$dir/${skill##*/}/"
      echo "Installed $dir/${skill##*/}"
      [ -z "$note" ] || echo "$dir/${skill##*/}: $note"
    done
  done
  if [ -f "$pack/install.sh" ]; then
    bash "$pack/install.sh" --target "$TARGET" ${PASS[@]+"${PASS[@]}"}
  fi
}

for name in "${PACKS[@]}"; do
  [ -n "$(pack_dir "$name")" ] || { echo "Unknown pack: $name (see --list)" >&2; exit 2; }
done
LINKS="$(links_in_the_way)"
if [ -n "$LINKS" ]; then
  echo "Refusing to install: these are symbolic links, and writing through them could change files outside the project:" >&2
  printf '%s\n' "$LINKS" | LC_ALL=C tr -c '\12\40-\176' '?' | sed 's/^/  /' >&2
  echo "Replace them with real files or folders and run again. Nothing was written." >&2
  exit 1
fi
for name in "${PACKS[@]}"; do install_pack "$name"; done
echo "Done. Commit the new files so everyone who clones the project gets these skills."
