#ifndef _GNU_SOURCE
#define _GNU_SOURCE
#endif
#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <poll.h>
#include <pthread.h>
#include <spawn.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>

extern char **environ;

#if !defined(SOCK_CLOEXEC) || !defined(MSG_CMSG_CLOEXEC) || !defined(O_CLOEXEC)
static int set_cloexec(int fd) {
    int flags = fcntl(fd, F_GETFD);
    if (flags < 0) return -1;
    if (fcntl(fd, F_SETFD, flags | FD_CLOEXEC) < 0) return -1;
    return 0;
}
#endif

struct bfuser_spawned_helper {
    int32_t pid;
    int32_t stdout_fd;
    int32_t stderr_fd;
};

struct bfuser_captured_output {
    uint64_t stdout_len;
    uint64_t stderr_len;
    int32_t status;
    int32_t stdout_truncated;
    int32_t stderr_truncated;
};

/*
 * Creates a connected Unix stream socket pair with close-on-exec set on both
 * ends. Writes the child and parent descriptors to pair[0] and pair[1] only on
 * success.
 */
int bfuser_mount_helper_socket_pair(int pair[2]) {
    if (pair == NULL) {
        errno = EINVAL;
        return -1;
    }
    int fds[2] = {-1, -1};
#ifdef SOCK_CLOEXEC
    if (socketpair(AF_UNIX, SOCK_STREAM | SOCK_CLOEXEC, 0, fds) != 0) {
        return -1;
    }
#else
    if (socketpair(AF_UNIX, SOCK_STREAM, 0, fds) != 0) {
        return -1;
    }
    if (set_cloexec(fds[0]) != 0 || set_cloexec(fds[1]) != 0) {
        int saved = errno;
        close(fds[0]);
        close(fds[1]);
        errno = saved;
        return -1;
    }
#endif
    pair[0] = fds[0];
    pair[1] = fds[1];
    return 0;
}

static int make_cloexec_pipe(int fds[2]) {
    fds[0] = -1;
    fds[1] = -1;
#if defined(__linux__) && defined(O_CLOEXEC)
    if (pipe2(fds, O_CLOEXEC) != 0) {
        return -1;
    }
#else
    if (pipe(fds) != 0) {
        return -1;
    }
    if (set_cloexec(fds[0]) != 0 || set_cloexec(fds[1]) != 0) {
        int saved = errno;
        close(fds[0]);
        close(fds[1]);
        fds[0] = -1;
        fds[1] = -1;
        errno = saved;
        return -1;
    }
#endif
    return 0;
}

