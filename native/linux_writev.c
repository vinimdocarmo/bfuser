/*
 * Native writev bridge for the Blood FFI boundary.
 *
 * Blood v0.0.27 cannot pass a `[[u8]]` slice to an extern service from package
 * code and cannot take the address of a slice without std.Unsafe. Each input
 * slice therefore becomes a descriptor referencing its existing backing bytes,
 * and bfuser_writev gathers the descriptors into one writev call. Payload bytes
 * are never copied or flattened.
 */
#define _DEFAULT_SOURCE
#include <assert.h>
#include <errno.h>
#include <limits.h>
#include <stddef.h>
#include <stdint.h>
#include <sys/types.h>
#include <sys/uio.h>

struct bfuser_slice_ref {
    const uint8_t *data;
    size_t len;
};

/* Matches Blood's repr(C) NativeSlice and the i64 result on both Linux targets. */
_Static_assert(sizeof(void *) == sizeof(uint64_t), "NativeSlice pointer width");
_Static_assert(sizeof(size_t) == sizeof(uint64_t), "NativeSlice length width");
_Static_assert(offsetof(struct bfuser_slice_ref, len) == sizeof(uint64_t), "NativeSlice layout");
_Static_assert(sizeof(struct bfuser_slice_ref) == 2 * sizeof(uint64_t), "NativeSlice size");
_Static_assert(sizeof(ssize_t) == sizeof(int64_t), "writev result width");

/* ABI bound: must match bfuser.protocol.MAX_IOVECS (1024). */
#define BFUSER_MAX_IOVECS 1024

struct bfuser_slice_ref bfuser_slice_ref(const uint8_t *data, size_t len) {
    struct bfuser_slice_ref ref;
    ref.data = data;
    ref.len = len;
    return ref;
}

/*
 * External bad arguments are operational errors, not internal invariant
 * violations, so they return -1 with EINVAL instead of asserting.
 */
static int validate_writev_args(const struct bfuser_slice_ref *parts,
                                size_t count) {
    if (parts == NULL) {
        if (count != 0) {
            errno = EINVAL;
            return -1;
        }
    }
    if (count > (size_t)BFUSER_MAX_IOVECS) {
        errno = EINVAL;
        return -1;
    }
    return 0;
}

/*
 * Copy non-empty slice descriptors into `iov`. The returned count is bounded by
 * both `count` and BFUSER_MAX_IOVECS so the later cast to int is checked.
 */
static size_t gather_iovecs(const struct bfuser_slice_ref *parts, size_t count,
                            struct iovec *iov) {
    assert(count <= (size_t)BFUSER_MAX_IOVECS);
    if (count != 0) {
        assert(parts != NULL);
    }
    assert(iov != NULL);

    size_t kept = 0;
    for (size_t i = 0; i < count; i++) {
        assert(kept <= i);
        if (parts[i].len == 0) {
            continue;
        }
        assert(kept < (size_t)BFUSER_MAX_IOVECS);
        /* writev only reads from iov_base; the cast matches the POSIX ABI. */
        iov[kept].iov_base = (void *)parts[i].data;
        iov[kept].iov_len = parts[i].len;
        kept++;
    }
    assert(kept <= count);
    assert(kept <= (size_t)BFUSER_MAX_IOVECS);
    return kept;
}

/*
 * Write `parts[0..count]` to `fd` in one writev call, skipping empty parts.
 * Returns the byte count, or 0 if every part is empty. Partial writes and
 * syscall errors (including EINTR) are returned unchanged; the caller owns
 * retry policy.
 */
ssize_t bfuser_writev(int fd, const struct bfuser_slice_ref *parts,
                      size_t count) {
    if (validate_writev_args(parts, count) != 0) {
        return -1;
    }
    assert(count <= (size_t)BFUSER_MAX_IOVECS);
    if (count != 0) {
        assert(parts != NULL);
    }

    struct iovec iov[BFUSER_MAX_IOVECS];
    size_t kept = gather_iovecs(parts, count, iov);
    if (kept == 0) {
        return 0;
    }
    assert(kept <= (size_t)BFUSER_MAX_IOVECS);
    assert(kept <= (size_t)INT_MAX);
    int iov_count = (int)kept;
    return writev(fd, iov, iov_count);
}
