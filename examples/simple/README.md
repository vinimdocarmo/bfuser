# Runnable simple example

`bfuser_example_simple` is a workspace package member that serves the
`bfuser.examples.simple.Filesystem.Simple` callback layer through the synchronous
or session-thread async Linux mount entrypoint. Without `--data-dir` it keeps
the current in-memory tree. With `--data-dir DIR` it serves
`Filesystem.PersistentSimple` over a durable Blood-native snapshot in `DIR`.

## Build and run

From the repository root on GNU/Linux with `/dev/fuse` and mount or helper
privileges:

```sh
blood build bfuser_example_simple.main -o /tmp/bfuser-example-simple
mkdir -p /tmp/bfuser-simple-mnt
/tmp/bfuser-example-simple --mount-point /tmp/bfuser-simple-mnt
# or: /tmp/bfuser-example-simple /tmp/bfuser-simple-mnt
# or: /tmp/bfuser-example-simple --data-dir /tmp/bfuser-simple-data /tmp/bfuser-simple-mnt
```

The program mounts with `FsName("fuser")`, the default `Owner` ACL unless
`/etc/fuse.conf` allows `user_allow_other` or `--auto-unmount` is selected, one
session worker by default, and a shared descriptor. It serves until the mount is
unmounted independently and exits after cleaning up. Default single-worker runs
keep the foreground `mount_and_serve` path; `--n-threads N` with `N > 1` or
`--clone-fd` uses the scoped background worker API and waits on the session
destroy signal before the API stops and joins the workers.

Supported flags:

- `--mount-point DIR` or positional `DIR`
- `--data-dir DIR` or `--data-dir=DIR` enables durable backing beneath `DIR`.
  The store creates `DIR` and keeps a streamed version 2 base snapshot in
  `simple-state.json` plus a bounded append-only mutation log in
  `simple-state.log`. Each mutating callback validates without touching live
  state, appends a compact effect record to the log, and applies the mutation
  to memory only after that append succeeds; a failed append answers `EIO`
  without applying the mutation, leaking handles, or corrupting the prior base
  and log. Small states are compacted after each mutation, larger states append
  until the log reaches 128 MiB or the filesystem `destroy`/unmount callback
  compacts it. Base snapshots are written through a streamed sibling temp file
  and atomic rename, record the last log sequence already included, and let
  reload ignore any older leftover records or an incomplete trailing log line
  left by an interrupted append. Normal unmount and remount replay the log when
  it has not been compacted; log writes are not fsync'd per mutation, so an
  abrupt host/power loss may lose an unflushed tail rather than being promised
  power-loss durability. On startup it removes stale
  `.simple-state.json.blood-tmp-*` files, treats unlinked open inodes as
  unlinked after restart, and refuses to overwrite a base snapshot that is
  malformed or in an unsupported format. The version 2 base stores inode
  metadata, directory entries, file contents, and symlink targets in
  Blood-native JSON with base64 byte fields, so hard links share one inode
  record and keep separate names. Existing version 1 snapshots load through a
  migration path and are rewritten as version 2 during load. The format is not
  the upstream Rust `superblock`, `inodes`, `contents`, or MessagePack layout.
  Startup takes a nonblocking exclusive OS lock on the sentinel
  `DIR/.simple-state.json.lock` before cleanup or snapshot loading and holds it
  for the mounted server's lifetime. A second server on the same `DIR` exits 1
  with an already-locked diagnostic without touching the snapshot; the sentinel
  is never deleted and the kernel releases the lock on process exit or crash.
- `--direct-io` sets `FOPEN_DIRECT_IO` on file and directory open replies
- `--async` selects `SyncFilesystem.SessionThread` with `SessionInterrupt.Live`
  instead of the synchronous adapter; Tokio runtime modes are not provided
- `--auto-unmount` passes `MountOption.AutoUnmount` and sets the `All` ACL as
  upstream `simple` does; this needs a working mount helper
- `--n-threads N` accepts any positive worker count; one worker keeps the
  foreground path, and `N > 1` runs `N` scoped workers sharing one `/dev/fuse`
  descriptor without `--clone-fd`
- `--clone-fd` selects production cloned-FD workers with `N` descriptors when
  combined with `--n-threads N` (`N > 1`); with the default one worker there are
  no extra descriptors to clone
- `--suid` and `--dev` map to `MountOption.Suid` and `MountOption.Dev`; direct
  mounts default to `nosuid,nodev`, and the selected flag clears its own default.
  The callback layer still does not implement setuid privilege negotiation or
  device-node `mknod`
- `-o OPTION` / `--option OPTION` passes `MountOption.Custom` through the
  existing mount option validation
- `-h` / `--help`

Unsupported upstream flags fail with exit code 2 instead of becoming no-ops:
`--fsck`, `--idmap`, `--posix-acl`, and verbosity flags. `--n-threads 0` and
invalid worker counts are also rejected. A permission-denied mount failure
(`EACCES`, such as a helper refusing `allow_other` when `user_allow_other` is
absent from `/etc/fuse.conf`) also exits 2, matching the pinned upstream simple
example's missing-`user_allow_other` result; other mount/serve failures exit 1.

## Smoke checks

[`smoke.sh`](smoke.sh) builds the example, mounts it, checks the expected
`nosuid`/`nodev`, selected `--suid`/`--dev`, and `/dev/fuse` descriptor count
for shared or cloned workers, creates two empty files and a regular file,
exercises write, append, read, stat, `chmod`, truncate, `mkdir`, rename,
listing, `unlink`, and `rmdir` through the real kernel, then unmounts externally
and verifies the server exits cleanly. Extra arguments go to the server:

