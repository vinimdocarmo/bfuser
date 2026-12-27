#!/usr/bin/env bash
# Build and run the standalone fetched consumer with an isolated package cache.
# Requires Linux, /dev/fuse, and direct mount permission or a working helper.
set -euo pipefail

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
if [ "$#" -gt 0 ]; then
    echo "usage: smoke.sh" >&2
    exit 2
fi
if ! command -v blood >/dev/null 2>&1; then
    echo "smoke.sh: blood is not on PATH" >&2
    exit 1
fi

TMP_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/bfuser-fetched-consumer-smoke.XXXXXX")"
TMP_ROOT="$(cd "$TMP_ROOT" && pwd -P)"
CACHE="$(mktemp -d "${TMPDIR:-/tmp}/bfuser-fetched-consumer-cache.XXXXXX")"
BIN="$TMP_ROOT/bfuser-fetched-consumer"
MNT="$TMP_ROOT/mnt"
OUT="$TMP_ROOT/server.out"
ERR="$TMP_ROOT/server.err"
SERVER_PID=""
export BLOOD_PKG_CACHE="$CACHE"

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
        fusermount3 -u -q -z -- "$MNT" 2>/dev/null && return 0
    fi
    if command -v fusermount >/dev/null 2>&1; then
        fusermount -u -q -z -- "$MNT" 2>/dev/null && return 0
    fi
    if command -v umount >/dev/null 2>&1; then
        umount -l -- "$MNT" 2>/dev/null && return 0
    fi
    return 1
}

cleanup() {
    rc=$?
    rm -rf "$CACHE"
    if [ -n "$SERVER_PID" ] && kill -0 "$SERVER_PID" 2>/dev/null; then
        unmount_mount 2>/dev/null || true
        kill "$SERVER_PID" 2>/dev/null || true
        wait "$SERVER_PID" 2>/dev/null || true
    fi
    if [ -d "$MNT" ] && is_mounted; then
        echo "smoke.sh: mount remained at $MNT" >&2
        rc=1
    else
        rm -rf "$TMP_ROOT"
    fi
    return "$rc"
}
trap cleanup EXIT

cd "$DIR"
echo "smoke.sh: blood pkg fetch" >&2
blood pkg fetch
echo "smoke.sh: blood check" >&2
blood check
echo "smoke.sh: blood build bfuser_fetched_consumer.main -o $BIN" >&2
blood build bfuser_fetched_consumer.main -o "$BIN"
echo "smoke.sh: running protocol check" >&2
"$BIN" protocol
echo "smoke.sh: protocol check passed" >&2

if [ "$(uname -s)" != "Linux" ]; then
    echo "smoke.sh: mount check unavailable: requires Linux" >&2
    exit 1
fi
if [ ! -e /dev/fuse ]; then
    echo "smoke.sh: mount check unavailable: /dev/fuse is missing" >&2
    exit 1
fi

mkdir "$MNT"
MNT="$(cd "$MNT" && pwd -P)"
"$BIN" serve "$MNT" >"$OUT" 2>"$ERR" &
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
    echo "smoke.sh: mount did not appear" >&2
    cat "$OUT" >&2 || true
    cat "$ERR" >&2 || true
    wait "$SERVER_PID" || true
    SERVER_PID=""
    exit 1
fi

content="$(cat "$MNT/consumer.txt")"
if [ "$content" != "bfuser fetched consumer" ]; then
    echo "smoke.sh: unexpected consumer.txt content: $content" >&2
    cat "$ERR" >&2 || true
    exit 1
fi
listing="$(ls "$MNT")"
case "$listing" in
    *consumer.txt*) ;;
    *)
        echo "smoke.sh: consumer.txt missing from readdir" >&2
        exit 1
        ;;
esac

if ! unmount_mount; then
    echo "smoke.sh: external unmount failed" >&2
    exit 1
fi
if ! wait "$SERVER_PID"; then
    echo "smoke.sh: server exited non-zero after external unmount" >&2
    cat "$OUT" >&2 || true
    cat "$ERR" >&2 || true
    SERVER_PID=""
    exit 1
fi
SERVER_PID=""
if is_mounted; then
    echo "smoke.sh: mount remained after external unmount" >&2
    exit 1
fi
echo "smoke.sh: protocol and real-mount checks passed" >&2
