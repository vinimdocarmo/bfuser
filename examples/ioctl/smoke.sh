#!/usr/bin/env bash
# Live smoke check for the runnable ioctl example. Requires Linux, /dev/fuse,
# Clang, and direct mount permission or a usable fusermount helper. Extra
# arguments are passed to the server, for example --auto-unmount.
# --auto-unmount and --allow-root mount with allow_other; non-root helper mounts
# need user_allow_other in /etc/fuse.conf.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd -P)"
TMP_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/bfuser-ioctl-smoke.XXXXXX")"
TMP_ROOT="$(cd "$TMP_ROOT" && pwd -P)"
BIN="$TMP_ROOT/bfuser-example-ioctl"
CLIENT="$TMP_ROOT/ioctl-client"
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

cat > "$TMP_ROOT/ioctl-client.c" <<'EOF'
#define _GNU_SOURCE
#include <errno.h>
#include <fcntl.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include <sys/ioctl.h>
#include <unistd.h>

#define FIOC_GET_SIZE 0x80084500UL
#define FIOC_SET_SIZE 0x40084501UL

static int fail(const char *message) {
    fprintf(stderr, "ioctl-client: %s: %s\n", message, strerror(errno));
    return 1;
}

int main(int argc, char **argv) {
    if (argc != 2) {
        fprintf(stderr, "usage: ioctl-client MOUNT_POINT\n");
        return 2;
    }
    char path[4096];
    if (snprintf(path, sizeof(path), "%s/fioc", argv[1]) >= (int)sizeof(path)) {
        fprintf(stderr, "ioctl-client: path too long\n");
        return 2;
    }
    int fd = open(path, O_RDWR);
    if (fd < 0) {
        return fail("open fioc");
    }
    unsigned long size = 123;
    if (ioctl(fd, FIOC_GET_SIZE, &size) != 0) {
        close(fd);
        return fail("get initial size");
    }
    if (size != 0) {
        fprintf(stderr, "ioctl-client: initial size %lu, expected 0\n", size);
        close(fd);
        return 1;
    }
    unsigned long wanted = 5;
    if (ioctl(fd, FIOC_SET_SIZE, &wanted) != 0) {
        close(fd);
        return fail("set size 5");
    }
    size = 123;
    if (ioctl(fd, FIOC_GET_SIZE, &size) != 0) {
        close(fd);
        return fail("get size 5");
    }
    if (size != wanted) {
        fprintf(stderr, "ioctl-client: size %lu, expected %lu\n", size, wanted);
        close(fd);
        return 1;
    }
    // The upstream fixture keeps the reported attribute size fixed at zero, so the
    // kernel VFS read path returns EOF even though the ioctl layer holds content.
    unsigned char content[16];
    memset(content, 0xaa, sizeof(content));
    ssize_t count = read(fd, content, sizeof(content));
    if (count != 0) {
        if (count < 0) {
            close(fd);
            return fail("read fixed-size file");
        }
        fprintf(stderr, "ioctl-client: read %zd bytes, expected EOF at zero attr size\n", count);
        close(fd);
        return 1;
    }
    unsigned long shrunk = 2;
    if (ioctl(fd, FIOC_SET_SIZE, &shrunk) != 0) {
        close(fd);
        return fail("shrink size 2");
    }
    size = 123;
    if (ioctl(fd, FIOC_GET_SIZE, &size) != 0) {
        close(fd);
        return fail("get shrunk size");
    }
    if (size != shrunk) {
        fprintf(stderr, "ioctl-client: shrunk size %lu, expected %lu\n", size, shrunk);
        close(fd);
        return 1;
    }
    errno = 0;
    unsigned long unknown = 0;
    if (ioctl(fd, 0x80084509UL, &unknown) != -1 || errno != EINVAL) {
        fprintf(stderr, "ioctl-client: unknown command did not fail EINVAL\n");
        close(fd);
        return 1;
    }
    int dir = open(argv[1], O_RDONLY | O_DIRECTORY);
    if (dir < 0) {
        close(fd);
        return fail("open mount root");
    }
    errno = 0;
    size = 0;
    if (ioctl(dir, FIOC_GET_SIZE, &size) != -1 || errno != EINVAL) {
        fprintf(stderr, "ioctl-client: root directory ioctl did not fail EINVAL\n");
        close(dir);
        close(fd);
        return 1;
    }
    close(dir);
    close(fd);
    return 0;
}
EOF

if command -v clang >/dev/null 2>&1; then
    CC=${CC:-clang}
elif command -v cc >/dev/null 2>&1; then
    CC=${CC:-cc}
else
    echo "smoke: clang or cc is required to build the disposable ioctl client" >&2
    exit 1
fi
"$CC" -std=c11 -Wall -Wextra -Werror -O2 -o "$CLIENT" "$TMP_ROOT/ioctl-client.c"

(cd "$REPO_ROOT" && blood build bfuser_example_ioctl.main -o "$BIN") >/dev/null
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

test -f "$MNT/fioc"
test "$(stat -c %s "$MNT/fioc")" = 0
"$CLIENT" "$MNT"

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
echo "ioctl smoke passed: GET_SIZE, SET_SIZE grow/shrink, fixed zero attr size, unknown command EINVAL, non-file EINVAL, external unmount"
