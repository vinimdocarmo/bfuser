#define _GNU_SOURCE
#include <errno.h>
#include <spawn.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ioctl.h>
#include <sys/socket.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <unistd.h>

extern char **environ;

struct probe_backing_map {
    uint32_t fd;
    uint32_t flags;
    uint64_t padding;
};

/* FUSE_DEV_IOC_CLONE = _IOR(229, 0, uint32_t). */
int probe_ioctl_clone(int fd) {
    uint32_t value = 0;
    return ioctl(fd, 0x8004e500UL, &value);
}

/* FUSE_DEV_IOC_BACKING_OPEN = _IOW(229, 1, struct probe_backing_map). */
int probe_ioctl_backing_open(int fd) {
    struct probe_backing_map map = {.fd = (uint32_t)fd, .flags = 0, .padding = 0};
    return ioctl(fd, 0x4010e501UL, &map);
}

/* FUSE_DEV_IOC_BACKING_CLOSE = _IOW(229, 2, uint32_t). */
int probe_ioctl_backing_close(int fd) {
    uint32_t value = 0;
    return ioctl(fd, 0x4004e502UL, &value);
}

/*
 * Starts the mount helper with child_sock inherited at the same descriptor number,
 * clearing its close-on-exec flag only in the child, and sets _FUSE_COMMFD.
 * Returns the child pid, or -1 with errno set before exec.
 */
int probe_spawn_helper(
    const char *helper,
    const char *options,
    const char *mountpoint,
    int child_sock
) {
    char *argv[8];
    int argc = 0;
    argv[argc++] = (char *)helper;
    if (options[0] != '\0') {
        argv[argc++] = (char *)"-o";
        argv[argc++] = (char *)options;
    }
    argv[argc++] = (char *)"--";
    argv[argc++] = (char *)mountpoint;
    argv[argc] = NULL;

    char commfd[32];
    int written = snprintf(commfd, sizeof(commfd), "_FUSE_COMMFD=%d", child_sock);
    if (written <= 0 || (size_t)written >= sizeof(commfd)) {
        errno = EOVERFLOW;
        return -1;
    }

    size_t env_count = 0;
    while (environ != NULL && environ[env_count] != NULL) env_count++;
    char **envp = calloc(env_count + 2, sizeof(char *));
    if (envp == NULL) {
        errno = ENOMEM;
        return -1;
    }
    size_t out = 0;
    for (size_t i = 0; i < env_count; i++) {
        if (strncmp(environ[i], "_FUSE_COMMFD=", 13) != 0) envp[out++] = environ[i];
    }
    envp[out++] = commfd;
    envp[out] = NULL;

    posix_spawn_file_actions_t actions;
    int rc = posix_spawn_file_actions_init(&actions);
    if (rc != 0) {
        free(envp);
        errno = rc;
        return -1;
    }
    rc = posix_spawn_file_actions_adddup2(&actions, child_sock, child_sock);
    pid_t pid = 0;
    if (rc == 0) {
        rc = posix_spawnp(&pid, helper, &actions, NULL, argv, envp);
    }
    posix_spawn_file_actions_destroy(&actions);
    free(envp);
    if (rc != 0) {
        errno = rc;
        return -1;
    }
    return (int)pid;
}

/*
 * Receives one file descriptor from a connected Unix stream socket through
 * SCM_RIGHTS. Returns the descriptor or -1 with errno set.
 */
int probe_recv_fd(int sock) {
    unsigned char byte = 0;
    struct iovec iov = {.iov_base = &byte, .iov_len = sizeof(byte)};
    union {
        struct cmsghdr align;
        unsigned char bytes[CMSG_SPACE(sizeof(int))];
    } control;
    memset(&control, 0, sizeof(control));

    struct msghdr message;
    memset(&message, 0, sizeof(message));
    message.msg_iov = &iov;
    message.msg_iovlen = 1;
    message.msg_control = control.bytes;
    message.msg_controllen = sizeof(control.bytes);

    ssize_t received = 0;
    do {
        received = recvmsg(sock, &message, 0);
    } while (received < 0 && errno == EINTR);
    if (received < 0) return -1;
    if (received == 0) {
        errno = ECONNRESET;
        return -1;
    }
    if ((message.msg_flags & MSG_CTRUNC) != 0) {
        errno = EMSGSIZE;
        return -1;
    }

    for (struct cmsghdr *header = CMSG_FIRSTHDR(&message);
         header != NULL;
         header = CMSG_NXTHDR(&message, header)) {
        if (header->cmsg_level != SOL_SOCKET) continue;
        if (header->cmsg_type != SCM_RIGHTS) continue;
        if (header->cmsg_len < CMSG_LEN(sizeof(int))) {
            errno = EBADMSG;
            return -1;
        }
        int fd = -1;
        memcpy(&fd, CMSG_DATA(header), sizeof(fd));
        return fd;
    }
    errno = EBADMSG;
    return -1;
}

/*
 * Waits for the helper. Returns its exit status (128 + signal when signaled), or
 * -1 with errno set if waitpid itself fails.
 */
int probe_wait_helper(int pid) {
    int status = 0;
    pid_t waited = 0;
    do {
        waited = waitpid((pid_t)pid, &status, 0);
    } while (waited < 0 && errno == EINTR);
    if (waited < 0) return -1;
    if (WIFEXITED(status)) return WEXITSTATUS(status);
    if (WIFSIGNALED(status)) return 128 + WTERMSIG(status);
    return 129;
}
