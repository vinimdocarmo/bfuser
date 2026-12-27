#!/usr/bin/env bash
# Live smoke check for the runnable async_hello example. Requires Linux,
# /dev/fuse, and direct mount permission or a usable fusermount helper. Extra
# arguments are passed to the server. --auto-unmount and --allow-root mount
# with allow_other; non-root helper mounts need user_allow_other.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd -P)"
TMP_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/bfuser-async-hello-smoke.XXXXXX")"
TMP_ROOT="$(cd "$TMP_ROOT" && pwd -P)"
BIN="$TMP_ROOT/bfuser-example-async-hello"
MNT="$TMP_ROOT/mnt"
OUT="$TMP_ROOT/server.out"
ERR="$TMP_ROOT/server.err"
mkdir "$MNT"
MNT="$(cd "$MNT" && pwd -P)"
SERVER_PID=""

mountinfo_escape() {
    local value=$1
    value=${value//\\/\\134}
    value=${value//$'\t'/\\011}
    value=${value//$'\n'/\\012}
    value=${value// /\\040}
    printf '%s' "$value"
}

is_mounted() {
    local escaped
    escaped="$(mountinfo_escape "$MNT")"
    grep -Fq " $escaped " /proc/self/mounts 2>/dev/null
}

unmount_mount() {
    if command -v fusermount3 >/dev/null 2>&1; then
        fusermount3 -u -q -z -- "$MNT"
    elif command -v fusermount >/dev/null 2>&1; then
        fusermount -u -q -z -- "$MNT"
    elif command -v umount >/dev/null 2>&1; then
        umount -l -- "$MNT"
    else
        return 1
    fi
}

cleanup() {
    rc=$?
    unmount_mount 2>/dev/null || true
    if [ -n "$SERVER_PID" ] && kill -0 "$SERVER_PID" 2>/dev/null; then
        kill "$SERVER_PID" 2>/dev/null || true
        wait "$SERVER_PID" 2>/dev/null || true
    fi
    if ! is_mounted; then
        rm -rf "$TMP_ROOT"
    fi
    return "$rc"
}
trap cleanup EXIT

if [ "$(uname -s)" != "Linux" ]; then
    echo "smoke: requires Linux" >&2
    exit 1
fi
if [ ! -e /dev/fuse ]; then
    echo "smoke: /dev/fuse is missing" >&2
    exit 1
fi

(cd "$REPO_ROOT" && blood build bfuser_example_async_hello.main -o "$BIN") >/dev/null
if "$BIN" --async --mount-point "$MNT" >/dev/null 2>&1; then
    echo "smoke: async_hello unexpectedly accepted --async" >&2
    exit 1
fi
"$BIN" --mount-point "$MNT" "$@" >"$OUT" 2>"$ERR" &
SERVER_PID=$!

mounted=0
for _ in $(seq 1 100); do
    if is_mounted; then
        mounted=1
        break
    fi
    if ! kill -0 "$SERVER_PID" 2>/dev/null; then
        break
    fi
    sleep 0.05
done
if [ "$mounted" -ne 1 ]; then
    echo "smoke: mount did not appear" >&2
    cat "$OUT" >&2 || true
    cat "$ERR" >&2 || true
    wait "$SERVER_PID" || true
    exit 1
fi

n_threads=1
clone_fd=0
arg_index=1
while [ "$arg_index" -le "$#" ]; do
    arg="${!arg_index}"
    case "$arg" in
        --clone-fd) clone_fd=1 ;;
        --n-threads)
            arg_index=$((arg_index + 1))
            n_threads="${!arg_index}"
            ;;
        --n-threads=*) n_threads="${arg#--n-threads=}" ;;
    esac
    arg_index=$((arg_index + 1))
done
if [ "$clone_fd" -eq 1 ] && [ "$n_threads" -gt 1 ]; then
    expected_fuse_fds="$n_threads"
else
    expected_fuse_fds=1
fi
fuse_fds=0
for attempt in $(seq 1 100); do
    fuse_fds="$(ls -l "/proc/$SERVER_PID/fd" 2>/dev/null | grep -c ' /dev/fuse$' || true)"
    if [ "$fuse_fds" -eq "$expected_fuse_fds" ] || ! kill -0 "$SERVER_PID" 2>/dev/null; then
        break
    fi
    sleep 0.02
done
if [ "$fuse_fds" -ne "$expected_fuse_fds" ]; then
    echo "smoke: expected $expected_fuse_fds /dev/fuse descriptor(s), found $fuse_fds" >&2
    ls -l "/proc/$SERVER_PID/fd" >&2 || true
    exit 1
fi

content="$(cat "$MNT/hello.txt")"
if [ "$content" != "Hello World!" ]; then
    echo "smoke: unexpected hello.txt content: $content" >&2
    exit 1
fi
listing="$(ls "$MNT")"
case "$listing" in
    *hello.txt*) ;;
    *) echo "smoke: hello.txt missing from readdir" >&2; exit 1 ;;
esac
stats="$(cat "$MNT/stats-per-thread")"
stats_lines="$(printf '%s\n' "$stats" | wc -l | tr -d ' ')"
if [ "$stats_lines" -ne "$n_threads" ]; then
    echo "smoke: expected $n_threads stats lines, got $stats_lines: $stats" >&2
    exit 1
fi
if ! printf '%s\n' "$stats" | awk 'length($0) != 20 || $0 !~ /^[0-9]+$/ { bad = 1 } END { exit bad }'; then
    echo "smoke: unexpected stats-per-thread content: $stats" >&2
    exit 1
fi

unmount_mount
if ! wait "$SERVER_PID"; then
    echo "smoke: server exited non-zero after external unmount" >&2
    cat "$OUT" >&2 || true
    cat "$ERR" >&2 || true
    SERVER_PID=""
    exit 1
fi
SERVER_PID=""
if is_mounted; then
    echo "smoke: mount remained after external unmount" >&2
    exit 1
fi
echo "async_hello smoke passed: session-thread workers, cat hello.txt, readdir, stats, external unmount"
