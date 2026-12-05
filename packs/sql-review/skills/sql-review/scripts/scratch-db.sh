#!/usr/bin/env bash
# Start, use and remove a throwaway database for a review. It only ever acts on
# databases it started itself: containers named sql-review-<id> that carry its label,
# and SQLite files it created. Anything else is refused.
#
# Usage: scratch-db.sh up ENGINE [--id ID] [--image IMAGE [--any-image]] [--accept-license] [--timeout SECONDS]
#        scratch-db.sh url ID               (the full URL; `up` prints it with the password masked)
#        scratch-db.sh exec ID [--var NAME=VALUE]... [--timeout SECONDS] [SQL]   (SQL from stdin when
#                                           not given; --var: psql -v / sqlcmd -v, postgres, timescaledb,
#                                           sqlserver; --timeout: give up, and on postgres cancel the query)
#        scratch-db.sh down ID | down --all --yes   (--all removes every database this script started,
#                                           including other sessions'; without --yes it only lists them)
#        scratch-db.sh engines
#   ENGINE            postgres, timescaledb, mysql, mariadb, sqlserver, oracle or sqlite
#   --id ID           name for this database (lowercase letters, digits, dashes); made up if left out
#   --image IMAGE     container image to use, e.g. the one the project pins (default per engine);
#                     from the engine's own repository, or any other with --any-image (your choice:
#                     an image is code that runs on this machine)
#   --accept-license  needed for sqlserver and oracle: you accept that image's licence
#   --timeout SECONDS up: how long to wait for the database to accept connections;
#                     exec: how long the SQL may run (needs the `timeout` command)
# Exit codes: 0 done, 1 failed (start, pull, not ready in time, unknown id; exec: the SQL failed,
#             with the client's exit code in the message, or timed out),
#             2 usage or missing prerequisite, 3 refused (not a database this script started, a
#             state folder it will not use, or SQL it will not run on SQLite)
set -euo pipefail

DOCKER="${SQL_REVIEW_DOCKER:-docker}"
STATE="${SQL_REVIEW_STATE:-${TMPDIR:-/tmp}/sql-review}"
# Without a trailing slash: "folder/" would not be seen as the link it may be.
while [ "${#STATE}" -gt 1 ] && [ "${STATE%/}" != "$STATE" ]; do STATE="${STATE%/}"; done
PREFIX=sql-review-
MANAGED=sql-review.managed
ENGINES="postgres timescaledb mysql mariadb sqlserver oracle sqlite"

die() { local code="$1"; shift; echo "scratch-db: $*" >&2; exit "$code"; }
usage() { awk 'NR == 1 { next } /^#/ { sub(/^# ?/, ""); print; next } { exit }' "$0"; }

# Per-engine settings: image, container port, seconds to wait, and the licence the
# person must accept (empty when none). Adding an engine means adding a branch here,
# one in engine_env, url_for, probe and sql_client, and a note in references/engines/.
engine_conf() {
  LICENSE=""
  # REPOS: the image repositories --image may name for this engine without --any-image.
  case "$1" in
    postgres)    IMAGE=postgres:18; PORT=5432; WAIT=120; REPOS="postgres timescale/timescaledb" ;;
    timescaledb) IMAGE=timescale/timescaledb:2.32.2-pg17; PORT=5432; WAIT=120; REPOS="timescale/timescaledb" ;;
    mysql)       IMAGE=mysql:8.4; PORT=3306; WAIT=180; REPOS="mysql" ;;
    mariadb)     IMAGE=mariadb:11.4; PORT=3306; WAIT=180; REPOS="mariadb" ;;
    sqlserver)   IMAGE=mcr.microsoft.com/mssql/server:2022-latest; PORT=1433; WAIT=240; REPOS="mcr.microsoft.com/mssql/server"
                 LICENSE="the Microsoft SQL Server licence terms for the Developer edition" ;;
    oracle)      IMAGE=container-registry.oracle.com/database/free:latest; PORT=1521; WAIT=900; REPOS="container-registry.oracle.com/database/free"
                 LICENSE="the Oracle Free Use Terms and Conditions for Oracle Database Free" ;;
    sqlite)      IMAGE=""; PORT=""; WAIT=0; REPOS="" ;;
    *) return 1 ;;
  esac
}

