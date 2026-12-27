# Author examples

These are Blood ports of the in-scope upstream fuser examples at Reference
revision `b5b0f1d681914755582087bfe8b86bf754ff6509` (manifest version 0.23.0). They are
filesystem callback layers over the stable `bfuser.filesystem.Filesystem`
service, so they build and run mount-free without `/dev/fuse`, a mount helper,
or mount privileges.

The effect workflows also include author-side state updates and poll-client
formatting. Notification updates call the existing `bfuser.notifier` operations,
which encode through `bfuser.protocol.encode_notification` and hand frames to a
caller-supplied transport callback.

The runnable `hello` package at [`examples/hello`](hello/README.md) serves the
existing `Filesystem.Hello` layer through the synchronous Linux entrypoint and
includes a live smoke script exercised on Linux arm64. Other runnable entry
points, async selection, and broader live verification remain pending.

## Verify mount-free

The examples live in the package's `examples/` modules and their Blood tests run
with the normal package commands:

```sh
blood check
blood lint
blood test --skip-tag live
blood test examples/null_tests.blood
blood test examples/hello_tests.blood
blood test examples/simple_tests.blood
blood test examples/ioctl_tests.blood
blood test examples/poll_tests.blood
blood test examples/poll_client_tests.blood
blood test examples/notify_inval_inode_tests.blood
blood test examples/notify_inval_entry_tests.blood
```

## Upstream coverage

