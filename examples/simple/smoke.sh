#!/usr/bin/env bash
# Live smoke check for the runnable in-memory simple example. Requires Linux,
# /dev/fuse, and direct mount permission or a usable fusermount helper. Extra
# arguments are passed to the server, for example --direct-io or --async.
# --auto-unmount sets the All ACL; non-root helper mounts need user_allow_other.
# See persistence_smoke.sh for the --data-dir write/unmount/remount/read check.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd -P)"
TMP_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/bfuser-simple-smoke.XXXXXX")"
TMP_ROOT="$(cd "$TMP_ROOT" && pwd -P)"
BIN="$TMP_ROOT/bfuser-example-simple"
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

(cd "$REPO_ROOT" && blood build bfuser_example_simple.main -o "$BIN") >/dev/null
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

# Touch files from the upstream simple smoke fixture.
: > "$MNT/a"
: > "$MNT/b"
test -f "$MNT/a" && test -f "$MNT/b"

# Create, write, append, read, stat, chmod, and truncate a regular file.
printf 'alpha' > "$MNT/file.txt"
test "$(cat "$MNT/file.txt")" = "alpha"
test "$(stat -c %s "$MNT/file.txt")" = 5
printf 'beta' >> "$MNT/file.txt"
test "$(cat "$MNT/file.txt")" = "alphabeta"
test "$(stat -c %s "$MNT/file.txt")" = 9
chmod 640 "$MNT/file.txt"
test "$(stat -c %a "$MNT/file.txt")" = 640
printf 'xy' > "$MNT/file.txt"
test "$(cat "$MNT/file.txt")" = "xy"
test "$(stat -c %s "$MNT/file.txt")" = 2

# Directory create, nested file, rename, listing, unlink, and rmdir.
mkdir "$MNT/dir"
printf 'nested' > "$MNT/dir/nested.txt"
test "$(cat "$MNT/dir/nested.txt")" = "nested"
mv "$MNT/dir/nested.txt" "$MNT/dir/renamed.txt"
if [ -e "$MNT/dir/nested.txt" ]; then
    echo "smoke: old name remained after rename" >&2
    exit 1
fi
test "$(cat "$MNT/dir/renamed.txt")" = "nested"
mv "$MNT/a" "$MNT/moved"
test -f "$MNT/moved"
listing="$(ls "$MNT" | sort | tr '\n' ' ')"
case "$listing" in
    *"b dir file.txt moved "*) ;;
    *) echo "smoke: unexpected root listing: $listing" >&2; exit 1 ;;
esac
rm "$MNT/dir/renamed.txt"
rmdir "$MNT/dir"
if [ -e "$MNT/dir" ]; then
    echo "smoke: directory remained after rmdir" >&2
    exit 1
fi
rm "$MNT/moved" "$MNT/b" "$MNT/file.txt"
listing="$(ls -A "$MNT")"
if [ -n "$listing" ]; then
    echo "smoke: unexpected remaining entries: $listing" >&2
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
echo "simple smoke passed: create, write, append, truncate, chmod, mkdir, rename, readdir, unlink, rmdir, external unmount"
