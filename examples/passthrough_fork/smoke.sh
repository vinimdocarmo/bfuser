#!/usr/bin/env bash
# Live smoke check for the runnable forked passthrough example. Requires Linux
# with FUSE 7.40+, CONFIG_FUSE_PASSTHROUGH, /dev/fuse, and direct mount
# permission or a usable fusermount helper. Extra arguments are passed to the
# server, for example --async. --auto-unmount and --allow-root mount with
# allow_other; non-root helper mounts need user_allow_other in /etc/fuse.conf.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd -P)"
TMP_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/bfuser-passthrough-fork-smoke.XXXXXX")"
TMP_ROOT="$(cd "$TMP_ROOT" && pwd -P)"
BIN="$TMP_ROOT/bfuser-example-passthrough-fork"
BACKING="$TMP_ROOT/backing"
MNT="$TMP_ROOT/mnt"
OUT="$TMP_ROOT/server.out"
ERR="$TMP_ROOT/server.err"
mkdir "$MNT"
MNT="$(cd "$MNT" && pwd -P)"
SERVER_PID=""
BROKER_PID=""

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
    if [ -n "$SERVER_PID" ] && kill -0 "$SERVER_PID" 2>/dev/null; then
        unmount_mount 2>/dev/null || true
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

expected="forked-backing-${RANDOM}-${BASHPID:-$$}"
printf '%s' "$expected" > "$BACKING"

(cd "$REPO_ROOT" && blood build bfuser_example_passthrough_fork.main -o "$BIN") >/dev/null
"$BIN" --mount-point "$MNT" --backing-file "$BACKING" "$@" >"$OUT" 2>"$ERR" &
SERVER_PID=$!

wait_log() {
    local pattern=$1 minimum=$2
    for _ in $(seq 1 150); do
        local count
        count="$(grep -cE "$pattern" "$ERR" 2>/dev/null || true)"
        if [ "$count" -ge "$minimum" ]; then
            return 0
        fi
        sleep 0.02
    done
    return 1
}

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
escaped_mnt="$(mountinfo_escape "$MNT")"
if ! grep -Fq "passthrough $escaped_mnt " /proc/self/mounts; then
    echo "smoke: mount table did not record FsName passthrough" >&2
    cat /proc/self/mounts >&2 || true
    exit 1
fi

if ! wait_log '^\[PARENT\] pid=[0-9]+ spawned broker pid=[0-9]+$' 1; then
    echo "smoke: broker spawn was not logged" >&2
    cat "$ERR" >&2 || true
    exit 1
fi
parent_line="$(grep -E '^\[PARENT\] pid=[0-9]+ spawned broker pid=[0-9]+$' "$ERR" | head -n 1)"
BROKER_PID="$(printf '%s' "$parent_line" | sed -E 's/.*broker pid=([0-9]+)$/\1/')"
if [ -z "$BROKER_PID" ] || [ "$BROKER_PID" = "$SERVER_PID" ]; then
    echo "smoke: broker is not a separate process: server=$SERVER_PID broker=$BROKER_PID" >&2
    cat "$ERR" >&2 || true
    exit 1
fi
if [ ! -d "/proc/$BROKER_PID" ]; then
    echo "smoke: broker process $BROKER_PID is not alive" >&2
    cat "$ERR" >&2 || true
    exit 1
fi
broker_ppid="$(awk '/^PPid:/ {print $2}' "/proc/$BROKER_PID/status")"
if [ "$broker_ppid" != "$SERVER_PID" ]; then
    echo "smoke: broker parent $broker_ppid is not server $SERVER_PID" >&2
    cat "$ERR" >&2 || true
    exit 1
fi

# Two concurrent handles keep one broker registration alive and reuse it.
exec 3<"$MNT/passthrough"
exec 4<"$MNT/passthrough"
first="$(cat <&3)"
second="$(cat <&4)"
exec 3<&-
exec 4<&-
if [ "$first" != "$expected" ] || [ "$second" != "$expected" ]; then
    echo "smoke: unexpected concurrent backing bytes: first=$first second=$second expected=$expected" >&2
    cat "$ERR" >&2 || true
    exit 1
fi

if ! wait_log '^Put fh [0-9]+$' 2; then
    echo "smoke: release callbacks were not observed in server log" >&2
    cat "$ERR" >&2 || true
    exit 1
fi

misses="$(grep -cE '^MISS! new backing id [0-9]+$' "$ERR" || true)"
hits="$(grep -cE '^HIT! reusing backing id [0-9]+$' "$ERR" || true)"
puts="$(grep -cE '^Put fh [0-9]+$' "$ERR" || true)"
broker_regs="$(grep -cE '^\[BROKER\] registered backing id [0-9]+$' "$ERR" || true)"
if [ "$misses" -ne 1 ] || [ "$hits" -ne 1 ] || [ "$puts" -ne 2 ] || [ "$broker_regs" -ne 1 ]; then
    echo "smoke: unexpected reuse counts: miss=$misses hit=$hits put=$puts broker_regs=$broker_regs" >&2
    cat "$ERR" >&2 || true
    exit 1
fi

# After the last release the child closes its managed ID and the next open asks
# the still-live broker for a fresh registration.
exec 5<"$MNT/passthrough"
third="$(cat <&5)"
exec 5<&-
if [ "$third" != "$expected" ]; then
    echo "smoke: unexpected reopened backing bytes: $third" >&2
    cat "$ERR" >&2 || true
    exit 1
fi
if ! wait_log '^Put fh [0-9]+$' 3; then
    echo "smoke: final release callback was not observed in server log" >&2
    cat "$ERR" >&2 || true
    exit 1
fi
misses_after="$(grep -cE '^MISS! new backing id [0-9]+$' "$ERR" || true)"
broker_regs_after="$(grep -cE '^\[BROKER\] registered backing id [0-9]+$' "$ERR" || true)"
if [ "$misses_after" -ne 2 ] || [ "$broker_regs_after" -ne 2 ]; then
    echo "smoke: reopening after release did not request a fresh broker registration: miss=$misses_after broker_regs=$broker_regs_after" >&2
    cat "$ERR" >&2 || true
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
if [ -d "/proc/$BROKER_PID" ]; then
    echo "smoke: broker process $BROKER_PID survived server exit" >&2
    cat "$ERR" >&2 || true
    exit 1
fi
echo "passthrough_fork smoke passed: separate broker process, inherited device fd, concurrent reuse, backing bytes, release-close reopen, external unmount"
