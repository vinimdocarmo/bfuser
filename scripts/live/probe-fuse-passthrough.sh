#!/usr/bin/env bash
# Probe the live kernel/device prerequisites for FUSE passthrough examples.
#
# Mounts a short-lived direct FUSE mount on /dev/fuse, reads the kernel INIT
# offer, checks ABI >= 7.40 and FUSE_PASSTHROUGH, then accepts passthrough with
# max_stack_depth=2 and tries FUSE_DEV_IOC_BACKING_OPEN on a disposable backing
# file under the caller's temporary directory. Exit 0 = supported, 2 = valid
# kernel/device without usable passthrough (not-applicable), 1 = probe error.
set -u

DEVICE="${BFUSER_LIVE_DEV_FUSE:-/dev/fuse}"
while [ $# -gt 0 ]; do
    case "$1" in
        --device)
            [ $# -ge 2 ] || { echo "error: --device requires a path" >&2; exit 1; }
            DEVICE=$2
            shift 2
            ;;
        -h|--help)
            cat <<'EOF'
Usage: probe-fuse-passthrough.sh [--device /dev/fuse]

Probe kernel INIT offer and FUSE_DEV_IOC_BACKING_OPEN for passthrough.
Exit 0 supported, 2 not-applicable (valid kernel without passthrough), 1 error.
EOF
            exit 0
            ;;
        *)
            echo "error: unknown argument: $1" >&2
            exit 1
            ;;
    esac
done

TMP_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/bfuser-passthrough-probe.XXXXXX")" || {
    echo "probe: result=error reason=tempdir-failed"
    exit 1
}
cleanup() {
    rm -rf "$TMP_ROOT" || true
}
trap cleanup EXIT

if command -v clang >/dev/null 2>&1; then
    CC=${CC:-clang}
elif command -v cc >/dev/null 2>&1; then
    CC=${CC:-cc}
else
    echo "probe: result=error reason=compiler-missing"
    exit 1
fi

mkdir -p "$TMP_ROOT/mnt" || {
    echo "probe: result=error reason=mountpoint-failed"
    exit 1
}
: > "$TMP_ROOT/backing" || {
    echo "probe: result=error reason=backing-failed"
    exit 1
}

cat > "$TMP_ROOT/probe.c" <<'EOF'
#define _GNU_SOURCE
#include <errno.h>
#include <fcntl.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include <sys/ioctl.h>
#include <sys/mount.h>
#include <sys/stat.h>
#include <unistd.h>

#define FUSE_INIT_EXT (1u << 30)
#define FUSE_ASYNC_READ (1u << 0)
#define FUSE_BIG_WRITES (1u << 5)
#define FUSE_PASSTHROUGH_BIT 37ULL
#define FUSE_DEV_IOC_BACKING_OPEN 0x4010e501UL
#define FUSE_DEV_IOC_BACKING_CLOSE 0x4004e502UL

struct fuse_in_header_local {
    uint32_t len;
    uint32_t opcode;
    uint64_t unique;
    uint64_t nodeid;
    uint32_t uid;
    uint32_t gid;
    uint32_t pid;
    uint32_t padding;
};

struct fuse_out_header_local {
    uint32_t len;
    int32_t error;
    uint64_t unique;
};

struct fuse_init_out_local {
    uint32_t major;
    uint32_t minor;
    uint32_t max_readahead;
    uint32_t flags;
    uint16_t max_background;
    uint16_t congestion_threshold;
    uint32_t max_write;
    uint32_t time_gran;
    uint16_t max_pages;
    uint16_t map_alignment;
    uint32_t flags2;
    uint32_t max_stack_depth;
    uint16_t request_timeout;
    uint16_t unused[11];
};

struct backing_map_local {
    int32_t fd;
    uint32_t flags;
    uint64_t padding;
};

_Static_assert(sizeof(struct fuse_in_header_local) == 40, "fuse_in_header size");
_Static_assert(sizeof(struct fuse_out_header_local) == 16, "fuse_out_header size");
_Static_assert(sizeof(struct fuse_init_out_local) == 64, "fuse_init_out size");

static int unsupported_errno(int code) {
    return code == EOPNOTSUPP || code == ENOTTY || code == EINVAL ||
           code == ELOOP || code == ENOSYS || code == ENODEV;
}

