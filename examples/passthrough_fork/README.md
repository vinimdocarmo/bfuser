# Runnable passthrough_fork example

`bfuser_example_passthrough_fork` is a workspace package member that serves the
forked variant of the pinned `passthrough.rs` example: the mount exposes one
directory with one regular file named `passthrough`, negotiates
`FUSE_PASSTHROUGH` with stack depth 2, and registers backing IDs in a real
separate broker process. Concurrent handles in the mounting server reuse one
managed `BackingId`, the last release closes it through the server's
connection channel, and fallback reads open the same caller-supplied backing
file in the server process.

## Process and descriptor model

The pinned upstream uses `SCM_RIGHTS` to pass the child's FUSE device descriptor
to the parent broker. Blood 0.0.23's `std.os` has byte socket send/receive but no
`sendmsg`/`SCM_RIGHTS` API, and the repository's existing safe SCM wrapper
(`bfuser.mount_helper.Native`) only receives descriptors. This port uses the
existing safe process facilities instead: after mounting, the server creates a
`std.os.unix_pair`, then spawns the same binary in broker mode with
`std.sys.ProcSys.spawn_attrs` and `posix_spawn` file actions
(`actions_dup`) that inherit the FUSE device descriptor and one socket endpoint
in the child at fixed target descriptors selected to avoid source collisions.
The broker is a real separate process; the server logs its pid and waits for it
after closing the socket at teardown.

- Only the server (mounting process) serves the filesystem session and closes
  managed backing registrations via `BackingId.close` on its connection channel.
- The broker receives the FUSE device descriptor by inheritance and owns the
  raw `FUSE_DEV_IOC_BACKING_OPEN` registrations through
  `BackingId.create_raw`.
- The server requests a backing ID over the Unix socket with a length-prefixed
  path and receives a raw little-endian `u32` backing ID, then wraps it with
  `BackingId.wrap_raw` for open replies. The socket path is validated by the
  broker against its configured `--backing-file`; the broker never opens any
  other path and rejects mismatched requests.
- Fallback `read()` opens `--backing-file` in the server process and reads at
  the requested offset, mirroring upstream.

A faithful `SCM_RIGHTS` transfer would need a new safe native `sendmsg` sender
beside the existing receive wrapper; this inherited-descriptor broker keeps the
real separate-process ownership and raw-ID wrap/transfer without an in-process
substitute.

## Build and run

From the repository root on Linux:

```sh
blood build bfuser_example_passthrough_fork.main -o /tmp/bfuser-example-passthrough-fork
printf 'caller backing bytes' > /tmp/bfuser-passthrough-backing
mkdir -p /tmp/bfuser-passthrough-mnt
/tmp/bfuser-example-passthrough-fork \
  --mount-point /tmp/bfuser-passthrough-mnt \
  --backing-file /tmp/bfuser-passthrough-backing
```

Prerequisites match `examples/passthrough`: GNU/Linux on an in-scope
architecture (verified on arm64), FUSE ABI 7.40+ with
`CONFIG_FUSE_PASSTHROUGH`, backing filesystem stack depth within
`max_stack_depth = 2`, `/dev/fuse`, and direct mount permission or a usable
`fusermount3`/`fusermount` helper with `user_allow_other` when `allow_other` is
selected.

Supported flags are shared with the `passthrough` example:
`--mount-point DIR` or positional `DIR`, required `--backing-file PATH`
(also `--backing-file=PATH`), `--async`, `--auto-unmount`, `--allow-root`,
`--n-threads 1`, `-o OPTION`/`--option OPTION`, and `-h`/`--help`. The mount
uses `FsName("passthrough")`. `--async` selects
`SyncFilesystem.SessionThread` with `SessionInterrupt.Live`; Tokio modes are
not provided.

## Tests and live smoke check

Mount-free tests live in `examples/passthrough_fork_tests.blood` and cover
upstream attributes/lookup/getattr/readdir, INIT negotiation and refusal, raw
broker ID request/wrap/reuse/release through the managed channel, fallback read
offsets/EOF/ENOENT, a fresh broker registration after last release, and broker
rejection of a path outside its configured backing file:

```sh
blood test examples/passthrough_fork_tests.blood
```

[`smoke.sh`](smoke.sh) builds the package, creates a disposable backing file,
mounts it, verifies the broker is a distinct live process whose parent is the
server, exercises two concurrent handles for reuse, checks actual backing bytes,
observes one `MISS`, one `HIT`, broker registration count one, then reopens
after release for a fresh broker registration, unmounts externally, and checks
both server and broker exit with no mount left:

```sh
examples/passthrough_fork/smoke.sh
examples/passthrough_fork/smoke.sh --async
examples/passthrough_fork/smoke.sh --auto-unmount --allow-root
```

## Verification

Verified on 2026-12-27 in a privileged Linux arm64 Docker container
(`Linux 7.0.14-linuxkit aarch64`, `CONFIG_FUSE_FS=y`,
`CONFIG_FUSE_PASSTHROUGH=y`, `/dev/fuse`, Blood 0.0.23) with a disposable
backing file: mount-free tests passed and the smoke passed for the synchronous,
`--async`, and `--auto-unmount --allow-root` runs. Parity matrix status:
pending (example-level evidence is recorded here; repository matrix and full
live-suite rows remain to be recorded separately under #14). x86-64
build/live execution is not yet verified.
