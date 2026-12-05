#!/usr/bin/env bash
# A stand-in for the docker CLI, for testing scratch-db.sh without a Docker daemon.
# State lives in $FAKE_DOCKER_DIR: one folder per container, plus a log of every call.
#   FAKE_DOCKER_INFO_EXIT  exit code for `docker info` (default 0: daemon is up)
#   FAKE_DOCKER_READY      1 (default): a new container answers its readiness probe
#   FAKE_DOCKER_LOG_PAD_MB N: `logs` prints N MB more after the stored log (a long startup log)
#   FAKE_DOCKER_EXEC_SLEEP N: `exec` takes N seconds (a slow query)
#   FAKE_DOCKER_EXEC_EXIT N: `exec` exits N (a failed statement; psql with ON_ERROR_STOP exits 3)
#   A container folder holding a file named `stopped` reports State.Running = false.
set -u

ROOT="${FAKE_DOCKER_DIR:?FAKE_DOCKER_DIR is not set}"
mkdir -p "$ROOT/containers"
echo "$*" >> "$ROOT/calls"

cmd="${1:-}"; shift || true
case "$cmd" in
  info) exit "${FAKE_DOCKER_INFO_EXIT:-0}" ;;

  run)
    name="" image="" labels=() envs=()
    while [ $# -gt 0 ]; do
      case "$1" in
        -d|--rm) shift ;;
        --name) name="$2"; shift 2 ;;
        --label) labels+=("$2"); shift 2 ;;
        -e) envs+=("$2"); shift 2 ;;
        -p) shift 2 ;;
        -*) shift ;;
        *) image="$1"; shift; break ;;
      esac
    done
    c="$ROOT/containers/$name"
    [ -e "$c" ] && { echo "Conflict: name $name in use" >&2; exit 125; }
    mkdir -p "$c"
    printf '%s\n' ${labels[@]+"${labels[@]}"} > "$c/labels"
    printf '%s\n' ${envs[@]+"${envs[@]}"} > "$c/env"
    echo "$image" > "$c/image"
    if [ "${FAKE_DOCKER_READY:-1}" = 1 ]; then
      touch "$c/ready"
      echo "DATABASE IS READY TO USE!" > "$c/logs"
    fi
    echo "fakeid-$name"
    ;;

  start) [ -d "$ROOT/containers/$1" ] ;;

  inspect)
    [ "$1" = --type ] && shift 2
    [ "$1" = -f ] || exit 2
    format="$2" name="$3"
    c="$ROOT/containers/$name"
    [ -d "$c" ] || { echo "Error: No such object: $name" >&2; exit 1; }
    case "$format" in
      *'.State.Running'*) if [ -e "$c/stopped" ]; then echo false; else echo true; fi ;;
      *'.Config.Labels'*)
        key="$(sed -n 's/.*"\(.*\)".*/\1/p' <<<"$format")"
        sed -n "s/^$key=//p" "$c/labels" | head -n 1
        ;;
      *) exit 2 ;;
    esac
    ;;

  port) echo "127.0.0.1:49999" ;;

  exec)
    interactive=0
    while [ "${1:-}" = -i ] || [ "${1:-}" = -e ]; do
      [ "$1" = -i ] && interactive=1
      [ "$1" = -e ] && shift
      shift
    done
    c="$ROOT/containers/$1"
    [ -d "$c" ] || exit 1
    [ -e "$c/ready" ] || exit 1
    # Like real docker: stdin is read only with -i, so a probe never waits on it.
    [ "$interactive" = 1 ] && cat > /dev/null
    [ "${FAKE_DOCKER_EXEC_SLEEP:-0}" -gt 0 ] && sleep "$FAKE_DOCKER_EXEC_SLEEP"
    echo "fake result"
    exit "${FAKE_DOCKER_EXEC_EXIT:-0}"
    ;;

  logs)
    cat "$ROOT/containers/$1/logs" 2>/dev/null || true
    if [ "${FAKE_DOCKER_LOG_PAD_MB:-0}" -gt 0 ]; then
      # Like real `docker logs`: when the reader stops early, the write fails and the exit
      # status says so (141, SIGPIPE), instead of being swallowed.
      head -c "$((FAKE_DOCKER_LOG_PAD_MB * 1048576))" /dev/zero | tr '\0' 'x'
      exit $?
    fi
    ;;

  rm)
    while [ "${1:-}" = -f ] || [ "${1:-}" = -v ] || [ "${1:-}" = -fv ]; do shift; done
    rm -rf "$ROOT/containers/$1"
    ;;

  ps)
    filter=""
    while [ $# -gt 0 ]; do
      case "$1" in
        --filter) filter="${2#label=}"; shift 2 ;;
        *) shift ;;
      esac
    done
    for c in "$ROOT"/containers/*/; do
      [ -d "$c" ] || continue
      grep -qxF "$filter" "$c/labels" && basename "$c"
    done
    ;;

  *) echo "fake docker: unsupported command $cmd" >&2; exit 2 ;;
esac
exit 0