# The repository of an image name: without its tag or digest, and without Docker Hub's own prefixes.
image_repo() {
  local name="${1%%@*}" last
  last="${name##*/}"
  [ "$last" = "${last%%:*}" ] || name="${name%:*}"
  name="${name#docker.io/}"; echo "${name#library/}"
}

# A container image is code that runs on this machine with network access, and an image name can
# come from the repository under review (its compose file). So --image takes only the engine's
# own repositories; any other is the person's explicit choice (--any-image).
check_image() { # IMAGE ANY
  [[ "$1" =~ ^[A-Za-z0-9][A-Za-z0-9._/:@-]*$ ]] || die 2 "--image is not an image name: it must start with a letter or digit"
  [ "$2" -eq 1 ] && return 0
  local repo ok
  repo="$(image_repo "$1")"
  for ok in $REPOS; do [ "$repo" = "$ok" ] && return 0; done
  die 2 "--image $1 is not from this engine's own repository ($REPOS). If you chose that image yourself, add --any-image."
}

# The state folder holds SQLite scratch files. It is this user's alone, and never a link: in a
# shared /tmp another user could otherwise plant files or links in it.
state_dir() {
  state_checked
  mkdir -p -m 700 "$STATE"
  state_checked
}
# Every command that reads or removes SQLite scratch files checks the folder first, not only `up`.
state_checked() {
  [ ! -L "$STATE" ] || die 3 "$STATE is a symbolic link; refusing to use it as the state folder"
  [ ! -e "$STATE" ] || [ -O "$STATE" ] || die 3 "$STATE belongs to another user; refusing to use it (set SQL_REVIEW_STATE to a folder of your own)"
}

engine_env() { # ENGINE PASSWORD -> one -e argument per line
  local p="$2"
  case "$1" in
    postgres|timescaledb) printf '%s\n' POSTGRES_USER=review "POSTGRES_PASSWORD=$p" POSTGRES_DB=review ;;
    mysql)     printf '%s\n' "MYSQL_ROOT_PASSWORD=$p" MYSQL_DATABASE=review MYSQL_USER=review "MYSQL_PASSWORD=$p" ;;
    mariadb)   printf '%s\n' "MARIADB_ROOT_PASSWORD=$p" MARIADB_DATABASE=review MARIADB_USER=review "MARIADB_PASSWORD=$p" ;;
    sqlserver) printf '%s\n' ACCEPT_EULA=Y "MSSQL_SA_PASSWORD=$p" MSSQL_PID=Developer ;;
    oracle)    printf '%s\n' "ORACLE_PWD=$p" ;;
  esac
}

url_for() { # ENGINE PASSWORD HOSTPORT
  local e="$1" p="$2" hp="$3"
  case "$e" in
    postgres|timescaledb) echo "postgresql://review:$p@127.0.0.1:$hp/review" ;;
    mysql|mariadb)        echo "mysql://review:$p@127.0.0.1:$hp/review" ;;
    sqlserver)            echo "mssql://sa:$p@127.0.0.1:$hp/review" ;;
    oracle)               echo "oracle://system:$p@127.0.0.1:$hp/FREEPDB1" ;;
  esac
}

# SQL Server images have shipped sqlcmd in two places; use whichever this one has.
SQLCMD='for s in /opt/mssql-tools18/bin/sqlcmd /opt/mssql-tools/bin/sqlcmd; do [ -x "$s" ] && exec "$s" -C -b -S localhost -U sa -P "$MSSQL_SA_PASSWORD" "$@"; done; echo "sqlcmd not found in this image" >&2; exit 127'