static int spawn_helper_common(
    const char *helper,
    const char *options,
    const char *mountpoint,
    int child_sock,
    int capture_output,
    struct bfuser_spawned_helper *spawned
) {
    if (helper == NULL || options == NULL || mountpoint == NULL ||
        helper[0] == '\0' || mountpoint[0] == '\0' || child_sock < 0) {
        errno = EINVAL;
        return -1;
    }
    if (spawned != NULL) {
        spawned->pid = -1;
        spawned->stdout_fd = -1;
        spawned->stderr_fd = -1;
    }

    int stdout_pipe[2] = {-1, -1};
    int stderr_pipe[2] = {-1, -1};
    if (capture_output) {
        if (make_cloexec_pipe(stdout_pipe) != 0) {
            return -1;
        }
        if (make_cloexec_pipe(stderr_pipe) != 0) {
            int saved = errno;
            close(stdout_pipe[0]);
            close(stdout_pipe[1]);
            errno = saved;
            return -1;
        }
    }

    char *argv[6];
    int argc = 0;
    argv[argc++] = (char *)helper;
    if (options[0] != '\0') {
        argv[argc++] = (char *)"-o";
        argv[argc++] = (char *)options;
    }
    argv[argc++] = (char *)"--";
    argv[argc++] = (char *)mountpoint;
    argv[argc] = NULL;

    int inherit_fd = fcntl(child_sock, F_DUPFD_CLOEXEC, 3);
    if (inherit_fd < 0) {
        int saved = errno;
        if (capture_output) {
            close(stdout_pipe[0]);
            close(stdout_pipe[1]);
            close(stderr_pipe[0]);
            close(stderr_pipe[1]);
        }
        errno = saved;
        return -1;
    }

    char commfd[32];
    int written = snprintf(commfd, sizeof(commfd), "_FUSE_COMMFD=%d", inherit_fd);
    if (written < 0 || (size_t)written >= sizeof(commfd)) {
        int saved = (written < 0) ? EIO : EOVERFLOW;
        close(inherit_fd);
        if (capture_output) {
            close(stdout_pipe[0]);
            close(stdout_pipe[1]);
            close(stderr_pipe[0]);
            close(stderr_pipe[1]);
        }
        errno = saved;
        return -1;
    }

    size_t env_count = 0;
    if (environ != NULL) {
        while (environ[env_count] != NULL) {
            if (env_count > (SIZE_MAX / sizeof(char *)) - 2) {
                close(inherit_fd);
                if (capture_output) {
                    close(stdout_pipe[0]);
                    close(stdout_pipe[1]);
                    close(stderr_pipe[0]);
                    close(stderr_pipe[1]);
                }
                errno = EOVERFLOW;
                return -1;
            }
            env_count++;
        }
    }
    char **envp = calloc(env_count + 2, sizeof(char *));
    if (envp == NULL) {
        close(inherit_fd);
        if (capture_output) {
            close(stdout_pipe[0]);
            close(stdout_pipe[1]);
            close(stderr_pipe[0]);
            close(stderr_pipe[1]);
        }
        errno = ENOMEM;
        return -1;
    }
    static const char commfd_prefix[] = "_FUSE_COMMFD=";
    size_t out = 0;
    for (size_t i = 0; i < env_count; i++) {
        if (strncmp(environ[i], commfd_prefix, sizeof(commfd_prefix) - 1) != 0) {
            envp[out++] = environ[i];
        }
    }
    envp[out++] = commfd;
    envp[out] = NULL;

    posix_spawn_file_actions_t actions;
    int rc = posix_spawn_file_actions_init(&actions);
    if (rc != 0) {
        close(inherit_fd);
        free(envp);
        if (capture_output) {
            close(stdout_pipe[0]);
            close(stdout_pipe[1]);
            close(stderr_pipe[0]);
            close(stderr_pipe[1]);
        }
        errno = rc;
        return -1;
    }
    rc = posix_spawn_file_actions_adddup2(&actions, child_sock, inherit_fd);
    if (rc == 0 && capture_output) {
        rc = posix_spawn_file_actions_adddup2(&actions, stdout_pipe[1], STDOUT_FILENO);
    }
    if (rc == 0 && capture_output) {
        rc = posix_spawn_file_actions_addclose(&actions, stdout_pipe[1]);
    }
    if (rc == 0 && capture_output) {
        rc = posix_spawn_file_actions_adddup2(&actions, stderr_pipe[1], STDERR_FILENO);
    }
    if (rc == 0 && capture_output) {
        rc = posix_spawn_file_actions_addclose(&actions, stderr_pipe[1]);
    }
    pid_t pid = 0;
    if (rc == 0) {
        rc = posix_spawnp(&pid, helper, &actions, NULL, argv, envp);
    }
    posix_spawn_file_actions_destroy(&actions);
    close(inherit_fd);
    free(envp);
    if (capture_output) {
        close(stdout_pipe[1]);
        close(stderr_pipe[1]);
    }
    if (rc != 0) {
        if (capture_output) {
            close(stdout_pipe[0]);
            close(stderr_pipe[0]);
        }
        errno = rc;
        return -1;
    }
    if (pid <= 0) {
        if (capture_output) {
            close(stdout_pipe[0]);
            close(stderr_pipe[0]);
        }
        errno = EAGAIN;
        return -1;
    }
    if (capture_output) {
        if (spawned == NULL) {
            close(stdout_pipe[0]);
            close(stderr_pipe[0]);
            errno = EINVAL;
            return -1;
        }
        spawned->pid = (int32_t)pid;
        spawned->stdout_fd = stdout_pipe[0];
        spawned->stderr_fd = stderr_pipe[0];
    }
    return (int)pid;
}

