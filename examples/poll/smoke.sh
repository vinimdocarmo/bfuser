#!/usr/bin/env bash
# Live smoke check for the runnable poll example and poll_client runner. Requires
# Linux, /dev/fuse, and direct mount permission or a usable fusermount helper.
# Extra arguments are passed to the server, for example --auto-unmount.
# --auto-unmount and --allow-root mount with allow_other; non-root helper mounts
# need user_allow_other in /etc/fuse.conf.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd -P)"
TMP_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/bfuser-poll-smoke.XXXXXX")"
TMP_ROOT="$(cd "$TMP_ROOT" && pwd -P)"
SERVER_BIN="$TMP_ROOT/bfuser-example-poll"
CLIENT_BIN="$TMP_ROOT/bfuser-example-poll-client"
MNT="$TMP_ROOT/mnt"
OUT="$TMP_ROOT/server.out"
ERR="$TMP_ROOT/server.err"
CLIENT_OUT="$TMP_ROOT/client.out"
CLIENT_ERR="$TMP_ROOT/client.err"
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

(cd "$REPO_ROOT" && blood build bfuser_example_poll.main -o "$SERVER_BIN") >/dev/null
(cd "$REPO_ROOT" && blood build bfuser_example_poll_client.main -o "$CLIENT_BIN") >/dev/null
"$SERVER_BIN" --mount-point "$MNT" "$@" >"$OUT" 2>"$ERR" &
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

listing="$(ls "$MNT" | sort | tr '\n' ' ')"
expected="0 1 2 3 4 5 6 7 8 9 A B C D E F "
if [ "$listing" != "$expected" ]; then
    echo "smoke: unexpected poll root listing: $listing" >&2
    exit 1
fi
if ! (cd "$MNT" && timeout 20 "$CLIENT_BIN") >"$CLIENT_OUT" 2>"$CLIENT_ERR"; then
    echo "smoke: poll client failed or timed out" >&2
    cat "$CLIENT_ERR" >&2 || true
    cat "$CLIENT_OUT" >&2 || true
    exit 1
fi
line_count="$(wc -l < "$CLIENT_OUT" | tr -d ' ')"
if [ "$line_count" != "16" ]; then
    echo "smoke: poll client printed $line_count lines, expected 16" >&2
    cat "$CLIENT_OUT" >&2 || true
    exit 1
fi
if ! grep -Eq '^([0-9A-F]:[0-9][0-9] |_:   ){16}$' "$CLIENT_OUT"; then
    echo "smoke: poll client line format was unexpected" >&2
    cat "$CLIENT_OUT" >&2 || true
    exit 1
fi
if ! grep -Eq '[0-9A-F]:(0[1-9]|10)' "$CLIENT_OUT"; then
    echo "smoke: poll client observed no ready reads" >&2
    cat "$CLIENT_OUT" >&2 || true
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
echo "poll smoke passed: 16 files, producer poll notifications, Linux poll_client 16 iterations, external unmount"