# Succeeds once the database accepts connections over TCP (the official images first
# run a socket-only server while they initialise, which must not count as ready).
probe() { # ENGINE CONTAINER
  local c="$2"
  case "$1" in
    postgres|timescaledb) "$DOCKER" exec "$c" pg_isready -q -h 127.0.0.1 -U review -d review ;;
    mysql)     "$DOCKER" exec "$c" sh -c 'MYSQL_PWD="$MYSQL_PASSWORD" mysqladmin ping --silent -h 127.0.0.1 -ureview' ;;
    mariadb)   "$DOCKER" exec "$c" sh -c 'MYSQL_PWD="$MARIADB_PASSWORD" mariadb-admin ping --silent -h 127.0.0.1 -ureview' ;;
    sqlserver) "$DOCKER" exec "$c" bash -c "$SQLCMD" _ -Q "SELECT 1" ;;
    # No pipe into grep -q: under pipefail its early exit breaks the pipe, and a ready
    # database would read as not ready. Capture the log, then test it.
    oracle)    [[ "$("$DOCKER" logs "$c" 2>&1)" == *'DATABASE IS READY TO USE'* ]] ;;
  esac
} >/dev/null 2>&1

after_ready() { # ENGINE CONTAINER: one-time setup once the server answers
  case "$1" in
    sqlserver) "$DOCKER" exec "$2" bash -c "$SQLCMD" _ -Q "IF DB_ID('review') IS NULL CREATE DATABASE review" >/dev/null ;;
  esac
}

# `docker exec`, under `exec --timeout` when one was given (EXEC_TIMEOUT, set by cmd_exec).
dexec() {
  if [ -n "${EXEC_TIMEOUT:-}" ]; then timeout --foreground "$EXEC_TIMEOUT" "$DOCKER" exec "$@"; else "$DOCKER" exec "$@"; fi
}

sql_client() { # ENGINE CONTAINER [-v NAME=VALUE]..., SQL on stdin
  local e="$1" c="$2"
  shift 2 # the rest: client variable flags, already validated by cmd_exec
  # Postgres also gets a server-side statement timeout, so the query itself is cancelled
  # rather than left running after the client gives up. It is a second longer than the
  # client's, so the client always stops first and the result reads "timed out".
  local pgopt=()
  [ -n "${EXEC_TIMEOUT:-}" ] && pgopt=(-e "PGOPTIONS=-c statement_timeout=$((EXEC_TIMEOUT + 1))s")
  case "$e" in
    postgres|timescaledb) dexec -i ${pgopt[@]+"${pgopt[@]}"} "$c" psql -X -q -v ON_ERROR_STOP=1 -U review -d review "$@" ;;
    mysql)     dexec -i "$c" sh -c 'MYSQL_PWD="$MYSQL_PASSWORD" exec mysql -ureview review' ;;
    mariadb)   dexec -i "$c" sh -c 'MYSQL_PWD="$MARIADB_PASSWORD" exec mariadb -ureview review' ;;
    sqlserver) dexec -i "$c" bash -c "$SQLCMD" _ -d review -I -i /dev/stdin "$@" ;;
    oracle)
      { printf 'WHENEVER SQLERROR EXIT FAILURE\nSET PAGESIZE 200 LINESIZE 250 FEEDBACK OFF\n'; cat; printf '\nEXIT\n'; } |
        dexec -i "$c" sh -c 'exec sqlplus -S -L "system/$ORACLE_PWD@//localhost:1521/FREEPDB1"' ;;
  esac
}

valid_id() { [[ "$1" =~ ^[a-z0-9][a-z0-9-]{0,40}$ ]]; }

need_docker() {
  command -v "$DOCKER" >/dev/null 2>&1 || die 2 "Docker is not installed (or SQL_REVIEW_DOCKER is wrong): $DOCKER"
  "$DOCKER" info >/dev/null 2>&1 || die 2 "the Docker daemon is not reachable; start Docker and try again"
}

label() { "$DOCKER" inspect --type container -f "{{index .Config.Labels \"$2\"}}" "$1" 2>/dev/null; }

# 0 = a container of ours, 1 = no such container; refuses (exit 3) a container that
# has our name but not our label.
ours() {
  local c="$PREFIX$1" managed
  managed="$(label "$c" "$MANAGED")" || return 1
  [ "$managed" = 1 ] || die 3 "container $c was not started by scratch-db.sh; refusing to touch it"
}

host_port() { "$DOCKER" port "$1" "$2/tcp" | head -n 1 | sed 's/.*://'; }

container_url() {
  local c="$PREFIX$1" engine
  engine="$(label "$c" sql-review.engine)"
  engine_conf "$engine"
  url_for "$engine" "$(label "$c" sql-review.password)" "$(host_port "$c" "$PORT")"
}

