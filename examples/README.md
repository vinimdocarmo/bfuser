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
existing `Filesystem.Hello` layer through the synchronous or session-thread
async Linux entrypoint and includes live smoke scripts. The runnable
[`simple`](simple/README.md) and [`null`](null/README.md) packages serve their
existing callback layers with live smoke scripts. The effect packages
[`ioctl`](ioctl/README.md), [`poll`](poll/README.md),
[`poll_client`](poll_client/README.md),
[`notify_inval_inode`](notify_inval_inode/README.md), and
[`notify_inval_entry`](notify_inval_entry/README.md) serve the effect layers
with live client/notification smokes. `examples/ioctl` uses the shared
`bfuser.linux.mount_and_serve` entrypoint; the poll and notification packages
reuse the mount, transport, session, and unmount pieces directly so they retain
the mounted descriptor for notifier callback frames. Backing workflows remain
pending. The `simple` package persists a Blood-native tree in `--data-dir`
mode but does not yet satisfy the pinned xfstests fixture contract.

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
blood test examples/simple_store_tests.blood
blood test examples/ioctl_tests.blood
blood test examples/poll_tests.blood
blood test examples/poll_client_tests.blood
blood test examples/notify_inval_inode_tests.blood
blood test examples/notify_inval_entry_tests.blood
blood test examples/hello_cli_tests.blood
blood test examples/null_cli_tests.blood
blood test examples/simple_cli_tests.blood
blood test examples/ioctl_cli_tests.blood
blood test examples/poll_cli_tests.blood
blood test examples/notify_inval_inode_cli_tests.blood
blood test examples/notify_inval_entry_cli_tests.blood
```

## Upstream coverage

| Upstream example | Blood workflow | Verified mount-free | Pending |
| --- | --- | --- | --- |
| `hello.rs` | `examples/hello.blood` `Filesystem.Hello` with `HelloState`; runnable package `examples/hello` | `lookup`, `getattr`, `open`, `read`, and `readdir` observable replies; `hello.txt` and `stats-per-thread` with one zero-padded line per configured worker; resume cookies; untouched callbacks keep defaults; synchronous and session-thread async (`--async`) mount entrypoints with `FsName("hello")`, `ReadOnly`, effective-UID session ownership, common mount flags, `--n-threads N`, `--clone-fd`, foreground single-worker and scoped shared/cloned background workers, and independent unmount cleanup (live smoke scripts) | Separate `async_hello` package and Tokio-owned runtime; full x64/arm64 live CI evidence (#14). |
| `null.rs` | `examples/null.blood` `Filesystem.Null`; runnable package `examples/null` | Default `ENOSYS`, `EPERM`, stateless open/opendir, release/forget, and `statfs` outcomes; common-flag synchronous mount entry point with foreground single-worker and scoped shared/cloned background workers (`--n-threads N`, `--clone-fd`) and mount smoke (mount appears, default lookup refused, external unmount) | Full x64/arm64 live CI evidence (#14). |
| `simple.rs` | [`examples/simple`](simple/README.md), `Filesystem.Simple` and `Filesystem.PersistentSimple` | Basic file and directory operations, raw-byte symlinks, mode/owner/size/time updates, resumable directory listings, and regular or `RENAME_NOREPLACE` rename. Sync and session-thread launchers support direct I/O, AutoUnmount, custom options, an exclusive `--data-dir` with atomic snapshots and persisted symlink targets, `--n-threads N` foreground/scoped shared workers, `--clone-fd` cloned workers, and actual `--suid`/`--dev` mount-option mapping verified in mount options; smoke checks descriptor topology and mount flags. | Hard links and other extended POSIX callbacks, `--idmap`/`--posix-acl`, `--fsck`, `-v` verbosity, and full pinned-suite compatibility (#14). |
| `ioctl.rs` | `examples/ioctl.blood` `Filesystem.Fioc` with `FiocState` and `FIOC_GET_SIZE`/`FIOC_SET_SIZE`; runnable package `examples/ioctl` | `lookup`, `getattr`, `read`, `readdir`, and restricted `ioctl` replies: get size returns the 8-byte little-endian content length, set size replaces content with zeros, undersized `out_size`, short input, unknown commands, and non-file inodes return `EINVAL`; fixed `blocks = 1` and zero attr size match upstream; common-flag synchronous mount entry and live smoke with disposable C client: GET_SIZE/SET_SIZE grow/shrink, fixed zero attr size/read EOF, unknown/non-file EINVAL, external unmount, `--auto-unmount` | Unrestricted-ioctl `ENOSYS` pre-dispatch fault and x86-64 live CI evidence (#14). |
| `poll.rs` | `examples/poll.blood` `Filesystem.Poll` with `PollState` and `produce`; runnable package `examples/poll` | Sixteen `0`-`F` files, zero TTLs, cookie resume, single-open `EBUSY`, read-only `EACCES`, `FOPEN_DIRECT_IO`/`FOPEN_NONSEEKABLE`, draining reads, poll readiness, `PollHandle` storage, and producer ticks that send encoded `Notification.Poll` frames through `Notifier.poll`'s send seam; runnable producer loop and `ReadOnly`/`FsName("fsel")` mount config with live smoke waking a real `poll(2)` client and `--auto-unmount` | Live async/CI parity evidence and `PollNotifier` pairing beyond the existing deterministic tests (#14). |
| `poll_client.rs` | `examples/poll_client.blood` `selector` and `format_line`; runnable package `examples/poll_client` | Upstream file selectors and per-iteration ready/idle output formatting, including minimum two-digit read widths; Linux runner opens the sixteen names, sets `O_NONBLOCK`, calls `poll(2)`, reads ready descriptors over sixteen iterations, and formats real mounted `fsel` results | x86-64 live CI evidence (#14). |
| `notify_inval_inode.rs` | `examples/notify_inval_inode.blood` `Filesystem.InodeClock` with `InodeClockState` and `update_clock`; runnable package `examples/notify_inval_inode` | Deterministic clock content, `lookup`/`forget` lookup tracking, `getattr`, `open` with `FOPEN_KEEP_CACHE`, `read`, `readdir`, max TTL, and updates that send encoded `InvalidateInode` or `Store` frames through `Notifier.inval_inode`/`Notifier.store` only after a lookup; `Disabled` mirrors `--no-notify`; runnable clock loop, `--update-interval`/`--no-notify`/`--notify-store` flags, `ReadOnly`/`FsName("clock")` mount config, and live smoke for invalidate, store, no-notify, and `--auto-unmount` | Live async/CI parity, x86-64, and notifier epoch/prune/resend/delete effects (#14). |
| `notify_inval_entry.rs` | `examples/notify_inval_entry.blood` `Filesystem.EntryClock` with `EntryClockState` and `update_name`; runnable package `examples/notify_inval_entry` | Deterministic timestamp filename, timeout TTL, `lookup`/`forget` lookup tracking, `getattr`, `readdir`, and updates that send encoded `InvalidateEntry` through `Notifier.inval_entry` or `ExpireEntry` through `Notifier.expire_entry`; expiry propagates `ENOTSUP` unless the notifier has `FUSE_HAS_EXPIRE_ONLY` instead of acting as a no-op; runnable clock loop, `--timeout`/`--update-interval`/`--no-notify`/`--only-expire` flags, `ReadOnly`/`FsName("clock")` mount config, and live smoke for invalidate, expire, no-notify, and `--auto-unmount` | Live async/CI parity, x86-64, and notifier delete/epoch/prune/resend effects (#14). |

### `simple` option scope

The upstream `simple` options map to callbacks and future session/mount work as
follows. Unsupported options are not converted into no-ops.

| Upstream option | Current status |
| --- | --- |
| `--direct-io` | Wired in `examples/simple`: `SimpleState.new_with(true)` sets `FOPEN_DIRECT_IO` on file and directory open replies; live smoke accepts it. |
| `--data-dir` | Wired in `examples/simple`: `Filesystem.PersistentSimple` durably snapshots the same tree to `DIR/simple-state.json` and reloads it on the next mount; omitting the flag keeps the in-memory layer. The Blood-native format is not Rust `rmp-serde` compatible. |
| `--n-threads`, `--clone-fd`, `--async` | `--n-threads N` accepts a positive worker count; default one worker stays on the foreground `mount_and_serve` path, while `N > 1` or `--clone-fd` uses scoped `mount_and_serve_background` workers and waits on destroy without busy polling. `--clone-fd` clones `N - 1` descriptors through production workers. `--async` selects `SyncFilesystem.SessionThread` with `SessionInterrupt.Live`; Tokio-only modes are out of scope. |
| `--auto-unmount` | Wired through the Linux mount helper with the `All` ACL as upstream simple does; live smoke accepts it as root. |
| `--fsck` | Rejected by the CLI; no consistency checker is implemented beyond startup validation and stale-temp/unlinked-inode cleanup. |
| `--suid`, `--dev` | Wired to `MountOption.Suid` and `MountOption.Dev`; live smoke verifies default `nosuid,nodev` clears only the selected flag. The callback layer still lacks setuid privilege negotiation and device-node `mknod`. |
| `--idmap`, `--posix-acl` | Rejected by the CLI: the layer lacks idmap capability handling and POSIX ACL/xattr support. |
| `-o/--option` | Passed through as `MountOption.Custom` and validated by the Linux mount layer; live smoke accepts `-o default_permissions`. |

### `ioctl`, `poll`, and notification scope

`Filesystem.Fioc`, `Filesystem.Poll`, `Filesystem.InodeClock`, and
`Filesystem.EntryClock` override the real callbacks rather than stubbing them.
`Filesystem.Simple` still leaves `ioctl` and `poll` at the service defaults.

- `ioctl` implements only the restricted callback shape; the session still owns
  rejecting unrestricted ioctls with `ENOSYS` before dispatch. The example's
  commands use the 64-bit `usize` size on the in-scope targets.
- `poll` stores handles only when the callback receives one and wakes stored
  handles through `Notifier.poll`. The runnable package runs the upstream
  producer ticks from a worker beside the blocking session receive and writes
  the encoded notifier frames through the documented callback seam on the
  mounted FUSE descriptor.
- `notify_inval_inode` updates emit invalidation or store frames after a lookup.
  `notify_inval_entry` updates emit invalidation or expiry frames after a lookup,
  and expiry keeps the notifier capability gate instead of silently succeeding.
  The `Disabled` modes mirror upstream `--no-notify` by refreshing content
  without a notification. The runnable packages use the same callback seam for
  their update loops and capture the kernel INIT offer into example state.
  These live examples do not route concurrent sends through `Connection.Linux`,
  whose receive path currently holds its transport state across blocking reads.

## Pending, not stubbed

The following upstream workflows are not runnable yet. They need live session,
notifier, mount, or backing seams, and no silent no-op effects are provided.

| Upstream workflow | Blocker |
| --- | --- |
| `async_hello` | No separate package: `examples/hello --async` selects the session-thread async adapter; Tokio-owned runtimes remain excluded. |
| `passthrough`, `passthrough_fork` | Runnable example entry points and workspace program members (#12); backing registration and live passthrough are exercised by `linux_backing_live_tests.blood` in [P-arm64-20261227-a](../docs/parity/evidence/P-arm64-20261227-a.md). |

Runnable programs use their own workspace example package member because
examples are programs rather than library modules. The pinned #14
`fuser --data-dir ...` and xfstests fixture contracts are not yet satisfied by
`examples/simple`; its `--data-dir` mode is a Blood-native persistent slice, not
the upstream Rust store or extended POSIX fixture. See
[`examples/simple/README.md`](simple/README.md) for the exact remaining
compatibility.
