#!/usr/bin/env bash
# Live smoke check for simple symlink/readlink in memory and across --data-dir
# remounts. Requires Linux, /dev/fuse, and direct mount permission or a usable
# fusermount helper. Extra arguments are passed to the server, for example
# --async.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd -P)"
TMP_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/bfuser-simple-symlink-smoke.XXXXXX")"
TMP_ROOT="$(cd "$TMP_ROOT" && pwd -P)"
BIN="$TMP_ROOT/bfuser-example-simple"
DATA="$TMP_ROOT/data"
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
    echo "symlink smoke: requires Linux" >&2
    exit 1
fi
if [ ! -e /dev/fuse ]; then
    echo "symlink smoke: /dev/fuse is missing" >&2
    exit 1
fi

(cd "$REPO_ROOT" && blood build bfuser_example_simple.main -o "$BIN") >/dev/null

start_server() {
    local backing=$1
    shift
    if [ "$backing" = persistent ]; then
        "$BIN" --data-dir "$DATA" --mount-point "$MNT" "$@" >"$OUT" 2>"$ERR" &
    else
        "$BIN" --mount-point "$MNT" "$@" >"$OUT" 2>"$ERR" &
    fi
    SERVER_PID=$!
    local mounted=0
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
        echo "symlink smoke: mount did not appear" >&2
        cat "$OUT" >&2 || true
        cat "$ERR" >&2 || true
        wait "$SERVER_PID" || true
        SERVER_PID=""
        exit 1
    fi
}

stop_server() {
    unmount_mount
    if ! wait "$SERVER_PID"; then
        echo "symlink smoke: server exited non-zero after external unmount" >&2
        cat "$OUT" >&2 || true
        cat "$ERR" >&2 || true
        SERVER_PID=""
        exit 1
    fi
    SERVER_PID=""
    if is_mounted; then
        echo "symlink smoke: mount remained after external unmount" >&2
        exit 1
    fi
}

# In-memory: create, readlink, rename, and unlink.
start_server memory "$@"
target_ascii='target/../raw'
ln -s "$target_ascii" "$MNT/link"
test -L "$MNT/link"
test "$(readlink "$MNT/link")" = "$target_ascii"
test "$(stat -c %a "$MNT/link")" = 777
test "$(stat -c %s "$MNT/link")" = 13
mv "$MNT/link" "$MNT/moved-link"
test ! -L "$MNT/link"
test "$(readlink "$MNT/moved-link")" = "$target_ascii"
rm "$MNT/moved-link"
test ! -L "$MNT/moved-link"
stop_server

# Persistent: create raw target bytes and a link renamed/unlinked before remount.
start_server persistent "$@"
target_raw=$'raw\xff'
ln -s "$target_raw" "$MNT/raw-link"
test -L "$MNT/raw-link"
test "$(readlink "$MNT/raw-link")" = "$target_raw"
test "$(stat -c %a "$MNT/raw-link")" = 777
test "$(stat -c %s "$MNT/raw-link")" = 4
ln -s 'removed-target' "$MNT/removed-link"
test "$(readlink "$MNT/removed-link")" = 'removed-target'
rm "$MNT/removed-link"
test ! -L "$MNT/removed-link"
ln -s 'renamed-target' "$MNT/old-link"
mv "$MNT/old-link" "$MNT/renamed-link"
test "$(readlink "$MNT/renamed-link")" = 'renamed-target'
stop_server
test -f "$DATA/simple-state.json"

# Remount: target bytes, metadata, and rename persisted; unlink one link.
start_server persistent "$@"
test -L "$MNT/raw-link"
test "$(readlink "$MNT/raw-link")" = "$target_raw"
test "$(stat -c %a "$MNT/raw-link")" = 777
test "$(stat -c %s "$MNT/raw-link")" = 4
test "$(readlink "$MNT/renamed-link")" = 'renamed-target'
test ! -L "$MNT/removed-link"
rm "$MNT/renamed-link"
test ! -L "$MNT/renamed-link"
stop_server

# Third mount: the unlink persisted and the raw target still reads back.
start_server persistent "$@"
test -L "$MNT/raw-link"
test "$(readlink "$MNT/raw-link")" = "$target_raw"
test ! -L "$MNT/renamed-link"
test ! -e "$MNT/renamed-link"
rm "$MNT/raw-link"
test ! -L "$MNT/raw-link"
stop_server

echo "simple symlink smoke passed: raw target create/readlink/rename/unlink and remount persistence"
