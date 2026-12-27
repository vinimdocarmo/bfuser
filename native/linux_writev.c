#define _DEFAULT_SOURCE
#include <errno.h>
#include <stddef.h>
#include <stdint.h>
#include <sys/types.h>
#include <sys/uio.h>

/*
 * Blood v0.0.25 cannot pass a `[[u8]]` slice to an extern service from package
 * code, and package code cannot take the address of a slice without std.Unsafe.
 * These two functions are the narrow bridge: each input slice produces a
 * descriptor holding its existing backing pointer, and writev receives the
 * descriptor array in one call. Payload bytes are never copied or flattened.
 */
struct bfuser_slice_ref {
    const uint8_t *data;
    size_t len;
};

struct bfuser_slice_ref bfuser_slice_ref(const uint8_t *data, size_t len) {
    struct bfuser_slice_ref ref;
    ref.data = data;
    ref.len = len;
    return ref;
}

#define BFUSER_MAX_IOVECS 1024

ssize_t bfuser_writev(int fd, const struct bfuser_slice_ref *parts, size_t count) {
    if (parts == NULL && count != 0) {
        errno = EINVAL;
        return -1;
    }
    if (count > BFUSER_MAX_IOVECS) {
        errno = EINVAL;
        return -1;
    }
    struct iovec iov[BFUSER_MAX_IOVECS];
    size_t kept = 0;
    for (size_t i = 0; i < count; i++) {
        if (parts[i].len == 0) {
            continue;
        }
        iov[kept].iov_base = (void *)parts[i].data;
        iov[kept].iov_len = parts[i].len;
        kept++;
    }
    if (kept == 0) {
        return 0;
    }
    return writev(fd, iov, (int)kept);
}