```sh
examples/simple/smoke.sh
examples/simple/smoke.sh --direct-io
examples/simple/smoke.sh --async
examples/simple/smoke.sh --n-threads 2
examples/simple/smoke.sh --n-threads 2 --clone-fd
examples/simple/smoke.sh --n-threads 2 --clone-fd --async
examples/simple/smoke.sh --suid --dev
examples/simple/smoke.sh --auto-unmount
```

[`persistence_smoke.sh`](persistence_smoke.sh) builds the example, rejects a
second concurrent server on the same store without changing the snapshot,
writes a nested tree and metadata through `--data-dir`, unmounts, remounts and
reads it back, modifies a file through the remount, and verifies a third mount
sees the change:

```sh
examples/simple/persistence_smoke.sh
examples/simple/persistence_smoke.sh --async
```

[`symlink_smoke.sh`](symlink_smoke.sh) checks create, `readlink`, rename, and
unlink for in-memory and `--data-dir` symlinks, including target bytes across a
remount:

```sh
examples/simple/symlink_smoke.sh
examples/simple/symlink_smoke.sh --async
```

[`hardlink_smoke.sh`](hardlink_smoke.sh) checks same-directory and
cross-directory hard links, shared inode data, raw-byte names, rename, remount
persistence, and last-name cleanup:

```sh
examples/simple/hardlink_smoke.sh
examples/simple/hardlink_smoke.sh --async
```

These need Linux, `/dev/fuse`, and either direct mount permission or a working
`fusermount3`/`fusermount` helper. `--auto-unmount` sets the `All` ACL, which
mounts with `allow_other`; a non-root helper mount therefore also needs
`user_allow_other` in `/etc/fuse.conf`. They are not part of the mount-free CI
job.

## Relationship to the pinned #14 fixture

This package is not yet a drop-in for the pinned upstream `simple` fixtures used
by issue #14:

- The pinned `fuser-tests` simple smoke runs
  `simple -vvv --data-dir DATA --mount-point MNT` and checks `mount` output for
  `fuser`. This package now accepts `--data-dir` and persists its own Blood
  snapshot across mounts, but still rejects `-vvv` and does not use the upstream
  Rust store encoding.
- The pinned `fuse-xfstests/common/fuser` contract runs
  `fuser --data-dir DATA --mount-point MNT --suid` plus
  `--auto-unmount --dev [--idmap|--posix-acl] [--async]`. This package accepts
  `--data-dir`, `--auto-unmount`, `--async` (session-thread), `--suid`, and
  `--dev`, mapping the last two to `MountOption.Suid` and `MountOption.Dev`.
  It still rejects `--idmap` and `--posix-acl` rather than accepting unsupported
  ACL or idmap effects, and its callback layer still lacks setuid privilege
  negotiation and device-node `mknod`.
- The in-memory layer implements `symlink`/`readlink` with raw Unix names and
  targets, 0777 metadata, and rename/unlink compatibility, and real hard links
  that share inode data and `nlink` across directories while rejecting
  directory links with `EPERM`. It also enforces directory search permissions
  on path-prefix components, sticky-directory unlink/rmdir/rename ownership
  rules, chown owner/group/root rules including supplementary groups read from
  `/proc/<pid>/task/<pid>/status`, and owner/root/write timestamp permission
  rules. The durable snapshot stores target bytes and separate directory
  entries, migrates version 1 snapshots to version 2, and persists the same
  permission checks transactionally. It still lacks the extended simple
  callbacks and effects needed by `pjdfstest`/`xfstests`: mknod, tmpfile, xattr
  and POSIX ACL operations, locks, bmap, ioctl, poll, fallocate, lseek,
  copy_file_range, syncfs, readdirplus, statx, and durable/backing-file
  semantics. Those callbacks stay at their explicit defaults and are not
  converted into no-ops here. Symlink targets are returned verbatim for kernel
  traversal; this package does not add a userspace resolver or claim full POSIX
  symlink or hard-link coverage beyond these callback paths.

The durable `--data-dir` slice, symlink callbacks, hard-link callbacks, and
permission rules have mount-free tests and hosted Linux x64/arm64 live smoke
evidence in
[`L-sync-x64-20261227-d`](../../docs/parity/evidence/L-sync-x64-20261227-d.md)
and [`L-sync-arm64-20261227-f`](../../docs/parity/evidence/L-sync-arm64-20261227-f.md).
Local arm64 and hosted x64/arm64 pinned pjdfstest sync and session-thread async
runs pass all 2,732 assertions without upstream exclusions; see the local arm64
[`PJDFS-sync`](../../docs/parity/evidence/PJDFS-sync-arm64-20261227-b.md) and
[`PJDFS-async`](../../docs/parity/evidence/PJDFS-async-arm64-20261227-b.md)
records and the hosted
[`PJDFS-sync-x64`](../../docs/parity/evidence/PJDFS-sync-x64-20261227-a.md),
[`PJDFS-async-x64`](../../docs/parity/evidence/PJDFS-async-x64-20261227-a.md),
[`PJDFS-sync-arm64`](../../docs/parity/evidence/PJDFS-sync-arm64-20261227-c.md),
and
[`PJDFS-async-arm64`](../../docs/parity/evidence/PJDFS-async-arm64-20261227-c.md)
records. `xfstests` compatibility and canonical consumer evidence remain in #14.
