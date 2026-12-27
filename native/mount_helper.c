#ifndef _GNU_SOURCE
#define _GNU_SOURCE
#endif
#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <spawn.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <unistd.h>

extern char **environ;

#if !defined(SOCK_CLOEXEC) || !defined(MSG_CMSG_CLOEXEC)
static int set_cloexec(int fd) {
    int flags = fcntl(fd, F_GETFD);
    if (flags < 0) return -1;
    if (fcntl(fd, F_SETFD, flags | FD_CLOEXEC) < 0) return -1;
    return 0;
}
#endif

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
    if (helper == NULL || options == NULL || mountpoint == NULL ||
        helper[0] == '\0' || mountpoint[0] == '\0' || child_sock < 0) {
        errno = EINVAL;
        return -1;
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
        return -1;
    }

    char commfd[32];
    int written = snprintf(commfd, sizeof(commfd), "_FUSE_COMMFD=%d", inherit_fd);
    if (written < 0 || (size_t)written >= sizeof(commfd)) {
        close(inherit_fd);
        errno = EOVERFLOW;
        return -1;
    }

    size_t env_count = 0;
    if (environ != NULL) {
        while (environ[env_count] != NULL) {
            if (env_count > (SIZE_MAX / sizeof(char *)) - 2) {
                close(inherit_fd);
                errno = EOVERFLOW;
                return -1;
            }
            env_count++;
        }
    }
    char **envp = calloc(env_count + 2, sizeof(char *));
    if (envp == NULL) {
        close(inherit_fd);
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
        errno = rc;
        return -1;
    }
    rc = posix_spawn_file_actions_adddup2(&actions, child_sock, inherit_fd);
    if (rc != 0) {
        posix_spawn_file_actions_destroy(&actions);
        close(inherit_fd);
        free(envp);
        errno = rc;
        return -1;
    }
    pid_t pid = 0;
    rc = posix_spawnp(&pid, helper, &actions, NULL, argv, envp);
    posix_spawn_file_actions_destroy(&actions);
    close(inherit_fd);
    free(envp);
    if (rc != 0) {
        errno = rc;
        return -1;
    }
    if (pid <= 0) {
        errno = EAGAIN;
        return -1;
    }
    return (int)pid;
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
