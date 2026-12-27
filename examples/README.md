# Author examples

These are Blood ports of the in-scope upstream fuser examples at Reference
revision `b5b0f1d681914755582087bfe8b86bf754ff6509` (manifest version 0.23.0). They are
filesystem callback layers over the stable `bfuser.filesystem.Filesystem`
service, so they build and run mount-free without `/dev/fuse`, a mount helper,
or mount privileges.

The effect workflows also include author-side state updates and poll-client
formatting. Their pure callback layers keep the callback seam for tests and pure
examples, while the runnable packages send notifications through the session
`Connection` using the existing `Notifier` and `PollNotifier` connection methods.

The runnable `hello` package at [`examples/hello`](hello/README.md) serves the
existing `Filesystem.Hello` layer through the synchronous or session-thread
async Linux entrypoint and includes live smoke scripts. The dedicated
[`async_hello`](async_hello/README.md) package serves the same Hello callback
layer only through `SyncFilesystem.SessionThread` with `SessionInterrupt.Live`
and shares its launcher logic with `hello`; Tokio-owned runtimes are excluded.
The runnable
[`simple`](simple/README.md) and [`null`](null/README.md) packages serve their
existing callback layers with live smoke scripts. The effect packages
[`ioctl`](ioctl/README.md), [`poll`](poll/README.md),
[`poll_client`](poll_client/README.md),
[`notify_inval_inode`](notify_inval_inode/README.md), and
[`notify_inval_entry`](notify_inval_entry/README.md) serve the effect layers
with live client/notification smokes. `examples/ioctl` uses the shared
`bfuser.linux.mount_and_serve` entrypoint; the poll and notification packages
run the session on `Session.with_background_context` with an owned
`Connection.Linux(transport.state())` handle so update loops call the notifier
connection methods while the session serves, then clean up through the mount
owner and transport. The
[`passthrough`](passthrough/README.md) and
[`passthrough_fork`](passthrough_fork/README.md) packages exercise managed and
broker-owned backing registrations through real mounts where FUSE passthrough
is available. The `simple` package persists a Blood-native tree in `--data-dir`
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
blood test examples/async_hello_cli_tests.blood
blood test examples/hello_launcher_tests.blood
blood test examples/null_cli_tests.blood
blood test examples/simple_cli_tests.blood
blood test examples/ioctl_cli_tests.blood
blood test examples/poll_cli_tests.blood
blood test examples/notify_inval_inode_cli_tests.blood
blood test examples/notify_inval_entry_cli_tests.blood
blood test examples/passthrough_tests.blood
blood test examples/passthrough_cli_tests.blood
blood test examples/passthrough_fork_tests.blood
```

## Upstream coverage

| Upstream example | Blood workflow | Verified mount-free | Pending |
| --- | --- | --- | --- |
| `hello.rs` | `examples/hello.blood` `Filesystem.Hello` with `HelloState`; runnable package `examples/hello` | Basic lookup, attribute, read, and directory replies; `hello.txt` and `stats-per-thread`; sync and session-thread async (`--async`) mount entrypoints with `FsName("hello")`, `ReadOnly`, effective-UID ownership, positive `--n-threads N`, `--clone-fd`, foreground single-worker or scoped shared/cloned background workers, and independent unmount cleanup. | Tokio-owned runtime mode; full suite coverage (#14). |
| `async_hello.rs` | `examples/hello.blood` `Filesystem.Hello` with `HelloState`; runnable package `examples/async_hello`; shared launcher `examples/hello_launcher.blood` | Dedicated workspace member always serves through `SyncFilesystem.SessionThread` with `SessionInterrupt.Live` (never the sync adapter or Tokio), supporting positional or `--mount-point` paths, `--auto-unmount`, `--allow-root`, positive `--n-threads N`, `--clone-fd`, custom `-o/--option`, foreground single-worker and scoped shared/cloned workers, `hello.txt` and per-worker `stats-per-thread`, hosted x64/arm64 live smoke in [L-sync-x64-20261227-f](../docs/parity/evidence/L-sync-x64-20261227-f.md)/[L-sync-arm64-20261227-h](../docs/parity/evidence/L-sync-arm64-20261227-h.md), and its own live smoke script. | Full suite coverage (#14). |
| `null.rs` | `examples/null.blood` `Filesystem.Null`; runnable package `examples/null` | Default `ENOSYS`, `EPERM`, stateless open/opendir, release/forget, and `statfs` outcomes; foreground single-worker and scoped shared/cloned background workers (`--n-threads N`, `--clone-fd`), with mount and cleanup smoke. | Full suite coverage (#14). |
| `simple.rs` | [`examples/simple`](simple/README.md), `Filesystem.Simple` and `Filesystem.PersistentSimple` | File and directory operations with raw-byte symlinks, hard links, permission/ownership rules, mknod, tmpfile, statx, fallocate, lseek, copy_file_range, directory plus replies, sync operations, xattrs, and POSIX ACLs. Launchers support locked `--data-dir` with a bounded log and atomic snapshots, sync/session-thread async, shared/cloned workers, `--suid`, `--dev`, `--idmap`, `--posix-acl`, direct I/O, AutoUnmount, and custom options. Pinned pjdfstest passes all 2,732 assertions on arm64 and hosted x64/arm64; bounded arm64 xfstests subset records targeted main, ACL 9/9, and idmap 696/697/698 passes with 644/689 environment-limited, and final arm64 full three-phase runs at `bd0eb9f`/`775654b` fix fixture failures with only linuxkit environment/upstream-kernel limitations remaining (x86-64 full matrix pending). | Locks, bmap, ioctl, poll, immutable/append-only flags, complete backing/sparse semantics, `--fsck`, verbosity, and the full x86-64 xfstests matrix (#14). |
| `ioctl.rs` | `examples/ioctl.blood` `Filesystem.Fioc` with `FiocState` and `FIOC_GET_SIZE`/`FIOC_SET_SIZE`; runnable package `examples/ioctl` | Restricted-ioctl replies validate request sizes and commands; the C client exercises grow/shrink, file size and read EOF, invalid ioctl and non-file errors, external unmount, and AutoUnmount through hosted x64/arm64 live smoke. | Unrestricted-ioctl denial and broader live coverage (#14). |
| `poll.rs` | `examples/poll.blood` `Filesystem.Poll` with `PollState`, `produce`, and `produce_connection`; runnable package `examples/poll` | Sixteen `0`-`F` files, zero TTLs, cookie resume, single-open `EBUSY`, read-only `EACCES`, `FOPEN_DIRECT_IO`/`FOPEN_NONSEEKABLE`, draining reads, poll readiness, `PollHandle` storage, pure `produce` callback seam, and connection-bound `PollNotifier.notify_connection` wakeups; runnable background producer loop and `ReadOnly`/`FsName("fsel")` mount config with live smoke waking a real `poll(2)` client and `--auto-unmount` | Live async/CI parity evidence (#14). |
| `poll_client.rs` | `examples/poll_client.blood` `selector` and `format_line`; runnable package `examples/poll_client` | Upstream file selectors and per-iteration ready/idle output formatting, including minimum two-digit read widths; Linux runner opens the sixteen names, sets `O_NONBLOCK`, calls `poll(2)`, reads ready descriptors over sixteen iterations, and formats real mounted `fsel` results, with hosted x64/arm64 live smoke | Full suite coverage (#14). |
| `notify_inval_inode.rs` | `examples/notify_inval_inode.blood` `Filesystem.InodeClock` with `InodeClockState`, `update_clock`, and `update_clock_connection`; runnable package `examples/notify_inval_inode` | Deterministic clock content, `lookup`/`forget` lookup tracking, `getattr`, `open` with `FOPEN_KEEP_CACHE`, `read`, `readdir`, max TTL, callback-seam and connection-bound updates that send encoded `InvalidateInode` or `Store` frames only after a lookup; `Disabled` mirrors `--no-notify`; runnable background clock loop, `--update-interval`/`--no-notify`/`--notify-store` flags, `ReadOnly`/`FsName("clock")` mount config, and hosted x64/arm64 live smoke for invalidate, store, no-notify, and `--auto-unmount` | Live async effect variants and full suite coverage (#14). |
| `notify_inval_entry.rs` | `examples/notify_inval_entry.blood` `Filesystem.EntryClock` with `EntryClockState`, `update_name`, and `update_name_connection`; runnable package `examples/notify_inval_entry` | Deterministic timestamp filename, timeout TTL, `lookup`/`forget` lookup tracking, `getattr`, `readdir`, callback-seam and connection-bound updates that send encoded `InvalidateEntry` or `ExpireEntry`; expiry propagates `ENOTSUP` unless the notifier has `FUSE_HAS_EXPIRE_ONLY` instead of acting as a no-op; runnable background clock loop, `--timeout`/`--update-interval`/`--no-notify`/`--only-expire` flags, `ReadOnly`/`FsName("clock")` mount config, and hosted x64/arm64 live smoke for invalidate, expire, no-notify, and `--auto-unmount` | Live async effect variants and full suite coverage (#14). |
| `passthrough.rs` | [`examples/passthrough`](passthrough/README.md), `Filesystem.Passthrough` | One backing file exposed as `passthrough`, INIT `FUSE_PASSTHROUGH` plus stack depth 2, managed backing-ID reuse across concurrent opens and release-driven close, fallback reads from the held backing descriptor, CLI/tests, and hosted x64/arm64 live smoke covering bytes and reopen in sync, session-thread async, and auto-unmount variants. | General session reply wiring (#8, #14). |
| `passthrough_fork.rs` | [`examples/passthrough_fork`](passthrough_fork/README.md), `Filesystem.PassthroughFork` | Real separate broker process holding raw backing registrations, inheriting the FUSE device descriptor by safe process actions, raw-ID wrap/reuse/close through the server connection channel, constrained to the configured backing file, and hosted x64/arm64 live smoke covering broker process separation and bytes in sync, async, and auto-unmount variants. | The mechanism uses descriptor inheritance rather than `SCM_RIGHTS` for device-fd transfer, pending a safe sender API (#8, #14). |

### `simple` option scope

The upstream `simple` options map to callbacks and future session/mount work as
follows. Unsupported options are not converted into no-ops.

| Upstream option | Current status |
| --- | --- |
| `--direct-io` | Wired in `examples/simple`: `SimpleState.new_with(true)` sets `FOPEN_DIRECT_IO` on file and directory open replies; live smoke accepts it. |
| `--data-dir` | Wired in `examples/simple`: an exclusive directory lock and atomic version 2 snapshots persist the tree including hard links and symlink targets, with version 1 migration. In-memory mode remains the default. The format is not Rust `rmp-serde` compatible. |
| `--n-threads`, `--clone-fd`, `--async` | `--n-threads N` accepts a positive count. A single foreground worker stays on `mount_and_serve`; higher counts or `--clone-fd` use scoped background workers and wait for destroy as they stop and join. `--async` selects `SyncFilesystem.SessionThread`; Tokio-only modes are out of scope. |
| `--auto-unmount` | Wired through the Linux mount helper with the `All` ACL as upstream simple does; live smoke accepts it as root. |
| `--fsck` | Rejected by the CLI; no consistency checker is implemented beyond startup validation and stale-temp/unlinked-inode cleanup. |
| `--suid`, `--dev` | Wired to `MountOption.Suid` and `MountOption.Dev`; live smoke verifies default `nosuid,nodev` clears only the selected flag. The callback layer implements device-node `mknod` and `FUSE_HANDLE_KILLPRIV_V2` privilege stripping. |
| `--idmap`, `--posix-acl` | Wired to kernel capability negotiation, `DefaultPermissions`/`All` ACL for idmap, POSIX ACL access/default inheritance, and xattr/ACL storage. Bounded arm64 xfstests subset is recorded in [XFSTESTS-subset-arm64-20261227-a](../docs/parity/evidence/XFSTESTS-subset-arm64-20261227-a.md), and final arm64 full three-phase runs in [XFSTESTS-sync-arm64-20261227-e](../docs/parity/evidence/XFSTESTS-sync-arm64-20261227-e.md)/[XFSTESTS-async-arm64-20261227-e](../docs/parity/evidence/XFSTESTS-async-arm64-20261227-e.md) (fixture failures fixed; env/upstream limitations remain; x86-64 full matrix pending). |
| `-o/--option` | Passed through as `MountOption.Custom` and validated by the Linux mount layer; live smoke accepts `-o default_permissions`. |

### `ioctl`, `poll`, and notification scope

`Filesystem.Fioc`, `Filesystem.Poll`, `Filesystem.InodeClock`, and
`Filesystem.EntryClock` override the real callbacks rather than stubbing them.
`Filesystem.Simple` still leaves `ioctl` and `poll` at the service defaults.

- `ioctl` implements only the restricted callback shape; the session still owns
  rejecting unrestricted ioctls with `ENOSYS` before dispatch. The example's
  commands use the 64-bit `usize` size on the in-scope targets.
- `poll` stores handles only when the callback receives one and wakes stored
  handles through `Notifier.poll` in the pure callback seam and
  `PollNotifier.notify_connection` in the runnable background loop.
- `notify_inval_inode` updates emit invalidation or store frames after a lookup.
  `notify_inval_entry` updates emit invalidation or expiry frames after a lookup,
  and expiry keeps the notifier capability gate instead of silently succeeding.
  The `Disabled` modes mirror upstream `--no-notify` by refreshing content
  without a notification. The runnable packages capture notifier metadata in
  `Filesystem.init` and call the connection-bound notifier methods through an
  owned `Connection.Linux(transport.state())` handle while
  `Session.with_background_context` serves the mount.

## Pending, not stubbed

All in-scope upstream example workflows have a runnable Blood package or
explicit author surface. Tokio-owned runtime modes remain excluded, and
`async_hello` is a separate session-thread package. Unsupported example flags
fail instead of becoming no-ops.

Runnable programs use their own workspace example package member because
examples are programs rather than library modules. The pinned #14
`fuser --data-dir ...` and full xfstests fixture contracts are not yet fully
satisfied by `examples/simple`; its `--data-dir` mode is a Blood-native
persistent slice rather than the upstream Rust store, though extended POSIX
callbacks and `--idmap`/`--posix-acl` have bounded and final arm64 xfstests evidence (fixture failures fixed at `bd0eb9f`; linuxkit environment/upstream-kernel limitations remain; x86-64 full matrix pending). See
[`examples/simple/README.md`](simple/README.md) for the exact remaining
compatibility.