# SQLite: a file in the state folder plus a marker saying this script created it.
lite_db() { echo "$STATE/sqlite-$1.db"; }
lite_mark() { echo "$STATE/sqlite-$1.owner"; }
lite_ours() {
  state_checked
  [ -f "$(lite_mark "$1")" ] && return 0
  [ -e "$(lite_db "$1")" ] && die 3 "$(lite_db "$1") was not created by scratch-db.sh; refusing to touch it"
  return 1
}

# `up` output tends to end up in transcripts and reports, so it shows the URL with the
# password masked. `url ID` prints the real one, for use inside a command: $(... url ID).
print_up() {
  printf 'id=%s\nengine=%s\nurl=%s\n' "$1" "$2" "$(sed 's#^\([a-z]*://[^:/@]*\):[^@]*@#\1:***@#' <<<"$3")"
}

cmd_up() {
  local engine="" id="" image="" accept=0 any_image=0 timeout="" c pass started
  while [ $# -gt 0 ]; do
    case "$1" in
      --id) id="${2:?--id needs a value}"; shift 2 ;;
      --image) image="${2:?--image needs a value}"; shift 2 ;;
      --any-image) any_image=1; shift ;;
      --accept-license) accept=1; shift ;;
      --timeout) timeout="${2:?--timeout needs seconds}"; shift 2 ;;
      -*) die 2 "unknown option for up: $1" ;;
      *) [ -z "$engine" ] || die 2 "one engine only"; engine="$1"; shift ;;
    esac
  done
  [ -n "$engine" ] || die 2 "name an engine: $ENGINES"
  engine_conf "$engine" || die 2 "unknown engine '$engine'; known: $ENGINES"
  [ -n "$id" ] || id="$(date +%Y%m%d%H%M%S)-$RANDOM"
  valid_id "$id" || die 2 "id must be lowercase letters, digits and dashes: $id"
  [[ -z "$timeout" || "$timeout" =~ ^[1-9][0-9]*$ ]] || die 2 "--timeout needs whole seconds, 1 or more"
  if [ -n "$LICENSE" ] && [ "$accept" -ne 1 ]; then
    die 2 "the $engine image is under $LICENSE. Read them, and re-run with --accept-license if you accept."
  fi

  if [ "$engine" = sqlite ]; then
    command -v sqlite3 >/dev/null 2>&1 || die 2 "sqlite3 is not installed"
    # Safe mode: no .shell, no readfile() or writefile(), no ATTACH (exec also refuses fsdir and zipfile).
    sqlite3 -safe :memory: 'select 1;' >/dev/null 2>&1 || die 2 "this sqlite3 has no safe mode (-safe, 3.37 or later); upgrade it to use a sqlite scratch database"
    state_dir
    [ ! -L "$(lite_db "$id")" ] || die 3 "$(lite_db "$id") is a symbolic link; refusing to touch it"
    if ! lite_ours "$id"; then
      sqlite3 "$(lite_db "$id")" 'PRAGMA user_version;' >/dev/null
      : > "$(lite_mark "$id")"
    fi
    print_up "$id" sqlite "sqlite:///$(lite_db "$id")"
    return
  fi

  [ -z "$image" ] || check_image "$image" "$any_image"
  need_docker
  c="$PREFIX$id"
  if ours "$id"; then
    started="$(label "$c" sql-review.engine)"
    [ "$started" = "$engine" ] || die 2 "id $id is already a $started database; pick another id"
    # A database left from an earlier review is reused only as what it is: asking for another
    # image under the same id would otherwise quietly review against the old one.
    if [ -n "$image" ] && [ "$(label "$c" sql-review.image)" != "$image" ]; then
      die 2 "id $id is already a database started from another image; pick another id, or remove it first (down $id)"
    fi
    if [ "$("$DOCKER" inspect --type container -f '{{.State.Running}}' "$c")" != true ]; then
      "$DOCKER" start "$c" >/dev/null || die 1 "could not restart $c"
      wait_ready "$engine" "$c" "${timeout:-$WAIT}"
    fi
    print_up "$id" "$engine" "$(container_url "$id")"
    return
  fi

  pass="Rv$(od -An -N9 -tx1 /dev/urandom | tr -d ' \n')9"
  image="${image:-$IMAGE}"
  # The reviewed SQL runs inside as the database's superuser: the container may not gain new
  # privileges, and its process count is capped.
  local args=(run -d --name "$c" --security-opt=no-new-privileges --pids-limit=4096
    --label "$MANAGED=1" --label "sql-review.id=$id" --label "sql-review.engine=$engine"
    --label "sql-review.image=$image"
    --label "sql-review.password=$pass" -p "127.0.0.1::$PORT")
  local kv
  while IFS= read -r kv; do args+=(-e "$kv"); done < <(engine_env "$engine" "$pass")
  echo "Starting $engine ($image) as $c; this can take a while the first time." >&2
  "$DOCKER" "${args[@]}" "$image" >/dev/null || die 1 "docker run failed for $c"

  trap '"$DOCKER" rm -f -v "$c" >/dev/null 2>&1; exit 1' INT TERM
  wait_ready "$engine" "$c" "${timeout:-$WAIT}"
  after_ready "$engine" "$c" || { "$DOCKER" rm -f -v "$c" >/dev/null 2>&1; die 1 "first-time setup failed in $c"; }
  trap - INT TERM
  print_up "$id" "$engine" "$(container_url "$id")"
}

