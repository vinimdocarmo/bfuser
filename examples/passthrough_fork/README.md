# Pending: runnable `passthrough_fork` example

The pinned upstream `examples/passthrough_fork.rs` at
`b5b0f1d681914755582087bfe8b86bf754ff6509` is not ported to a runnable Blood
package yet. No in-process substitute is provided.

Upstream behavior:

- The parent broker process holds the FUSE connection descriptor received from
  the mounting child through `SCM_RIGHTS` and owns `FUSE_DEV_IOC_BACKING_OPEN`
  registrations.
- The child asks the broker to open the single chosen backing file, receives a
  raw `u32` backing ID over the Unix socket, and wraps it with
  `ReplyOpen::wrap_backing` for open replies. The child answers fallback reads
  by opening the same constrained backing file itself.
- Teardown sends an empty datagram to stop the broker.

Exact Blood 0.0.23 limitation:

- `std.os` exposes byte `send`/`recv` but no `sendmsg`/`recvmsg` or
  `SCM_RIGHTS` control-message API.
- The repository's existing safe SCM wrapper only receives descriptors:
  `bfuser.mount_helper.Native.socket_pair` creates the close-on-exec socket pair
  and `bfuser.mount_helper.Native.receive_fd` receives one descriptor through
  `SCM_RIGHTS`. There is no companion safe sender for the child to transfer the
  FUSE device descriptor to the broker.
- `std.sys.ProcSys` can spawn a separate process with `posix_spawn` file
  actions, and `bfuser.linux.BackingId.create_raw`/`wrap_raw` can express raw
  ID ownership and transfer, but descriptor transfer from the mounting child to
  the separate broker process still requires a new native `sendmsg(SCM_RIGHTS)`
  wrapper (or raw FFI message structs), which is outside the existing safe
  process/SCM facilities and the scope of this example-only change.

Required follow-up: add a safe, narrow `send_fd` facility beside the existing
`receive_fd` wrapper (with close-on-exec and partial-send handling), then port
the broker as a real spawned process constrained to the CLI-selected backing
file and verify it on a real Linux mount.
