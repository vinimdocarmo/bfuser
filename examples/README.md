# Author examples

These are Blood ports of the in-scope upstream fuser examples at Reference
revision `b5b0f1d681914755582087bfe8b86bf754ff6509` (manifest version 0.23.0). They are
filesystem callback layers over the stable `bfuser.filesystem.Filesystem`
service, so they build and run mount-free without `/dev/fuse`, a mount helper,
or mount privileges.

The runnable `hello` package at [`examples/hello`](hello/README.md) serves the
existing `Filesystem.Hello` layer through the synchronous Linux entrypoint and
includes a live smoke script. Other runnable entry points, async selection, and
full live observation remain pending on the session and Linux issues below.

## Verify mount-free

The examples live in the package's `examples/` modules and their Blood tests run
with the normal package commands:

```sh
blood check
blood lint
blood test
blood test examples/null_tests.blood
blood test examples/hello_tests.blood
blood test examples/simple_tests.blood
```

## Upstream coverage

| Upstream example | Blood workflow | Verified mount-free | Pending |
| --- | --- | --- | --- |
| `hello.rs` | `examples/hello.blood` `Filesystem.Hello` with `HelloState`; runnable package `examples/hello` | `lookup`, `getattr`, `open`, `read`, and `readdir` observable replies; `hello.txt` and `stats-per-thread`; zero-padded per-worker counts; resume cookies; untouched callbacks keep defaults; synchronous mount entry point with `FsName("hello")`, `ReadOnly`, effective-UID session ownership, and independent unmount cleanup (live smoke script) | Session-thread async selection (#4, #5) and full x64/arm64 live CI evidence (#14). |
| `null.rs` | `examples/null.blood` `Filesystem.Null` | Default `ENOSYS`, `EPERM`, stateless open/opendir, release/forget, and `statfs` outcomes | Runnable mount entry point and async selection wait on #4 and #5. Live mount evidence waits on #14. |
| `simple.rs` | `examples/simple.blood` `Filesystem.Simple` with `SimpleState` | In-memory basic workflows: `lookup`, `getattr`, `setattr` for mode/owner/size/times, `access`, `create`, `mkdir`, `open`, `opendir`, `read`, `write`, `release`, `releasedir`, `readdir` with cookies, `statfs`, `unlink`, `rmdir`, and ordinary/`RENAME_NOREPLACE` `rename`; `SimpleState.new_with(true)` exercises the `--direct-io` open/opendir reply flag; unsupported callbacks stay explicit defaults | Backing `data_dir` persistence, symlink/link/mknod/tmpfile extended workflows (#9, #10, #11), xattr/locks/extended callbacks (#11), `--auto-unmount` (#6), mount-option wiring and `--n-threads`/async selection (#4, #5), and live mounting (#14). |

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

## Pending, not stubbed

The following upstream examples are intentionally not added yet. They need live
session, notifier, or backing seams, and no silent no-op effects are provided.

| Upstream workflow | Blocker |
| --- | --- |
| `async_hello` | Session-thread async adapter and selection (#4). |
| `ioctl`, `poll` + `poll_client`, `notify_inval_inode`, `notify_inval_entry` | Session request dispatch and notifier operations (#4, #7); the simple layer leaves `ioctl` and `poll` at their explicit `ENOSYS` defaults and does not claim they work. |
| `passthrough`, `passthrough_fork` | Backing-ID registration and Linux backing operations (#8), plus session/mount lifecycle (#4, #5). |

Runnable programs use their own workspace example package member because
examples are programs rather than library modules.