wait_ready() { # ENGINE CONTAINER SECONDS; removes the container if it never gets ready
  local deadline=$((SECONDS + $3))
  until probe "$1" "$2"; do
    if [ "$SECONDS" -ge "$deadline" ]; then
      "$DOCKER" rm -f -v "$2" >/dev/null 2>&1 || true
      die 1 "$2 did not accept connections within $3 s; removed it. Try a longer --timeout."
    fi
    sleep 2
  done
}

cmd_url() {
  local id="${1:?usage: scratch-db.sh url ID}"
  valid_id "$id" || die 2 "bad id: $id"
  if lite_ours "$id"; then echo "sqlite:///$(lite_db "$id")"; return; fi
  need_docker
  ours "$id" || die 1 "no scratch database with id $id"
  [ "$("$DOCKER" inspect --type container -f '{{.State.Running}}' "$PREFIX$id")" = true ] ||
    die 1 "container $PREFIX$id is stopped; run up again"
  container_url "$id"
}

cmd_exec() {
  local id="${1:?usage: scratch-db.sh exec ID [--var NAME=VALUE]... [--timeout SECONDS] [SQL]}"
  valid_id "$id" || die 2 "bad id: $id"
  shift
  local vars=()
  EXEC_TIMEOUT=""
  while :; do
    case "${1:-}" in
      --var)
        local kv="${2:-}"
        [[ "$kv" =~ ^[A-Za-z_][A-Za-z0-9_]*=.*$ ]] || die 2 "--var needs NAME=VALUE (NAME: letters, digits, _): '$kv'"
        vars+=(-v "$kv")
        shift 2 ;;
      --timeout)
        [[ "${2:-}" =~ ^[1-9][0-9]*$ ]] || die 2 "--timeout needs whole seconds, 1 or more"
        command -v timeout >/dev/null 2>&1 || die 2 "exec --timeout needs the timeout command (GNU coreutils)"
        EXEC_TIMEOUT="$2"
        shift 2 ;;
      *) break ;;
    esac
  done
  local rc=0
  if lite_ours "$id"; then
    [ "${#vars[@]}" -eq 0 ] || die 2 "--var is not supported for sqlite; inline the value in the SQL"
    # Safe mode stops shell commands, writefile(), readfile() and ATTACH, but not two modules the
    # sqlite3 shell builds in: fsdir() returns any file's contents, and a zipfile virtual table
    # creates files. SQLite has no dynamic SQL, so a module is used only where its name is written:
    # SQL that names either is refused before it reaches sqlite3 (a table of yours with such a
    # name is refused too; rename it for the review).
    local sql
    if [ $# -gt 0 ]; then sql="$1"; else sql="$(cat)"; fi
    local word
    word="$(grep -oiE 'fsdir|zipfile' <<<"$sql" | head -n 1 || true)"
    if [ -n "$word" ]; then
      die 3 "the SQL has \"$word\" in it. fsdir and zipfile read and create files on this machine, so SQL with either word is not run on a sqlite scratch database; a comment, a piece of text or a column name with the word counts too (rename or remove it for the review)"
    fi
    local lite=(sqlite3 -safe -bail "$(lite_db "$id")")
    [ -n "$EXEC_TIMEOUT" ] && lite=(timeout --foreground "$EXEC_TIMEOUT" "${lite[@]}")
    "${lite[@]}" <<<"$sql" || rc=$?
    exec_status "$rc"
    return
  fi
  need_docker
  ours "$id" || die 1 "no scratch database with id $id"
  local c="$PREFIX$id" engine
  engine="$(label "$c" sql-review.engine)"
  case "$engine" in
    postgres|timescaledb|sqlserver) ;;
    *) [ "${#vars[@]}" -eq 0 ] || die 2 "--var is not supported for $engine; inline the value in the SQL" ;;
  esac
  if [ $# -gt 0 ]; then printf '%s\n' "$1" | sql_client "$engine" "$c" ${vars[@]+"${vars[@]}"} || rc=$?
  else sql_client "$engine" "$c" ${vars[@]+"${vars[@]}"} || rc=$?; fi
  exec_status "$rc"
}

