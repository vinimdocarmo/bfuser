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
- `--data-dir DIR` or `--data-dir=DIR` enables durable disk-backed storage
  beneath `DIR`. Regular-file and symlink content lives in per-inode files
  under `DIR/contents/<ino>` (decimal inode number, matching the upstream
  simple idea), while inode metadata, directory entries, xattrs, and timestamps
  live in a streamed version 3 base snapshot in `simple-state.json` plus a
  bounded append-only mutation log in `simple-state.log`. Hard links share one
  inode and therefore one content file; symlink targets use that same per-inode
  content file and directory entries remain in metadata. The snapshot never
  embeds regular-file or symlink content.
  Legacy version 1 and version 2 snapshots, which stored content inline as
  base64, load through a migration path that writes the content files and
  rewrites the base as version 3.
  Each mutating callback validates against live state without touching it,
  appends an effect record to the log, then applies the mutation to metadata
  and the content file. Write records carry their payload so reload can replay
  them; disk-backed `copy_file_range` records carry only the source and
  destination ranges and stream content through a temporary staging file, so
  the log remains bounded rather than embedding copied bytes. A failed log
  append answers `EIO` without applying the mutation or changing live memory or
  content. Content application failure after an append rolls the log back when
  possible and answers `EIO` without updating metadata; bytes already written
  to a content file are not unwound, and a later load rejects a length
  mismatch. Small metadata states are compacted after each mutation, larger
  states append until the log reaches 128 MiB or the filesystem
  `destroy`/unmount callback compacts it; compaction writes the metadata-only
  snapshot and truncates the log. Normal unmount and remount replay complete
  log records when the log has not been compacted; log writes and content
  writes are not fsync'd per mutation, so an abrupt host/power loss may lose an
  unflushed tail rather than promising power-loss durability.
  Base snapshots are written through a streamed sibling temp file and atomic
  rename, record the last log sequence already included, and let reload ignore
  older leftover records or an incomplete trailing log line left by an
  interrupted append. Load verifies that every live regular file and symlink
  has a regular content file (not a symlink) whose length matches metadata,
  validates symlink targets, removes stale `.simple-state.json.blood-tmp-*`
  files, owned `.tmp-*` content temporaries and orphan numeric content entries,
  and refuses a malformed, unsupported, or missing-content store instead of
  overwriting it. Fresh initialization also removes owned numeric and `.tmp-*`
  entries already in `DIR/contents/` while leaving unrelated files alone. After
  a crash, unlinked or anonymous inodes without persisted handles are discarded
  after log replay together with their content files; during serving, the
  filesystem removes their content files when the last handle closes.
  The store owns numeric content entries and `.tmp-*` temporaries under
  `DIR/contents/`; external removal, symlink/non-regular replacement, or a
  length change of a live content file is reported as an I/O or corruption
  error, while replacing a live content file with a same-length regular file is
  not detected.
  The format is not the upstream Rust `superblock`, `inodes`, `contents`, or
  MessagePack layout.
  Startup takes an exclusive OS lock on the sentinel
  `DIR/.simple-state.json.lock` before cleanup or snapshot loading and holds it
  for the mounted server's lifetime. Acquisition retries briefly (up to two
  seconds in 20 ms steps) so a rapid remount can wait for an exiting process to
  release its lock, without ever admitting two live servers; an actual conflict
  exits 1 with an already-locked diagnostic without touching the snapshot. The
  sentinel is never deleted and the kernel releases the lock on process exit or
  crash.
  Without `--data-dir`, the callback layer keeps contents in memory as before.
  Attribute and entry replies use zero cache TTL like upstream simple so mode
  and ownership changes are immediately visible to subsequent metadata calls.
  Live serving uses wall-clock timestamps anchored to monotonic nanosecond time
  so creation, access, modification, and change times track current UTC while
  remaining monotonic; disk-backed `SEEK_DATA`/`SEEK_HOLE` skips unallocated
  backing-file extents and scans in 512-byte blocks (the advertised allocation
  size), treating an all-zero block as a hole. On mounts with caller ids,
  privilege stripping on write, truncate, chown, fallocate, and copy_file_range
  follows caller `CAP_FSETID`, file-group membership, and group-execute rules;
  idmapped and POSIX ACL mounts rely on the kernel's access and killpriv
  handling, while file capabilities are cleared on modifications that negotiate
  killpriv.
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
  The layer implements device-node `mknod` and `FUSE_HANDLE_KILLPRIV_V2`
  privilege stripping.
