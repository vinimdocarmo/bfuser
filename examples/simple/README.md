# Runnable simple example

`bfuser_example_simple` is a workspace package member that serves the in-memory
`bfuser.examples.simple.Filesystem.Simple` callback layer through the synchronous
or session-thread async Linux mount entrypoint. It keeps the current in-memory
tree; it is not the persistent `--data-dir` fixture from upstream.

## Build and run

From the repository root on GNU/Linux with `/dev/fuse` and mount or helper
privileges:

```sh
blood build bfuser_example_simple.main -o /tmp/bfuser-example-simple
mkdir -p /tmp/bfuser-simple-mnt
/tmp/bfuser-example-simple --mount-point /tmp/bfuser-simple-mnt
# or: /tmp/bfuser-example-simple /tmp/bfuser-simple-mnt
```

The program mounts with `FsName("fuser")`, the default `Owner` ACL unless
`/etc/fuse.conf` allows `user_allow_other` or `--auto-unmount` is selected, one
session worker, and a shared descriptor. It serves until the mount is
unmounted independently and exits after cleaning up.

Supported flags:

- `--mount-point DIR` or positional `DIR`
- `--direct-io` sets `FOPEN_DIRECT_IO` on file and directory open replies
- `--async` selects `SyncFilesystem.SessionThread` with `SessionInterrupt.Live`
  instead of the synchronous adapter; Tokio runtime modes are not provided
- `--auto-unmount` passes `MountOption.AutoUnmount` and sets the `All` ACL as
  upstream `simple` does; this needs a working mount helper
- `--n-threads 1` (one worker only; other counts are rejected)
- `-o OPTION` / `--option OPTION` passes `MountOption.Custom` through the
  existing mount option validation
- `-h` / `--help`

Unsupported upstream flags fail with exit code 2 instead of becoming no-ops:
`--data-dir`, `--fsck`, `--suid`, `--dev`, `--idmap`, `--posix-acl`,
`--clone-fd`, extra workers, and verbosity flags.

## Smoke check

[`smoke.sh`](smoke.sh) builds the example, mounts it, creates two empty files
and a regular file, exercises write, append, read, stat, `chmod`, truncate,
`mkdir`, rename, listing, `unlink`, and `rmdir` through the real kernel, then
unmounts externally and verifies the server exits cleanly. Extra arguments go
to the server:

```sh
examples/simple/smoke.sh
examples/simple/smoke.sh --direct-io
examples/simple/smoke.sh --async
examples/simple/smoke.sh --auto-unmount
```

It needs Linux, `/dev/fuse`, and either direct mount permission or a working
`fusermount3`/`fusermount` helper. `--auto-unmount` sets the `All` ACL, which
mounts with `allow_other`; a non-root helper mount therefore also needs
`user_allow_other` in `/etc/fuse.conf`. It is not part of the mount-free CI job.

## Relationship to the pinned #14 fixture

This package is not yet a drop-in for the pinned upstream `simple` fixtures used
by issue #14:

- The pinned `fuser-tests` simple smoke runs
  `simple -vvv --data-dir DATA --mount-point MNT` and checks `mount` output for
  `fuser`. This package rejects `-vvv` and `--data-dir`; its in-memory tree has
  no `superblock`, `inodes`, or `contents` backing store and does not persist
  across mounts. Its own smoke covers the `touch a`, `touch b` workflow and
  regular file behavior through supported flags.
- The pinned `fuse-xfstests/common/fuser` contract runs
  `fuser --data-dir DATA --mount-point MNT --suid` plus
  `--auto-unmount --dev [--idmap|--posix-acl] [--async]`. This package accepts
  `--auto-unmount` and `--async` (session-thread), but rejects `--data-dir`,
  `--suid`, `--dev`, `--idmap`, and `--posix-acl`.
- The in-memory layer also lacks the extended simple callbacks and effects
  needed by `pjdfstest`/`xfstests`: symlink, hard link, mknod, tmpfile, xattr
  and POSIX ACL operations, locks, bmap, ioctl, poll, fallocate, lseek,
  copy_file_range, syncfs, readdirplus, statx, and durable/backing-file
  semantics. Those callbacks stay at their explicit defaults and are not
  converted into no-ops here.

Full live-sync and live-session-thread suites, x86-64 evidence, backing
`--data-dir`, and the extended fixture compatibility remain in #14.
