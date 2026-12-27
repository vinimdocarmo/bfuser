#!/usr/bin/env bash
# Live smoke check for simple hard links in memory and across --data-dir
# remounts. Requires Linux, /dev/fuse, and direct mount permission or a usable
# fusermount helper. Extra arguments are passed to the server, for example
# --async.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd -P)"
TMP_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/bfuser-simple-hardlink-smoke.XXXXXX")"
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
    echo "hardlink smoke: requires Linux" >&2
    exit 1
fi
if [ ! -e /dev/fuse ]; then
    echo "hardlink smoke: /dev/fuse is missing" >&2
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
        echo "hardlink smoke: mount did not appear" >&2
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
        echo "hardlink smoke: server exited non-zero after external unmount" >&2
        cat "$OUT" >&2 || true
        cat "$ERR" >&2 || true
        SERVER_PID=""
        exit 1
    fi
    SERVER_PID=""
    if is_mounted; then
        echo "hardlink smoke: mount remained after external unmount" >&2
        exit 1
    fi
}

# In-memory: same-directory and cross-directory links share inode and data.
start_server memory "$@"
mkdir "$MNT/dir"
printf 'shared-data' > "$MNT/original"
ln "$MNT/original" "$MNT/same-link"
test "$(stat -c %i "$MNT/original")" = "$(stat -c %i "$MNT/same-link")"
test "$(stat -c %h "$MNT/original")" = 2
ln "$MNT/original" "$MNT/dir/cross-link"
test "$(stat -c %i "$MNT/dir/cross-link")" = "$(stat -c %i "$MNT/original")"
test "$(stat -c %h "$MNT/original")" = 3
printf '+more' >> "$MNT/dir/cross-link"
test "$(cat "$MNT/original")" = "shared-data+more"
test "$(cat "$MNT/same-link")" = "shared-data+more"
test "$(stat -c %s "$MNT/original")" = 16
rm "$MNT/original" "$MNT/same-link" "$MNT/dir/cross-link"
test ! -e "$MNT/original"
test ! -e "$MNT/same-link"
test ! -e "$MNT/dir/cross-link"
stop_server

# Persistent: links with raw byte name, shared writes, rename, and unlink.
start_server persistent "$@"
mkdir "$MNT/persist-dir"
printf 'persist-data' > "$MNT/persist-file"
ln "$MNT/persist-file" "$MNT/persist-same"
ln "$MNT/persist-file" "$MNT/persist-dir/persist-cross"
raw_name=$'raw\xff'
ln "$MNT/persist-file" "$MNT/$raw_name"
test "$(stat -c %h "$MNT/persist-file")" = 4
test "$(stat -c %i "$MNT/$raw_name")" = "$(stat -c %i "$MNT/persist-file")"
stop_server
test -f "$DATA/simple-state.json"

# Remount: links, raw name, and shared data persist; then mutate and unlink.
start_server persistent "$@"
test "$(cat "$MNT/persist-same")" = "persist-data"
test "$(cat "$MNT/persist-dir/persist-cross")" = "persist-data"
test "$(stat -c %h "$MNT/persist-file")" = 4
test "$(stat -c %i "$MNT/persist-dir/persist-cross")" = "$(stat -c %i "$MNT/persist-file")"
test "$(stat -c %i "$MNT/$raw_name")" = "$(stat -c %i "$MNT/persist-file")"
printf ' updated' >> "$MNT/persist-dir/persist-cross"
test "$(cat "$MNT/persist-same")" = "persist-data updated"
mv "$MNT/persist-same" "$MNT/persist-renamed"
test ! -e "$MNT/persist-same"
test "$(stat -c %h "$MNT/persist-renamed")" = 4
rm "$MNT/persist-dir/persist-cross" "$MNT/persist-file"
test "$(stat -c %h "$MNT/persist-renamed")" = 2
stop_server

# Third mount: rename/unlink persisted, and the remaining links share data.
start_server persistent "$@"
test "$(cat "$MNT/persist-renamed")" = "persist-data updated"
test "$(cat "$MNT/$raw_name")" = "persist-data updated"
test "$(stat -c %h "$MNT/persist-renamed")" = 2
test ! -e "$MNT/persist-file"
test ! -e "$MNT/persist-dir/persist-cross"
rm "$MNT/persist-renamed"
test "$(stat -c %h "$MNT/$raw_name")" = 1
rm "$MNT/$raw_name"
test ! -e "$MNT/$raw_name"
rmdir "$MNT/persist-dir"
stop_server

# Fourth mount: all last names were cleaned up.
start_server persistent "$@"
test -z "$(ls -A "$MNT")"
stop_server

echo "simple hard link smoke passed: same/cross-directory links, shared data, rename, remount, last-name cleanup"