- `--idmap` selects `DefaultPermissions`, the `All` ACL, and negotiates
  `FUSE_ALLOW_IDMAP`; initial capability refusal ends serving instead of mounting
  without the requested behavior.
- `--posix-acl` negotiates `FUSE_POSIX_ACL` and `FUSE_DONT_MASK` with kernel-side
  access checks, storing and inheriting POSIX access/default ACL xattrs.
- Every mount requests `FUSE_DONT_MASK` when the kernel offers it, so the
  filesystem applies the umask itself and stored default ACLs still control
  creation modes on main and idmapped mounts without `FUSE_POSIX_ACL`;
  inherited access ACL xattrs are stored only with `--posix-acl`.
- `-o OPTION` / `--option OPTION` passes `MountOption.Custom` through the
  existing mount option validation
- `-h` / `--help`

Unsupported upstream flags fail with exit code 2 instead of becoming no-ops:
`--fsck` and verbosity flags. `--n-threads 0` and invalid worker counts are
also rejected. A permission-denied mount failure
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
  `--dev`, mapping the last two to `MountOption.Suid` and `MountOption.Dev`,
  and accepts `--idmap`/`--posix-acl` with the negotiated kernel capability and
  ACL/default-permission behavior.
- The in-memory layer implements raw-byte `symlink`/`readlink`, hard links sharing
  inode data and `nlink` across directories, directory search and sticky
  permissions, chown/supplementary-group rules, timestamp rules, `mknod`,
  `tmpfile`, `statx`, `fallocate` (except collapse/insert ranges), `lseek`,
  `copy_file_range`, `flush`/`fsync`/`fsyncdir`/`syncfs`, `readdirplus`, and
  `user.*`/POSIX ACL xattrs with access/default inheritance. The durable log,
  version 3 metadata snapshots, and per-inode content files persist these
  mutations with EIO rollback, and legacy version 1/2 snapshots migrate to the
  disk-backed format.
- Remaining gaps are locks, bmap, ioctl, poll, immutable/append-only flags,
  backing-file block accounting for sparse files, and complete upstream example
  parity.
  Those callbacks remain explicit defaults rather than no-ops. Symlink targets
  are returned verbatim for kernel traversal.

The durable `--data-dir` slice, symlink callbacks, hard-link callbacks, and
permission rules have mount-free tests and hosted Linux x64/arm64 live smoke
evidence in
[`L-sync-x64-20261227-f`](../../docs/parity/evidence/L-sync-x64-20261227-f.md)
and [`L-sync-arm64-20261227-h`](../../docs/parity/evidence/L-sync-arm64-20261227-h.md).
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
records. Bounded arm64 xfstests subsets at `9478429` are recorded in
[`XFSTESTS-subset-arm64-20261227-a`](../../docs/parity/evidence/XFSTESTS-subset-arm64-20261227-a.md):
targeted main executed passes 001/004/008/013/020/037/075 (sync also `Not run`
012/032 for fiemap), ACL 9/9, idmap 696/697/698 pass with 644/689
environment-limited, and pjdfstest sync/async still passes 205 files/2,732
assertions each. Final arm64 full three-phase runs at code `bd0eb9f`/integration
`775654b` are recorded in
[`XFSTESTS-sync-arm64-20261227-e`](../../docs/parity/evidence/XFSTESTS-sync-arm64-20261227-e.md)
and
[`XFSTESTS-async-arm64-20261227-e`](../../docs/parity/evidence/XFSTESTS-async-arm64-20261227-e.md):
main reports only environment-limited `generic/633` (`563` not run with reasons,
`58` expunged; `generic/696`/`697` pass), ACL reports `Passed all 15 tests`,
and idmapped passes `generic/656`/`698` with `633`/`644`/`689` environment-limited
and `696`/`697` failing only on upstream linuxkit kernel O_TMPFILE EOVERFLOW
(`539dce114465`); `generic/699` not run. Runner exit remains 1 from those
environment/upstream-kernel limitations. The newly bound `run-live-xfstests.sh`
runner reproduces both variants on local arm64 at `b883ad7` and records every
`Not run`/excluded outcome separately as non-pass
([sync a](../../docs/parity/evidence/XFSTESTS-sync-arm64-20261230-a.md),
[async a](../../docs/parity/evidence/XFSTESTS-async-arm64-20261230-a.md));
hosted x86-64/arm64 rerun was queued during the GitHub Actions incident and
canonical consumer evidence remains in #14.