/*
 * Starts the mount helper with child_sock inherited only by the child and sets
 * _FUSE_COMMFD to that descriptor number without mutating the parent
 * environment. A parent-only close-on-exec duplicate reserves a fresh descriptor
 * number; posix_spawn_file_actions_adddup2 copies child_sock onto it and clears
 * close-on-exec only in the child across Linux and macOS.
 * Returns the child pid, or -1 with errno set before exec.
 */
int bfuser_mount_helper_spawn(
    const char *helper,
    const char *options,
    const char *mountpoint,
    int child_sock
) {
    return spawn_helper_common(helper, options, mountpoint, child_sock, 0, NULL);
}

/*
 * As bfuser_mount_helper_spawn, and gives the child stdout and stderr pipes so
 * the parent can drain or capture helper diagnostics. The caller owns the two
 * returned read descriptors.
 */
int bfuser_mount_helper_spawn_captured(
    const char *helper,
    const char *options,
    const char *mountpoint,
    int child_sock,
    struct bfuser_spawned_helper *spawned
) {
    return spawn_helper_common(helper, options, mountpoint, child_sock, 1, spawned);
}

/*
 * Reads at most one chunk from a helper output pipe without blocking. Returns
 * the byte count, or 0 when no bytes are ready or the read fails; the caller
 * does not need the error because this only forwards diagnostics.
 */
int64_t bfuser_mount_helper_drain_nonblocking(int fd, unsigned char *buf, size_t cap) {
    if (fd < 0 || buf == NULL || cap == 0) {
        return 0;
    }
    int flags = fcntl(fd, F_GETFL);
    if (flags < 0) {
        return 0;
    }
    if (fcntl(fd, F_SETFL, flags | O_NONBLOCK) < 0) {
        return 0;
    }
    ssize_t n = read(fd, buf, cap);
    if (n <= 0) {
        return 0;
    }
    return (int64_t)n;
}

/*
 * Waits for the helper while draining its stdout and stderr pipes so a large
 * diagnostic cannot fill a pipe and block the child before exit. Each output
 * is copied into its caller-provided buffer, capped and flagged when longer.
 * Returns 0 after waitpid succeeds, or -1 with errno set if waitpid itself
 * fails. The caller still owns and closes both read descriptors.
 */
