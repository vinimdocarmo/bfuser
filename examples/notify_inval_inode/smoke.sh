#!/usr/bin/env bash
# Live smoke check for the runnable notify_inval_inode example. Requires Linux,
# /dev/fuse, and direct mount permission or a usable fusermount helper. Extra
# arguments are passed to the server, for example --notify-store or --no-notify.
# --auto-unmount and --allow-root mount with allow_other; non-root helper mounts
# need user_allow_other in /etc/fuse.conf.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd -P)"
TMP_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/bfuser-notify-inode-smoke.XXXXXX")"
TMP_ROOT="$(cd "$TMP_ROOT" && pwd -P)"
BIN="$TMP_ROOT/bfuser-example-notify-inval-inode"
MNT="$TMP_ROOT/mnt"
OUT="$TMP_ROOT/server.out"
ERR="$TMP_ROOT/server.err"
mkdir "$MNT"
MNT="$(cd "$MNT" && pwd -P)"
SERVER_PID=""
EXPECT_CHANGE=1
for arg in "$@"; do
    if [ "$arg" = "--no-notify" ] || [ "$arg" = "-n" ]; then
        EXPECT_CHANGE=0
    fi
done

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

(cd "$REPO_ROOT" && blood build bfuser_example_notify_inval_inode.main -o "$BIN") >/dev/null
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

test -f "$MNT/current_time"
first="$(cat "$MNT/current_time")"
case "$first" in
    "The current time is "[0-9]*) ;;
    *) echo "smoke: unexpected clock content: $first" >&2; exit 1 ;;
esac
sleep 1.6
second="$(cat "$MNT/current_time")"
case "$second" in
    "The current time is "[0-9]*) ;;
    *) echo "smoke: unexpected refreshed clock content: $second" >&2; exit 1 ;;
esac
if [ "$EXPECT_CHANGE" -eq 1 ]; then
    if [ "$first" = "$second" ]; then
        echo "smoke: clock content did not refresh: $first" >&2
        exit 1
    fi
else
    if [ "$first" != "$second" ]; then
        echo "smoke: no-notify content changed through cached read: $first -> $second" >&2
        exit 1
    fi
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
if grep -q "notification failed" "$ERR"; then
    echo "smoke: notifier reported a failure" >&2
    cat "$ERR" >&2 || true
    exit 1
fi
if [ "$EXPECT_CHANGE" -eq 1 ]; then
    echo "notify_inval_inode smoke passed: clock refresh, lookup-gated notification, external unmount"
else
    echo "notify_inval_inode smoke passed: no-notify cached content, external unmount"
fi
