#!/usr/bin/env bash
# Live smoke check for the runnable notify_inval_entry example. Requires Linux,
# /dev/fuse, and direct mount permission or a usable fusermount helper. Extra
# arguments are passed to the server, for example --only-expire or --no-notify.
# --auto-unmount and --allow-root mount with allow_other; non-root helper mounts
# need user_allow_other in /etc/fuse.conf.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd -P)"
TMP_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/bfuser-notify-entry-smoke.XXXXXX")"
TMP_ROOT="$(cd "$TMP_ROOT" && pwd -P)"
BIN="$TMP_ROOT/bfuser-example-notify-inval-entry"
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

(cd "$REPO_ROOT" && blood build bfuser_example_notify_inval_entry.main -o "$BIN") >/dev/null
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

current_entry_name() {
    local candidate
    for _ in $(seq 1 20); do
        if candidate="$(ls -1 "$MNT" 2>/dev/null | head -n 1)" && [ -n "$candidate" ] && [ -e "$MNT/$candidate" ]; then
            printf '%s' "$candidate"
            return 0
        fi
        sleep 0.1
    done
    return 1
}

if ! first="$(current_entry_name)"; then
    echo "smoke: could not resolve a listed clock entry" >&2
    exit 1
fi
case "$first" in
    Time_is_[0-9]*) ;;
    *) echo "smoke: unexpected clock entry name: $first" >&2; exit 1 ;;
esac
sleep 1.6
if ! second="$(current_entry_name)"; then
    echo "smoke: could not resolve an updated clock entry" >&2
    exit 1
fi
case "$second" in
    Time_is_[0-9]*) ;;
    *) echo "smoke: unexpected updated entry name: $second" >&2; exit 1 ;;
esac
if [ "$first" = "$second" ]; then
    echo "smoke: clock entry name did not refresh: $first" >&2
    exit 1
fi
if [ "$EXPECT_CHANGE" -eq 1 ]; then
    if [ -e "$MNT/$first" ]; then
        echo "smoke: old clock entry still resolved after notification: $first" >&2
        exit 1
    fi
else
    if [ ! -e "$MNT/$first" ]; then
        echo "smoke: cached entry disappeared despite --no-notify: $first" >&2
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
    echo "notify_inval_entry smoke passed: entry refresh, lookup-gated notification, external unmount"
else
    echo "notify_inval_entry smoke passed: no-notify cached entry, external unmount"
fi
