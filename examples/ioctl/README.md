# Runnable ioctl example

`bfuser_example_ioctl` is a workspace package member that serves the restricted
`bfuser.examples.ioctl.Filesystem.Fioc` callback layer through the synchronous
Linux mount entrypoint. The mounted root contains one `fioc` file whose size is
controlled with the upstream restricted `FIOC_GET_SIZE` and `FIOC_SET_SIZE`
ioctls.

## Build and run

From the repository root on GNU/Linux with `/dev/fuse` and mount or helper
privileges:

```sh
blood build bfuser_example_ioctl.main -o /tmp/bfuser-example-ioctl
mkdir -p /tmp/bfuser-ioctl-mnt
/tmp/bfuser-example-ioctl --mount-point /tmp/bfuser-ioctl-mnt
# or: /tmp/bfuser-example-ioctl /tmp/bfuser-ioctl-mnt
```

The program mounts with `FsName("fuser")`, the default `Owner` ACL unless
`--auto-unmount` is selected, one session worker, and a shared descriptor. It
serves until the mount is unmounted independently and exits after cleaning up.
The `fioc` file owner uses the process's real UID and GID.

Supported flags:

- `--mount-point DIR` or positional `DIR`
- `--auto-unmount` passes `MountOption.AutoUnmount` and sets the `All` ACL as
  upstream `ioctl` does; this needs a working mount helper
- `--allow-root` selects `SessionAcl.RootAndOwner`
- `--n-threads 1` (one worker only; other counts are rejected)
- `-o OPTION` / `--option OPTION` passes `MountOption.Custom` through the
  existing mount option validation
- `-h` / `--help`

`--clone-fd`, extra workers, and unknown options fail with exit code 2 instead
of becoming no-ops.

## Smoke check

[`smoke.sh`](smoke.sh) builds the example and a disposable C client in its
temporary directory, mounts the filesystem, and exercises the real kernel
ioctl path:

- `FIOC_GET_SIZE` initially reports zero;
- `FIOC_SET_SIZE` grows author content length to five and `FIOC_GET_SIZE`
  reports five (zero-filled content bytes are covered by
  `examples/ioctl_tests.blood` because the fixed zero attribute size keeps
  kernel reads at EOF);
- the fixed upstream zero attribute size keeps a kernel read at EOF, matching
  the `fioc` fixture;
- shrinking to two bytes updates `FIOC_GET_SIZE` to two;
- an unknown request on `fioc` and `FIOC_GET_SIZE` on the root directory both
  return `EINVAL`;
- external unmount lets the server exit cleanly.

```sh
examples/ioctl/smoke.sh
examples/ioctl/smoke.sh --auto-unmount
```

It needs Linux, `/dev/fuse`, Clang or a C compiler, and either direct mount
permission or a working `fusermount3`/`fusermount` helper. `--auto-unmount` sets
the `All` ACL, which mounts with `allow_other`; a non-root helper mount
therefore also needs `user_allow_other` in `/etc/fuse.conf`. It is not part of
the mount-free CI job.

## Scope

The kernel delivers only restricted ioctl requests to the callback; the session
rejects unrestricted requests with `ENOSYS` before dispatch. The layer
implements only the upstream `fioc` commands on the `fioc` inode and returns
`EINVAL` for unknown commands and non-file inodes.