| Upstream example | Blood workflow | Verified mount-free | Pending |
| --- | --- | --- | --- |
| `hello.rs` | `examples/hello.blood` `Filesystem.Hello` with `HelloState`; runnable package `examples/hello` | `lookup`, `getattr`, `open`, `read`, and `readdir` observable replies; `hello.txt` and `stats-per-thread`; zero-padded per-worker counts; resume cookies; untouched callbacks keep defaults; synchronous mount entry point with `FsName("hello")`, `ReadOnly`, effective-UID session ownership, and independent unmount cleanup (live smoke script) | Session-thread async selection (#4, #5) and full x64/arm64 live CI evidence (#14). |
| `null.rs` | `examples/null.blood` `Filesystem.Null` | Default `ENOSYS`, `EPERM`, stateless open/opendir, release/forget, and `statfs` outcomes | Runnable mount entry point and async selection wait on #4 and #5. Live mount evidence waits on #14. |
| `simple.rs` | `examples/simple.blood` `Filesystem.Simple` with `SimpleState` | In-memory basic workflows: `lookup`, `getattr`, `setattr` for mode/owner/size/times, `access`, `create`, `mkdir`, `open`, `opendir`, `read`, `write`, `release`, `releasedir`, `readdir` with cookies, `statfs`, `unlink`, `rmdir`, and ordinary/`RENAME_NOREPLACE` `rename`; `SimpleState.new_with(true)` exercises the `--direct-io` open/opendir reply flag; unsupported callbacks stay explicit defaults | Backing `data_dir` persistence, symlink/link/mknod/tmpfile extended workflows (#9, #10, #11), xattr/locks/extended callbacks (#11), `--auto-unmount` (#6), mount-option wiring and `--n-threads`/async selection (#4, #5), and live mounting (#14). |
| `ioctl.rs` | `examples/ioctl.blood` `Filesystem.Fioc` with `FiocState` and `FIOC_GET_SIZE`/`FIOC_SET_SIZE` | `lookup`, `getattr`, `read`, `readdir`, and restricted `ioctl` replies: get size returns the 8-byte little-endian content length, set size replaces content with zeros, undersized `out_size`, short input, unknown commands, and non-file inodes return `EINVAL`; fixed `blocks = 1` and zero attr size match upstream | Runnable mount entry, FUSE 7.11+ (the 7.47 targets satisfy it), restricted-only session delivery and mount options wait on #4 and #5. Live mount evidence waits on #14. |
| `poll.rs` | `examples/poll.blood` `Filesystem.Poll` with `PollState` and `produce` | Sixteen `0`-`F` files, zero TTLs, cookie resume, single-open `EBUSY`, read-only `EACCES`, `FOPEN_DIRECT_IO`/`FOPEN_NONSEEKABLE`, draining reads, poll readiness, `PollHandle` storage, and producer ticks that send encoded `Notification.Poll` frames through `Notifier.poll`'s send seam | Runnable producer loop, `RO`/`FsName("fsel")` mount config, and the session notifier handle wait on #4 and #5. Live mount evidence waits on #14. |
| `poll_client.rs` | `examples/poll_client.blood` `selector` and `format_line` | Upstream file selectors and per-iteration ready/idle output formatting, including minimum two-digit read widths | Opening the sixteen files, setting `O_NONBLOCK`, `poll(2)`ing fds, reading from a real mount, and the 16-iteration client loop need a runnable mount entry and workspace program member (#4, #5). Live evidence waits on #14. |
| `notify_inval_inode.rs` | `examples/notify_inval_inode.blood` `Filesystem.InodeClock` with `InodeClockState` and `update_clock` | Deterministic clock content, `lookup`/`forget` lookup tracking, `getattr`, `open` with `FOPEN_KEEP_CACHE`, `read`, `readdir`, max TTL, and updates that send encoded `InvalidateInode` or `Store` frames through `Notifier.inval_inode`/`Notifier.store` only after a lookup; `Disabled` mirrors `--no-notify` | Runnable clock loop, `--update-interval`/`--no-notify`/`--notify-store` flags, `RO`/`FsName("clock")` mount config, and the session notifier handle wait on #4 and #5. Live mount evidence waits on #14. |
| `notify_inval_entry.rs` | `examples/notify_inval_entry.blood` `Filesystem.EntryClock` with `EntryClockState` and `update_name` | Deterministic timestamp filename, timeout TTL, `lookup`/`forget` lookup tracking, `getattr`, `readdir`, and updates that send encoded `InvalidateEntry` through `Notifier.inval_entry` or `ExpireEntry` through `Notifier.expire_entry`; expiry propagates `ENOTSUP` unless the notifier has `FUSE_HAS_EXPIRE_ONLY` instead of acting as a no-op | Runnable clock loop, `--timeout`/`--update-interval`/`--no-notify`/`--only-expire` flags, `RO`/`FsName("clock")` mount config, and the session notifier handle wait on #4 and #5. Live mount evidence waits on #14. |

### `simple` option scope

The upstream `simple` options map to callbacks and future session/mount work as
follows. Unsupported options are not converted into no-ops.

| Upstream option | Current status |
| --- | --- |
| `--direct-io` | `SimpleState.new_with(true)` sets `FOPEN_DIRECT_IO` on file and directory open replies. |
| `--data-dir` | Not ported; this slice keeps an in-memory tree with a deterministic logical timestamp clock instead of wall time. |
| `--n-threads`, `--async` | Wait on session core and session-thread async selection (#4). Tokio-only modes are out of scope. |
| `--auto-unmount` | Waits on mount-helper support (#6). |
| `--fsck` | Not ported; the upstream flag is accepted by the CLI but this callback slice adds no consistency checker. |
| `--suid`, `--dev`, `--idmap`, `--posix-acl`, `-o/--option` | Mount option validation exists, but wiring these options to session negotiation and mount modes waits on #4, #5, and #6. |

### `ioctl`, `poll`, and notification scope

`Filesystem.Fioc`, `Filesystem.Poll`, `Filesystem.InodeClock`, and
`Filesystem.EntryClock` override the real callbacks rather than stubbing them.
`Filesystem.Simple` still leaves `ioctl` and `poll` at the service defaults.

- `ioctl` implements only the restricted callback shape; the session still owns
  rejecting unrestricted ioctls with `ENOSYS` before dispatch. The example's
  commands use the 64-bit `usize` size on the in-scope targets.
- `poll` stores handles only when the callback receives one and wakes stored
  handles through `Notifier.poll`. Producer ticks are deterministic author
  behavior; the timer loop and `PollNotifier` pairing wait on session/mount
  ownership.
- `notify_inval_inode` updates emit invalidation or store frames after a lookup.
  `notify_inval_entry` updates emit invalidation or expiry frames after a lookup,
  and expiry keeps the notifier capability gate instead of silently succeeding.
  The `Disabled` modes mirror upstream `--no-notify` by refreshing content
  without a notification.

## Pending, not stubbed

The following upstream workflows are not runnable yet. They need live session,
notifier, mount, or backing seams, and no silent no-op effects are provided.

| Upstream workflow | Blocker |
| --- | --- |
| `async_hello` | Session-thread async adapter and selection (#4). |
| Runnable entry points for `ioctl`, `poll` + `poll_client`, `notify_inval_inode`, `notify_inval_entry` | Public mount startup and foreground session/notifier handles (#4, #5). `poll_client` also needs Linux fd open, `O_NONBLOCK`, `poll(2)`, and read client calls behind the formatting logic. Live observation waits on #14. |
| `passthrough`, `passthrough_fork` | Runnable example entry points and workspace program members (#12); backing registration and live passthrough are exercised by `linux_backing_live_tests.blood` in [P-arm64-20261227-a](../docs/parity/evidence/P-arm64-20261227-a.md). |

Runnable programs use their own workspace example package member because
examples are programs rather than library modules.
