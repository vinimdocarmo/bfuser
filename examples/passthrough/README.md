# Runnable passthrough example

`bfuser_example_passthrough` is a workspace package member that serves
`bfuser.examples.passthrough.Filesystem.Passthrough` through the Linux mount
entrypoint. It ports the pinned `passthrough.rs` example: the mount exposes one
directory with one regular file named `passthrough`, negotiates
`FUSE_PASSTHROUGH` with stack depth 2, registers a backing ID over the
caller-supplied backing file on first open, reuses that registration while any
open handle remains, answers fallback reads from the held backing descriptor,
and closes the registration when the last handle is released.

Unlike upstream's hardcoded `/etc/profile`, this port requires a caller-supplied
disposable backing file through `--backing-file PATH`. It never opens
`/etc/profile` implicitly.

## Prerequisites

- GNU/Linux on the in-scope architecture (verified on arm64), FUSE ABI 7.40 or
  later with `CONFIG_FUSE_PASSTHROUGH`, and a backing filesystem whose stack
  depth is within `max_stack_depth = 2` (for example `tmpfs` or overlayfs as
  used by the live verification).
- `/dev/fuse`, and direct mount permission or a usable `fusermount3` /
  `fusermount` helper with `user_allow_other` when `--auto-unmount` or
  `--allow-root` selects `allow_other`.
- A readable backing file path. The example keeps its descriptor open while the
  backing ID is registered and uses it for fallback `read()` requests.

## Build and run

From the repository root on Linux:

```sh
blood build bfuser_example_passthrough.main -o /tmp/bfuser-example-passthrough
printf 'caller backing bytes' > /tmp/bfuser-passthrough-backing
mkdir -p /tmp/bfuser-passthrough-mnt
/tmp/bfuser-example-passthrough \
  --mount-point /tmp/bfuser-passthrough-mnt \
  --backing-file /tmp/bfuser-passthrough-backing
```

Supported flags:

- `--mount-point DIR` or positional `DIR`
- `--backing-file PATH` (required; also `--backing-file=PATH`)
- `--async` selects `SyncFilesystem.SessionThread` with
  `SessionInterrupt.Live` instead of the synchronous adapter; Tokio modes are
  not provided
- `--auto-unmount` uses the Linux mount helper and sets the `All` ACL unless
  `--allow-root` selects `RootAndOwner`
- `--allow-root` selects the `RootAndOwner` ACL
- `--n-threads 1` (one worker only; other counts and `--clone-fd` are rejected)
- `-o OPTION` / `--option OPTION` passes `MountOption.Custom`
- `-h` / `--help`

The mount uses `FsName("passthrough")` and stays attached until unmounted
independently:

```sh
cat /tmp/bfuser-passthrough-mnt/passthrough
fusermount3 -u /tmp/bfuser-passthrough-mnt   # or umount /tmp/bfuser-passthrough-mnt
```

The server exits after the connection ends, releases remaining backing
registrations through the live connection channel, and unmounts its owner if it
is still attached.

## Author layer and tests

`examples/passthrough.blood` contains `PassthroughState`, the managed backing
cache, and `Filesystem.Passthrough`. It reuses the package's `BackingId`,
`BackingChannel`, `Mounted`, `LinuxTransport`, and `serve_mounted` entrypoint.
It logs `MISS! new backing id N`, `HIT! reusing backing id N`, `Put fh N`, and
`read() fallback` lines like upstream, which the smoke script uses to observe
registration reuse and release-driven close behavior through a real mount.

Mount-free tests cover upstream attributes, lookup/getattr/readdir and resume
cookies, INIT capability negotiation and refusal, concurrent handle reuse of one
backing ID, fresh handles and re-registration after the last release, release
close timing, fallback read offsets/EOF/EBADF, and missing-backing and failed
registration errors:

```sh
blood test examples/passthrough_tests.blood
blood test examples/passthrough_cli_tests.blood
```

## Live smoke check

[`smoke.sh`](smoke.sh) builds the package, creates a disposable non-newline
backing file, mounts it, opens the mounted `passthrough` file through two
concurrent descriptors, checks both read the actual backing bytes, checks the
server observed exactly one `MISS` and one `HIT`, releases both handles, opens
again and checks a fresh `MISS` registration, then unmounts externally and
verifies clean server exit and no remaining mount:

```sh
examples/passthrough/smoke.sh
examples/passthrough/smoke.sh --async
examples/passthrough/smoke.sh --auto-unmount --allow-root
```

## Verification

Verified on 2026-12-27 in a privileged Linux arm64 Docker container
(`Linux 7.0.14-linuxkit aarch64`, `CONFIG_FUSE_FS=y`,
`CONFIG_FUSE_PASSTHROUGH=y`, `/dev/fuse`, Blood 0.0.23) with a disposable
backing file:

- `blood test examples/passthrough_tests.blood examples/passthrough_cli_tests.blood`
  passed (5 tests).
- `examples/passthrough/smoke.sh` passed through a real direct mount,
  confirming both concurrent handles read the actual backing bytes, one `MISS`
  plus one `HIT` reuse, a fresh `MISS` registration after release, and clean
  external unmount. The smoke observes reuse and close timing through the
  author-layer log lines; the mount-free test additionally observes the
  `FUSE_DEV_IOC_BACKING_CLOSE` call on the last release and the existing
  `linux_backing_live_tests.blood` cycle covers the kernel close effect.
- The same smoke passed with `--async` (session-thread adapter) and with
  `--auto-unmount --allow-root` (helper mount plus `allow_other`).

This records example-level arm64 live smoke verification only. Parity matrix
status: pending (example-level evidence is recorded here; repository matrix
and full live-suite rows remain to be recorded separately under #14). x86-64
build/live execution is not yet verified.

## Fork variant

The runnable forked variant is [`examples/passthrough_fork`](../passthrough_fork/README.md).
It uses a real separate broker process and documents the Blood 0.0.26-safe
descriptor inheritance used in place of a new native `SCM_RIGHTS` sender.