int bfuser_mount_helper_wait_captured(
    int pid,
    int stdout_fd,
    int stderr_fd,
    unsigned char *stdout_buf,
    size_t stdout_cap,
    unsigned char *stderr_buf,
    size_t stderr_cap,
    struct bfuser_captured_output *out
) {
    if (pid <= 0 || stdout_fd < 0 || stderr_fd < 0 || out == NULL ||
        (stdout_cap > 0 && stdout_buf == NULL) ||
        (stderr_cap > 0 && stderr_buf == NULL)) {
        errno = EINVAL;
        return -1;
    }
    memset(out, 0, sizeof(*out));

    int fds[2] = {stdout_fd, stderr_fd};
    unsigned char *buffers[2] = {stdout_buf, stderr_buf};
    size_t caps[2] = {stdout_cap, stderr_cap};
    size_t stored[2] = {0, 0};
    int truncated[2] = {0, 0};
    for (int i = 0; i < 2; i++) {
        int flags = fcntl(fds[i], F_GETFL);
        if (flags >= 0) {
            (void)fcntl(fds[i], F_SETFL, flags | O_NONBLOCK);
        }
    }

    int status = 0;
    int child_done = 0;
    int result = 0;
    while (!child_done || fds[0] >= 0 || fds[1] >= 0) {
        if (!child_done) {
            pid_t waited = waitpid((pid_t)pid, &status, WNOHANG);
            if (waited == (pid_t)pid) {
                child_done = 1;
            } else if (waited < 0 && errno != EINTR) {
                result = -1;
                break;
            }
        }

        struct pollfd pfds[2];
        nfds_t nfds = 0;
        int map[2] = {-1, -1};
        for (int i = 0; i < 2; i++) {
            if (fds[i] >= 0) {
                pfds[nfds].fd = fds[i];
                pfds[nfds].events = POLLIN;
                pfds[nfds].revents = 0;
                map[nfds] = i;
                nfds++;
            }
        }
        if (nfds > 0) {
            int rc = poll(pfds, nfds, child_done ? 0 : 10);
            if (rc < 0) {
                if (errno == EINTR) {
                    continue;
                }
                result = -1;
                break;
            }
            for (nfds_t p = 0; p < nfds; p++) {
                if (pfds[p].revents == 0) {
                    continue;
                }
                int which = map[p];
                unsigned char scratch[4096];
                for (;;) {
                    ssize_t n = read(fds[which], scratch, sizeof(scratch));
                    if (n == 0) {
                        fds[which] = -1;
                        break;
                    }
                    if (n < 0) {
                        if (errno == EINTR) {
                            continue;
                        }
                        if (errno == EAGAIN || errno == EWOULDBLOCK) {
                            break;
                        }
                        fds[which] = -1;
                        break;
                    }
                    size_t count = (size_t)n;
                    size_t room = caps[which] > stored[which] ? caps[which] - stored[which] : 0;
                    size_t copy = count < room ? count : room;
                    if (copy > 0) {
                        memcpy(buffers[which] + stored[which], scratch, copy);
                        stored[which] += copy;
                    }
                    if (copy < count) {
                        truncated[which] = 1;
                    }
                    if ((pfds[p].revents & POLLHUP) != 0 && count == 0) {
                        fds[which] = -1;
                        break;
                    }
                }
            }
        } else if (!child_done) {
            struct timespec pause = {0, 1000000};
            nanosleep(&pause, NULL);
        }
    }

    if (result != 0) {
        return -1;
    }
    out->stdout_len = (uint64_t)stored[0];
    out->stderr_len = (uint64_t)stored[1];
    out->stdout_truncated = truncated[0];
    out->stderr_truncated = truncated[1];
    if (WIFEXITED(status)) {
        out->status = WEXITSTATUS(status);
    } else if (WIFSIGNALED(status)) {
        out->status = 128 + WTERMSIG(status);
    } else {
        out->status = 129;
    }
    return 0;
}

struct bfuser_reap_args {
    pid_t pid;
};

static void *reap_helper_main(void *arg) {
    struct bfuser_reap_args args = *(struct bfuser_reap_args *)arg;
    free(arg);
    int status = 0;
    while (waitpid(args.pid, &status, 0) < 0 && errno == EINTR) {
    }
    return NULL;
}

/*
 * Reaps a helper on a detached thread, matching the upstream watcher drop
 * behavior: closing the handoff socket first asks an AutoUnmount helper to
 * exit, and waiting on this thread keeps teardown from blocking on it.
 */
int bfuser_mount_helper_reap_async(int pid) {
    if (pid <= 0) {
        errno = EINVAL;
        return -1;
    }
    struct bfuser_reap_args *args = malloc(sizeof(*args));
    if (args == NULL) {
        errno = ENOMEM;
        return -1;
    }
    args->pid = (pid_t)pid;
    pthread_attr_t attr;
    int rc = pthread_attr_init(&attr);
    if (rc != 0) {
        free(args);
        errno = rc;
        return -1;
    }
    rc = pthread_attr_setdetachstate(&attr, PTHREAD_CREATE_DETACHED);
    pthread_t thread;
    if (rc == 0) {
        rc = pthread_create(&thread, &attr, reap_helper_main, args);
    }
    pthread_attr_destroy(&attr);
    if (rc != 0) {
        free(args);
        errno = rc;
        return -1;
    }
    return 0;
}

/*
 * Receives exactly one file descriptor from a connected Unix stream socket
 * through SCM_RIGHTS. The returned descriptor is close-on-exec. Any descriptors
 * received on a failing call are closed before returning, and the call retries
 * recvmsg when interrupted by EINTR.
 */
