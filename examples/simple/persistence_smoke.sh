#!/usr/bin/env bash
# Live persistence smoke check for the simple example's --data-dir backing.
# Requires Linux, /dev/fuse, and direct mount permission or a usable fusermount
# helper. Extra arguments are passed to the server, for example --async.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd -P)"
TMP_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/bfuser-simple-persist-smoke.XXXXXX")"
TMP_ROOT="$(cd "$TMP_ROOT" && pwd -P)"
BIN="$TMP_ROOT/bfuser-example-simple"
DATA="$TMP_ROOT/data"
MNT="$TMP_ROOT/mnt"
MNT2="$TMP_ROOT/mnt2"
OUT="$TMP_ROOT/server.out"
ERR="$TMP_ROOT/server.err"
OUT2="$TMP_ROOT/server2.out"
ERR2="$TMP_ROOT/server2.err"
mkdir "$MNT" "$MNT2"
MNT="$(cd "$MNT" && pwd -P)"
MNT2="$(cd "$MNT2" && pwd -P)"
SERVER_PID=""
SECOND_PID=""

mountinfo_escape() {
    local value=$1
    value=${value//\\/\\134}
    value=${value//$'\t'/\\011}
    value=${value//$'\n'/\\012}
    value=${value// /\\040}
    printf '%s' "$value"
}

is_mounted_at() {
    local escaped
    escaped="$(mountinfo_escape "$1")"
    grep -Fq " $escaped " /proc/self/mounts 2>/dev/null
}

is_mounted() {
    is_mounted_at "$MNT"
}

unmount_at() {
    local path=$1
    if command -v fusermount3 >/dev/null 2>&1; then
        fusermount3 -u -q -z -- "$path"
    elif command -v fusermount >/dev/null 2>&1; then
        fusermount -u -q -z -- "$path"
    elif command -v umount >/dev/null 2>&1; then
        umount -l -- "$path"
    else
        return 1
    fi
}

unmount_mount() {
    unmount_at "$MNT"
}

cleanup() {
    rc=$?
    unmount_at "$MNT" 2>/dev/null || true
    unmount_at "$MNT2" 2>/dev/null || true
    if [ -n "$SECOND_PID" ] && kill -0 "$SECOND_PID" 2>/dev/null; then
        kill "$SECOND_PID" 2>/dev/null || true
        wait "$SECOND_PID" 2>/dev/null || true
    fi
    if [ -n "$SERVER_PID" ] && kill -0 "$SERVER_PID" 2>/dev/null; then
        kill "$SERVER_PID" 2>/dev/null || true
        wait "$SERVER_PID" 2>/dev/null || true
    fi
    if ! is_mounted_at "$MNT" && ! is_mounted_at "$MNT2"; then
        rm -rf "$TMP_ROOT"
    fi
    return "$rc"
}
trap cleanup EXIT

if [ "$(uname -s)" != "Linux" ]; then
    echo "persistence smoke: requires Linux" >&2
    exit 1
fi
if [ ! -e /dev/fuse ]; then
    echo "persistence smoke: /dev/fuse is missing" >&2
    exit 1
fi

(cd "$REPO_ROOT" && blood build bfuser_example_simple.main -o "$BIN") >/dev/null

start_server() {
    "$BIN" --data-dir "$DATA" --mount-point "$MNT" "$@" >"$OUT" 2>"$ERR" &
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
        echo "persistence smoke: mount did not appear" >&2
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
        echo "persistence smoke: server exited non-zero after external unmount" >&2
        cat "$OUT" >&2 || true
        cat "$ERR" >&2 || true
        SERVER_PID=""
        exit 1
    fi
    SERVER_PID=""
    if is_mounted; then
        echo "persistence smoke: mount remained after external unmount" >&2
        exit 1
    fi
}

# First mount: populate persisted metadata and contents.
start_server "$@"
mkdir "$MNT/dir"
printf 'first mount' > "$MNT/dir/note.txt"
chmod 640 "$MNT/dir/note.txt"
printf 'renamed data' > "$MNT/old.txt"
mv "$MNT/old.txt" "$MNT/renamed.txt"
printf 'root data' > "$MNT/root.txt"
test -f "$DATA/simple-state.json"
test -f "$DATA/.simple-state.json.lock"

# A second active server on the same store must fail before touching contents.
cp "$DATA/simple-state.json" "$TMP_ROOT/snapshot.before"
"$BIN" --data-dir "$DATA" --mount-point "$MNT2" "$@" >"$OUT2" 2>"$ERR2" &
SECOND_PID=$!
second_exited=0
for _ in $(seq 1 100); do
    if ! kill -0 "$SECOND_PID" 2>/dev/null; then
        second_exited=1
        break
    fi
    sleep 0.05
done
if [ "$second_exited" -ne 1 ]; then
    echo "persistence smoke: second server did not reject locked store" >&2
    cat "$OUT2" >&2 || true
    cat "$ERR2" >&2 || true
    exit 1
fi
if wait "$SECOND_PID"; then
    second_rc=0
else
    second_rc=$?
fi
SECOND_PID=""
if [ "$second_rc" -eq 0 ]; then
    echo "persistence smoke: second server unexpectedly succeeded" >&2
    exit 1
fi
if is_mounted_at "$MNT2"; then
    echo "persistence smoke: second server left a mount behind" >&2
    exit 1
fi
if ! grep -Fq "persistent simple store is already locked" "$ERR2"; then
    echo "persistence smoke: second server lacked locked-store diagnostic" >&2
    cat "$ERR2" >&2 || true
    exit 1
fi
if ! cmp -s "$TMP_ROOT/snapshot.before" "$DATA/simple-state.json"; then
    echo "persistence smoke: rejected second server modified the snapshot" >&2
    exit 1
fi
test "$(cat "$MNT/dir/note.txt")" = "first mount"
stop_server

# Second mount: read back every persisted effect, then modify through the remount.
start_server "$@"
test "$(cat "$MNT/dir/note.txt")" = "first mount"
test "$(stat -c %s "$MNT/dir/note.txt")" = 11
test "$(stat -c %a "$MNT/dir/note.txt")" = 640
test "$(cat "$MNT/renamed.txt")" = "renamed data"
test "$(cat "$MNT/root.txt")" = "root data"
test ! -e "$MNT/old.txt"
listing="$(ls "$MNT" | sort | tr '\n' ' ')"
case "$listing" in
    *"dir renamed.txt root.txt "*) ;;
    *) echo "persistence smoke: unexpected root listing: $listing" >&2; exit 1 ;;
esac
printf ' + second mount' >> "$MNT/dir/note.txt"
test "$(cat "$MNT/dir/note.txt")" = "first mount + second mount"
stop_server

# Third mount: verify the write made through the remount persisted too.
start_server "$@"
test "$(cat "$MNT/dir/note.txt")" = "first mount + second mount"
test "$(stat -c %s "$MNT/dir/note.txt")" = 26
stop_server

echo "simple persistence smoke passed: lock rejection, write, unmount, remount, read, modify, remount, read"