int main(int argc, char **argv) {
    setvbuf(stdout, NULL, _IOLBF, 0);
    if (argc != 4) {
        printf("probe: result=error reason=arguments\n");
        return 1;
    }
    const char *device = argv[1];
    const char *mountpoint = argv[2];
    const char *backing_path = argv[3];

    int devfd = open(device, O_RDWR | O_CLOEXEC);
    if (devfd < 0) {
        printf("probe: result=error reason=open-device errno=%d (%s)\n", errno, strerror(errno));
        return 1;
    }

    struct stat st;
    if (stat(mountpoint, &st) != 0) {
        printf("probe: result=error reason=stat-mountpoint errno=%d (%s)\n", errno, strerror(errno));
        close(devfd);
        return 1;
    }
    char data[256];
    unsigned rootmode = (unsigned)(st.st_mode & ~S_IFMT) | 040000;
    snprintf(data, sizeof(data), "fd=%d,rootmode=%o,user_id=0,group_id=0", devfd, rootmode);
    if (mount("bfuser-passthrough-probe", mountpoint, "fuse", MS_NOSUID | MS_NODEV, data) != 0) {
        printf("probe: result=error reason=mount-failed errno=%d (%s)\n", errno, strerror(errno));
        close(devfd);
        return 1;
    }

    int rc = 1;
    unsigned char buf[8192];
    ssize_t n = read(devfd, buf, sizeof(buf));
    if (n < (ssize_t)(sizeof(struct fuse_in_header_local) + 16)) {
        printf("probe: result=error reason=short-init bytes=%zd errno=%d (%s)\n", n, errno, strerror(errno));
        goto done;
    }
    struct fuse_in_header_local *in = (struct fuse_in_header_local *)buf;
    const uint32_t *init_words = (const uint32_t *)(buf + sizeof(*in));
    uint32_t init_major = init_words[0];
    uint32_t init_minor = init_words[1];
    uint32_t init_max_readahead = init_words[2];
    uint32_t init_flags = init_words[3];
    uint32_t init_flags2 = 0;
    if (init_minor >= 36 && n >= (ssize_t)(sizeof(*in) + 20)) {
        init_flags2 = init_words[4];
    }
    uint64_t offered = ((uint64_t)init_flags2 << 32) | init_flags;
    printf("probe: init_offer major=%u minor=%u flags=0x%08x flags2=0x%08x\n",
           init_major, init_minor, init_flags, init_flags2);
    int passthrough_offered = init_major == 7 && init_minor >= 40 &&
        (offered & (1ULL << FUSE_PASSTHROUGH_BIT)) != 0;
    printf("probe: fuse_passthrough_offered=%s\n", passthrough_offered ? "yes" : "no");
    if (!passthrough_offered) {
        printf("probe: result=unsupported reason=fuse_passthrough_not_offered\n");
        rc = 2;
        goto done;
    }

    unsigned char init_reply[sizeof(struct fuse_out_header_local) + sizeof(struct fuse_init_out_local)];
    memset(init_reply, 0, sizeof(init_reply));
    struct fuse_out_header_local *oh = (struct fuse_out_header_local *)init_reply;
    oh->len = (uint32_t)sizeof(init_reply);
    oh->unique = in->unique;
    struct fuse_init_out_local *reply = (struct fuse_init_out_local *)(init_reply + sizeof(*oh));
    uint32_t negotiated_minor = init_minor < 47 ? init_minor : 47;
    uint32_t reply_flags = (init_flags & (FUSE_ASYNC_READ | FUSE_BIG_WRITES | FUSE_INIT_EXT)) | FUSE_INIT_EXT;
    reply->major = 7;
    reply->minor = negotiated_minor;
    reply->max_readahead = init_max_readahead;
    reply->flags = reply_flags;
    reply->max_background = 16;
    reply->congestion_threshold = 12;
    reply->max_write = 131072;
    reply->time_gran = 1;
    reply->max_pages = 32;
    reply->map_alignment = 0;
    reply->flags2 = 1u << (FUSE_PASSTHROUGH_BIT - 32);
    reply->max_stack_depth = 2;
    reply->request_timeout = 0;
    ssize_t w = write(devfd, init_reply, sizeof(init_reply));
    if (w != (ssize_t)sizeof(init_reply)) {
        printf("probe: result=error reason=init-reply-write bytes=%zd errno=%d (%s)\n", w, errno, strerror(errno));
        goto done;
    }
    printf("probe: init_reply minor=%u flags=0x%08x flags2=0x%08x max_stack_depth=2\n",
           negotiated_minor, reply->flags, reply->flags2);

    int bfd = open(backing_path, O_RDWR | O_CREAT | O_TRUNC | O_CLOEXEC, 0600);
    if (bfd < 0) {
        printf("probe: result=error reason=open-backing errno=%d (%s)\n", errno, strerror(errno));
        goto done;
    }
    const char payload[] = "passthrough-probe";
    if (write(bfd, payload, sizeof(payload) - 1) != (ssize_t)(sizeof(payload) - 1)) {
        printf("probe: result=error reason=write-backing errno=%d (%s)\n", errno, strerror(errno));
        close(bfd);
        goto done;
    }
    struct backing_map_local map;
    memset(&map, 0, sizeof(map));
    map.fd = bfd;
    errno = 0;
    int id = ioctl(devfd, FUSE_DEV_IOC_BACKING_OPEN, &map);
    int saved = errno;
    if (id < 0) {
        printf("probe: backing_open=FAILED errno=%d (%s)\n", saved, strerror(saved));
        close(bfd);
        if (unsupported_errno(saved)) {
            printf("probe: result=unsupported reason=backing_open_errno_%d\n", saved);
            rc = 2;
        } else {
            printf("probe: result=error reason=backing_open_errno_%d\n", saved);
            rc = 1;
        }
        goto done;
    }
    printf("probe: backing_open=ok id=%d\n", id);
    uint32_t bid = (uint32_t)id;
    errno = 0;
    if (ioctl(devfd, FUSE_DEV_IOC_BACKING_CLOSE, &bid) != 0) {
        printf("probe: backing_close=failed errno=%d (%s)\n", errno, strerror(errno));
    } else {
        printf("probe: backing_close=ok\n");
    }
    close(bfd);
    printf("probe: result=supported\n");
    rc = 0;

done:
    umount2(mountpoint, MNT_DETACH);
    close(devfd);
    return rc;
}
EOF

BIN="$TMP_ROOT/probe"
if ! "$CC" -std=c11 -Wall -Wextra -Werror -O2 -o "$BIN" "$TMP_ROOT/probe.c"; then
    echo "probe: result=error reason=compile-failed"
    exit 1
fi
"$BIN" "$DEVICE" "$TMP_ROOT/mnt" "$TMP_ROOT/backing"
rc=$?
case "$rc" in
    0|2) exit "$rc" ;;
    *)
        echo "probe: result=error reason=probe-exit-$rc"
        exit 1
        ;;
esac