# Any client failure is this script's exit 1, with the client's own code in the message:
# passed on as it is, psql's 3 (ON_ERROR_STOP) would read as "refused".
exec_status() {
  [ "$1" -eq 0 ] && return 0
  [ "$1" -eq 124 ] && [ -n "${EXEC_TIMEOUT:-}" ] && die 1 "exec timed out after $EXEC_TIMEOUT s"
  die 1 "exec failed (client exit $1)"
}

cmd_down() {
  local id="${1:?usage: scratch-db.sh down ID | down --all --yes}"
  if [ "$id" = --all ]; then
    # Every database this script started, other sessions' included, so without --yes only list them.
    # On purpose a manual clean-up, not per run: no step calls it; each run removes its own with `down ID`.
    local yes=0 name f names=() files=()
    [ "${2:-}" = --yes ] && yes=1
    if command -v "$DOCKER" >/dev/null 2>&1 && "$DOCKER" info >/dev/null 2>&1; then
      while IFS= read -r name; do
        [ -n "$name" ] && names+=("$name")
      done < <("$DOCKER" ps -a --filter "label=$MANAGED=1" --format '{{.Names}}')
    fi
    state_checked
    for f in "$STATE"/sqlite-*.owner; do
      [ -e "$f" ] && files+=("$f")
    done
    if [ "$yes" = 0 ]; then
      [ "${#names[@]}" -eq 0 ] && [ "${#files[@]}" -eq 0 ] && { echo "No scratch databases to remove"; return; }
      echo "These scratch databases would be removed, including any from other sessions:"
      for name in ${names[@]+"${names[@]}"}; do echo "  $name"; done
      for f in ${files[@]+"${files[@]}"}; do echo "  ${f%.owner}.db"; done
      die 2 "pass --yes to remove them: scratch-db.sh down --all --yes"
    fi
    for name in ${names[@]+"${names[@]}"}; do
      "$DOCKER" rm -f -v "$name" >/dev/null && echo "Removed $name"
    done
    for f in ${files[@]+"${files[@]}"}; do
      rm -f "${f%.owner}.db" "$f" && echo "Removed ${f%.owner}.db"
    done
    return
  fi
  valid_id "$id" || die 2 "bad id: $id"
  if lite_ours "$id"; then rm -f "$(lite_db "$id")" "$(lite_mark "$id")"; echo "Removed $(lite_db "$id")"; return; fi
  need_docker
  ours "$id" || { echo "No scratch database with id $id; nothing to remove"; return; }
  "$DOCKER" rm -f -v "$PREFIX$id" >/dev/null && echo "Removed $PREFIX$id"
}

case "${1:-}" in
  up) shift; cmd_up "$@" ;;
  url) shift; cmd_url "$@" ;;
  exec) shift; cmd_exec "$@" ;;
  down) shift; cmd_down "$@" ;;
  engines) printf '%s\n' $ENGINES ;;
  -h|--help) usage ;;
  *) usage >&2; exit 2 ;;
esac