int bfuser_mount_helper_recv_fd(int sock) {
    if (sock < 0) {
        errno = EBADF;
        return -1;
    }

    unsigned char byte = 0;
    struct iovec iov;
    iov.iov_base = &byte;
    iov.iov_len = 1;

    union {
        struct cmsghdr align;
        unsigned char bytes[CMSG_SPACE(sizeof(int) * 2)];
    } control;
    memset(&control, 0, sizeof(control));

    struct msghdr message;
    memset(&message, 0, sizeof(message));
    message.msg_iov = &iov;
    message.msg_iovlen = 1;
    message.msg_control = control.bytes;
    message.msg_controllen = (socklen_t)sizeof(control.bytes);

    int flags = 0;
#ifdef MSG_CMSG_CLOEXEC
    flags |= MSG_CMSG_CLOEXEC;
#endif
    ssize_t received = 0;
    do {
        received = recvmsg(sock, &message, flags);
    } while (received < 0 && errno == EINTR);
    if (received < 0) {
        return -1;
    }
    if (received == 0) {
        errno = ECONNRESET;
        return -1;
    }

    int received_fds[2] = {-1, -1};
    size_t fd_count = 0;
    int error = 0;
    for (struct cmsghdr *header = CMSG_FIRSTHDR(&message);
         header != NULL;
         header = CMSG_NXTHDR(&message, header)) {
        if (header->cmsg_level != SOL_SOCKET || header->cmsg_type != SCM_RIGHTS) {
            continue;
        }
        if (header->cmsg_len < CMSG_LEN(sizeof(int))) {
            if (error == 0) error = EBADMSG;
            continue;
        }
        size_t payload = (size_t)(header->cmsg_len - CMSG_LEN(0));
        if (payload % sizeof(int) != 0) {
            if (error == 0) error = EBADMSG;
        }
        size_t count = payload / sizeof(int);
        if (count == 0 && error == 0) {
            error = EBADMSG;
        }
        for (size_t i = 0; i < count; i++) {
            int fd = -1;
            memcpy(&fd, CMSG_DATA(header) + i * sizeof(int), sizeof(fd));
            if (fd < 0) {
                if (error == 0) error = EBADMSG;
                continue;
            }
            if (fd_count < 2) {
                received_fds[fd_count++] = fd;
            } else {
                close(fd);
                if (error == 0) error = EBADMSG;
            }
        }
    }
    if ((message.msg_flags & MSG_CTRUNC) != 0) {
        error = EMSGSIZE;
    }
    if (error == 0 && fd_count != 1) {
        error = EBADMSG;
    }
    if (error != 0) {
        for (size_t i = 0; i < fd_count; i++) {
            if (received_fds[i] >= 0) close(received_fds[i]);
        }
        errno = error;
        return -1;
    }

    int fd = received_fds[0];
#ifndef MSG_CMSG_CLOEXEC
    if (set_cloexec(fd) != 0) {
        int saved = errno;
        close(fd);
        errno = saved;
        return -1;
    }
#endif
    return fd;
}

/*
 * Waits for the helper. Returns its exit status (128 + signal when signaled), or
 * -1 with errno set if waitpid itself fails. Rejects nonpositive pids so it
 * cannot reap an unrelated child.
 */
int bfuser_mount_helper_wait(int pid) {
    if (pid <= 0) {
        errno = EINVAL;
        return -1;
    }
    int status = 0;
    pid_t waited = 0;
    do {
        waited = waitpid((pid_t)pid, &status, 0);
    } while (waited < 0 && errno == EINTR);
    if (waited < 0) {
        return -1;
    }
    if (waited != (pid_t)pid) {
        errno = ECHILD;
        return -1;
    }
    if (WIFEXITED(status)) {
        return WEXITSTATUS(status);
    }
    if (WIFSIGNALED(status)) {
        return 128 + WTERMSIG(status);
    }
    return 129;
}
