# Linux API inventory map

Reference: [fuser `b5b0f1d681914755582087bfe8b86bf754ff6509`][fuser],
the [archived API inventory][inventory], and the [Blood API contract][contract].
The target is GNU/Linux on x86-64 and arm64. The API can be compiled and tested without a mount.

## Module boundaries

| Module | Responsibility |
| --- | --- |
| `bfuser.filesystem` | Filesystem service, request context, typed results, reply payloads, and `KernelConfig` negotiation defaults, capabilities, and limits. |
| `bfuser.protocol` | Linux FUSE ABI 7.47 codec: request framing and records, reply frames, flat and vectored notification encoding, and INIT handshake steps. |
| `bfuser.notifier` | Linux notification capability and ABI gates, `ENOENT` policy, `PollNotifier`, and callback plus session `Connection` delivery over the single flat protocol notification encoder. |
| `bfuser.values`, `bfuser.flags`, `bfuser.errno` | IDs, inode metadata, native serialization, flag domains, and positive Linux error codes. |
| `bfuser.session` | Mount-independent connection handling, dispatch, reply lifetimes, interrupts, notification inputs, and teardown. |
| `bfuser.linux` | Linux mount configuration, `LinuxConnection`, `LinuxTransport` and `Connection.Linux`, mount ownership, direct-to-helper fallback, backing registration, the effective-UID process identity, and the synchronous mount/serve entrypoint. `mount` returns `Mounted { connection, owner }`. |
| `bfuser.mount_helper` | Narrow native handoff boundary: Unix socket pair, child-only `_FUSE_COMMFD` inheritance, `SCM_RIGHTS` descriptor receipt, captured helper output, wait, and reap. FUSE framing and filesystem logic stay in Blood. |

The protocol codec does not perform I/O. `parse_request_view` decodes a complete frame
into borrowed `OperationView` slices using a pre-allocated `DecodeScratch`.
`RequestError.errno()` maps decoding outcomes. `encode_response_scratch` writes into
pre-allocated `EncodeScratch` and returns a borrowed `EncodedFrame` whose parts feed
`Connection.send_encoded`. The notification encoders share a wire layout: `encode_notification_view_flat`
writes contiguous bytes and `encode_notification_view_parts` borrows names and STORE data
for vectored sends. `start_init` classifies
an INIT request into a newer-major retry, an unsupported-version rejection (`EPROTO`),
or a `KernelConfig`. `encode_init_reply_scratch`, `encode_init_version_only_scratch`, and `encode_init_unsupported_scratch` produce the
handshake replies. Directory encoding bounds payload bytes by the request limit, including
entry headers and 8-byte alignment. Sizing constants such as `READ_BUFFER_SIZE`,
`MAX_WRITE_SIZE`, and `MAX_IOVECS` live in `bfuser.protocol`. `DirectoryBuilder` and
`DirectoryPlusBuilder` build owned entries and copy names into owned
`DirectoryEntry` values. Reply-taking callbacks can instead serialize
entries into `DirectoryScratch` and transfer it through `Reply.complete_directory_scratch`
or `Reply.complete_directory_plus_scratch`. The reply checks the request's byte limit and
borrows the serialized bytes when sending. A `DataReply.Vectored` reply accepts at most
`ENCODE_VECTORED_SEGMENTS_MAX` segments, counting empty ones; more fails with
`EncodeError.TooManySegments` before scanning segments.

`InitOptions` carries the session's ACL, default-permissions choice, and page size for
`max_pages`; the session or Linux adapter must supply the real page size.
`SessionLimits.validate` rejects out-of-range request, in-flight, deferred, interrupt,
worker, directory-scratch, and notification bounds; `Session.new_with_limits` and
`Session.new_with_owner_limits` return typed `SessionLimitsError` values instead of
asserting. `InterruptTracker.new_with_limits` takes `InterruptLimits`, and
`background_outcome` takes `BackgroundCaller`; `SessionInterrupt.new_state_with_limits`
replaces the removed capacity-only constructor. `Session` dispatches operations borrowed
from its request buffer and allocates
each serving worker's decode workspace before INIT. `DecodeScratch` pairs that workspace
with request-local borrows. `Connection` requires `receive_into`,
`receive_timeout_into`, and `send_encoded`; each transport receives into the
session's reusable request buffer and sends borrowed encoded parts. Request decoding preserves
the setxattr extension flags and non-wide `copy_file_range` length so dispatch can apply
the upstream `ENOTSUP` and 32-bit-count policies.

`Session` serving reads monotonic time through the `std.sys.Clock` capability; `Session.run`
and the background serving APIs require `std.sys.Clock` in `needs`. Callers provide
`std.sys.Clock.Live` for host time or `std.sys.Clock.Test` for virtual time, using
`std.sys.Clock.TestControl` to advance or reset it. Timed Linux reads in `LinuxConnection`,
`Connection.Linux`, and `Connection.LinuxWorkerPool`, plus the Linux mount and serve
entrypoints, require `std.sys.Clock` as well; `Kernel` no longer carries a monotonic clock
method.

For manually driven sessions, `Session.handshake_frame` returns `.Ready` when the final
INIT reply is queued. `Session.flush_replies` sends it and transitions the session to
Serving. The built-in serve loops send `EAGAIN` when a request that needs a reply cannot
enter the ordinary in-flight or deferred-reply table. FUSE_DESTROY has a reserved
acknowledgment path after the filesystem's `destroy` callback completes.

`bfuser.notifier` owns notification gating and delivery. `Notifier` is a small `Copy`
metadata handle that retains the kernel's offered capabilities and offered ABI through
`Notifier.new`, `Notifier.from_config`, `Notifier.from_negotiated`, or
`Notifier.from_session`. `from_session` returns `None` while the session is handshaking;
both it and `from_negotiated` use `Negotiated.kernel_capabilities` and the kernel-offered
`Negotiated.version`, not the `negotiated` requested intersection. Every operation gates
once and encodes through the shared notification layout. The
connection-bound methods (`inval_entry_connection`, `inval_inode_connection`,
`store_connection`, `delete_connection`, `expire_entry_connection`, `inc_epoch_connection`,
`prune_connection`, `resend_connection`, and `poll_connection`, plus
`PollNotifier.notify_connection`) send through `bfuser.session.Connection.send_encoded`
and preserve native errno values in `NotifierError.Connection`. The Linux implementation
accepts borrowed parts without an owned frame copy.
Inode range arguments use `InodeInvalidateRange { offset, length }`. Invoke these methods
inside the `provide` block that
supplies the owning session's `Connection`, such as the block serving `Session.run` or around
`Connection.Linux(transport.state())`; the notifier holds no connection or mount state and
does not create a rival connection. The callback methods (`inval_entry`, `inval_inode`,
`store`, `delete`, `expire_entry`, `inc_epoch`, `prune`, `resend`, `poll`, and
`PollNotifier.notify`) are the flattened byte seam for tests and examples, with callback I/O
failures in `NotifierError.Transport`. `PollNotifier` pairs a `PollHandle` with a notifier
value, exposes `handle()`, and consumes itself on `notify` or `notify_connection`.
`Unsupported` maps to `ENOTSUP`, `Encode` preserves record limit failures, and `.errno()`
keeps native connection errno values. Invalidation-style records (`inval_entry`, `inval_inode`,
`store`, `delete`, and `expire_entry`) ignore kernel `ENOENT` for an already absent cache
entry; `poll`, `inc_epoch`, `prune`, and `resend` preserve it. `expire_entry` and `resend` gate
on the kernel offer bits `FUSE_HAS_EXPIRE_ONLY` and `FUSE_HAS_RESEND`; `inc_epoch` and `prune`
gate on the componentwise lower of the kernel-offered ABI and this package's 7.47 ABI (7.44
and 7.45 respectively). The notifier only gates and sends the resend notification. Linux
rewrites resent request IDs with `FUSE_UNIQUE_RESEND` (`1 << 63`) and accepts answers only
under that resent ID; codec and session dispatch preserve the full received request ID in
the reply header. The notifier does not add ID rewriting, cancellation, or dedup behavior.
Privileged Linux arm64 runs record the `inval_entry` cached-entry refresh effect in
[L-sync-arm64-20261227-a](parity/evidence/L-sync-arm64-20261227-a.md), the delete,
`inc_epoch`, prune, and single-request resend effects in
[L-sync-arm64-20261227-d](parity/evidence/L-sync-arm64-20261227-d.md), and the live
synchronous and session-thread async absent-entry `ENOENT` behavior in
[L-sync-arm64-20261230-a](parity/evidence/L-sync-arm64-20261230-a.md) and
[L-async-arm64-20261230-a](parity/evidence/L-async-arm64-20261230-a.md); other live
async effects remain pending.

`bfuser.linux` owns backing registration. `Kernel.ioctl_backing_open` and
`Kernel.ioctl_backing_close` preserve the `fuse_backing_map { fd, flags, padding }` and `u32`
ioctl arguments for `FUSE_DEV_IOC_BACKING_OPEN`/`FUSE_DEV_IOC_BACKING_CLOSE`, and
`Kernel.Libc` packs their 16-byte and 4-byte payloads at the Linux request numbers. Raw
operations `bfuser.linux.BackingId.create_raw` and `close_raw` take a raw FUSE device fd
and transfer close responsibility to the caller. The managed `bfuser.linux.BackingId` is
linear: `BackingId.create(channel, fd)` or `BackingId.wrap_raw(channel, id)` observes a
`BackingChannel`; `close(move id)` sends the close ioctl only while a strong channel handle
still exists and ignores close errors like upstream `Drop`; `into_raw(move id)` transfers
close responsibility without an ioctl. `raw()`, `wire()`, `open_reply()`, and
`create_reply()` reuse one registration across open handles and encode through the real
codec into `bfuser.filesystem.OpenReply`/`CreateReply`. Linux `CREATE` replies are the
128-byte `struct fuse_entry_out` followed by the same 16-byte `struct fuse_open_out` used by
`OPEN`; from ABI 7.40 its trailing `backing_id` field carries the registration.
`CreateReply.ordinary` rejects `FOPEN_PASSTHROUGH` with `EINVAL` just like
`OpenReply.ordinary`; `CreateReply.passthrough` and `BackingId.create_reply` add the
passthrough flag and backing ID. `BackingEligibility.from_config` preflights the negotiated
ABI (capped at 7.47, minimum 7.40), `FUSE_PASSTHROUGH`, stack depth `1..=2`, and the
`FUSE_WRITEBACK_CACHE` conflict; kernel eligibility and failures (`EPERM`, `EINVAL`, `EBADF`,
`ELOOP`, `EOPNOTSUPP`, `ENOTTY`, `ENOENT`) remain ioctl errno values rather than being
rewritten.

`LinuxConnection` is linear and owns the single strong `BackingChannel` that owns its
descriptor lifetime. `LinuxConnection.backing_channel()` returns a strong share over that
same lifetime, so closing the connection handle keeps the descriptor open until every
strong channel handle closes; managed `BackingId` values hold only observer references and
do not keep it alive. Descriptor close and managed open/close ioctls run under the shared
lifetime lock, so the last close marks the descriptor closed before releasing the lock and
no managed operation can ioctl a closed or reused number. `BackingChannel.new` takes
ownership of a standalone descriptor and its last close closes it as well.

The live author fixture in `linux_backing_live_tests.blood` takes a strong
`LinuxConnection.backing_channel()` share into filesystem author state, creates one managed
`BackingId` on the first open through `BackingId.create`, reuses its wire ID across two
concurrent open handles, keeps it through both releases, and closes it while the connection
descriptor is still open. A second live case sends the same managed registration through
`CreateReply` from `Filesystem.create` for a kernel `FUSE_CREATE` open with `O_CREAT`,
reuses it for a later open of the created inode, and verifies backing bytes, writes, stat
size, release ordering, and close effect across the scoped client task. Both serve through
the existing `mount_direct`, `Session.run`, and `LinuxTransport` seams without a new
launcher or scheduler change. General session wiring that passes backing access to
open/create handlers through `RequestContext` remains pending; the live author layer stores
its own channel share instead.

`bfuser.linux.LinuxTransport` wraps one owned `LinuxConnection` for the session's
shareable `Connection` seam as `Connection.Linux`. `receive_into` and
`receive_timeout_into` set the destination length to the frame length without reducing
its reusable capacity. If the frame exceeds that capacity, the reader returns `EMSGSIZE`
and retains the buffered input.
The session keeps its request buffer initialized at the read size and decodes only the
returned frame prefix. When one complete frame occupies the buffered bytes at offset zero,
the Linux reader swaps buffers of the same capacity if the replacement is initialized
at the read size. The reader releases its lock before decode and dispatch. It copies
frames that start at a nonzero offset, leave unread bytes, or lack a compatible replacement
buffer. The reader retains partial frames and compacts unread bytes before another read if needed.
`send_encoded` hands borrowed `EncodedFrame` parts to
`LinuxConnection.write_encoded_frame`, which uses the connection's
init-time pre-allocated `WritevScratch` via `Kernel.writev_with_scratch` instead of
allocating descriptors per write. A reply that would exceed the `writev` iovec limit
coalesces its excess tail into bounded scratch. Write errno values pass through unchanged;
a short write reports `EIO`. The C bridge builds the `iovec` array on the stack. The connection remains
the descriptor owner: session end never closes it,
`close` closes it once through `LinuxConnection.close`, and `take_connection` hands the
same ownership back without closing. Read buffering and write serialization use separate
connection lanes, and each in-flight receive or send holds a strong `LinuxConnection`
handle over the shared `BackingChannel`; a blocked receive therefore does not block a
concurrent reply or notification, and `take_connection`/`close` defer the actual close
until in-flight syscalls finish rather than issuing them on a stale descriptor. This pure
transport adapter does not construct a `Session`. The Linux entrypoint constructs
`Session.new_with_owner_limits` with `Config.session_limits` and
`ProcessIdentity.effective_uid()` (`geteuid`, not `getuid`) before serving so the default
`SessionAcl.Owner` and `RootAndOwner` checks have the process effective owner UID.

`bfuser.linux.mount_and_serve`, `serve_mounted`, and `serve_device_fd` connect the mount,
ACL, transport, and synchronous session seams without duplicating session dispatch. They
accept the default single-worker configuration (`n_threads` absent or one, `clone_fd`
false) and reject other worker configurations with `ENOTSUP`. Linux validates the configured
frame bound before opening the device and caps INIT `max_write` to leave space for the request
headers. A mounted owner is unmounted
before the connection descriptor is closed on normal completion and on setup, session, or
unmount failures; an external device descriptor is closed after serving. `ServeOutcome`
carries the session outcome and unmount outcome, and `ServeError` identifies the failing
seam.

Scoped background serving uses Blood 0.0.30 `scope`/`fork` tasks for one real session
worker. `Session.with_background` and `Session.with_background_context` run INIT
synchronously, then execute the serve loop on one scoped worker while the caller body runs
on the caller's thread. They return `BackgroundResult<T>` with the body value and the
worker's `Result<SessionOutcome, SessionFailure>`. `SessionControl` is an independent
handle over the shared session state: `SessionControl.stop` is idempotent, refuses new
work, and makes the worker exit on its next poll. Background workers use
`Connection.receive_timeout_into` with `SESSION_BACKGROUND_POLL_NS`, so the Memory
and Linux transports notice stop while idle. When the body returns,
the worker is stopped and joined exactly once, the worker owns and releases the session,
and `Session.run_destroy`/`finish` run once. `body` is infallible in the `fails` row;
return a `Result` as its value when the caller needs an error channel. The worker closure
requires the Blood task rules for captured state and services, so non-shareable service
layers keep working through synchronous `Session.run` but are refused at a background
call site; `Session.with_background` is `@inline` so its body can use caller-side
capabilities, while the Linux wrappers below are ordinary callbacks and follow Blood's
conservative parallel-closure check for `std.tasks.Tasks` callers.

`serve_device_fd_background`, `serve_mounted_background`, and
`mount_and_serve_background` wrap the scoped worker for an external descriptor or an
owned mount. With `n_threads: Some(n)` they run `n` scoped workers with one synchronous
INIT, concurrent callbacks on different workers, one destroy/finish/flush, and one join.
`clone_fd: false` uses the shared `/dev/fuse` descriptor through the transport's
independent read and write lanes; `clone_fd: true` performs INIT on the original
connection through `Session.prepare_workers`, clones `n - 1` additional descriptors with
`LinuxConnection.clone_fd`, keeps the original descriptor for the mount control and
unmount liveness, and selects each worker task's own `LinuxTransport` state by
`std.tasks.job_id()` through `Connection.LinuxWorkerPool`. Replies carry the route of the
worker that read the request and `Connection.send_encoded` returns them on that worker's
descriptor. A partial clone failure closes the already-created clone transports and the
failed target fd, runs the prepared session's one-shot destroy, unmounts any owned mount,
and closes the original descriptor once. Normal shutdown stops and joins all workers,
closes cloned transports once, unmounts only if still attached, and closes the original
descriptor once; external-fd ownership still closes the original external descriptor
once. Shutdown uses timed receives with stop polling and separate transport read/write
lanes so an unmounted or stopped session does not leave a worker blocked on a receive or
stall a concurrent reply. The owned-mount path passes an independent
`LinuxMountControl` to the body: `LinuxMountControl.unmount` performs the direct lazy
detach using connection liveness polled from the raw fd, without taking the transport
read state lock, so it can run while workers are blocked reading. It returns
`.HelperRequired` when helper fallback is needed; final cleanup still runs full
`MountOwner.unmount` fallback. `BackgroundServeResult` and `BackgroundMountResult`
return the body value, session outcome, and unmount outcome. Clone setup failures map to
`ServeError.Session(SessionFailure.Connection(errno))`; `n_threads: Some(0)` remains
`ServeError.UnsupportedConfig(ENOTSUP)` before mounting.

`Session.with_background_workers` runs several scoped sync session workers over one
session state, reply outbox, and interrupt tracker. INIT still runs once synchronously
before the workers start; callbacks may execute concurrently on the scoped tasks, replies
may complete or flush from any worker or deferred caller, and interrupt tracking is shared
across workers. Each worker decrements the shared worker count on exit; while a destroy
request waits for active callbacks, idle workers keep receiving interrupts, and the last
worker runs the one-shot destroy/finish/flush. `SessionInterrupt.Live` uses one
`in_flight_requests_max`-sized request table shared by the worker tasks. It keeps each
worker's current request separate by `std.tasks.job_id()`. `cancel` and `cancel_all`
scan the shared table, and `finish` removes only the calling task's entry.
`SessionInterrupt.new_state_with_limits` validates limits before allocating the tables
and returns a typed `SessionLimitsError` on invalid configuration.

Foreground `mount_and_serve`, `serve_mounted`, and `serve_device_fd` remain single-worker
and reject `n_threads > 1` and `clone_fd` with `ENOTSUP`. The shared-FD background path
serializes receives on one connection read lane and shares its partial-read buffer, while
replies and notifications write on the separate write lane. The cloned-FD background path
uses per-worker transport lanes and routes replies back to the reading worker's
descriptor. Blood 0.0.30 requires shareable state for scoped workers and does not provide
detached task handles. An in-body unmount that needs helper fallback defers it to final
cleanup. Every `Connection` implementation must provide `receive_timeout_into` so a
background worker can observe a stop request while idle.

`bfuser.filesystem.Filesystem` is a Blood service. A filesystem layer can override a
subset of its methods, including methods that need host capabilities. Use
`Filesystem.Default` for the upstream defaults. The operation tests invoke the
service directly. Session policy such as caching an `ENOSYS` response belongs at
dispatch.

## Filesystem callbacks

All names in the table are operations on `bfuser.filesystem.Filesystem`. The result
column names types in `bfuser.filesystem` unless stated otherwise. The default is
`ENOSYS` where the last column does not name another outcome.

| Operations | Successful result | Default and contract |
| --- | --- | --- |
| `init`, `destroy` | `()` | No-op. `init` receives `KernelConfig` before the session serves requests. On failure, `InitError` preserves the mounter's I/O error and the optional native errno. The wire uses `EIO` if no native code was supplied. |
| `forget`, `batch_forget` | No reply | `forget` does nothing. `batch_forget` calls `forget` with each `Forget`. |
| `interrupt` | `()` | `ENOSYS` disables interrupts. A handler can return `EAGAIN` to ask the session to retry. The original request keeps its own result. |
| `lookup` | `EntryReply` | The inode generation and the separate name and attribute cache lifetimes travel with the attributes. |
| `getattr`, `setattr` | `AttrReply` | Both accept an optional open handle. `setattr` carries `SetAttr` and the Linux kill-suid/sgid request. |
| `statx` | `StatxReply` | Linux 7.39+. Carries the requested mask and can report birth time. The pinned kernel path discards reply attribute bits. `ENOSYS` allows fallback to `getattr`. |
| `readlink` | `DataReply` | Symlink contents are raw bytes. |
| `mknod`, `mkdir` | `EntryReply` | `Creation` carries parent, permissions, umask, owner, and security labels. `mknod` also takes file type and device number. |
| `symlink`, `link` | `EntryReply` | `EPERM`. Symlink targets may contain non-UTF-8 bytes. |
| `unlink`, `rmdir`, `rename` | `()` | `rename` takes caller flags and receives creation ownership only for a whiteout. Unhandled rename flags should return `EINVAL`. |
| `create`, `tmpfile` | `CreateReply` | Entry plus open reply. The kernel can fall back to `mknod` and `open` for `create`. `ENOSYS` on `tmpfile` makes future `O_TMPFILE` calls fail with `EOPNOTSUPP`. |
| `open`, `opendir` | `OpenReply` | Handle zero and empty reply flags. The kernel can suppress later opens after `ENOSYS` if the corresponding no-open capability is negotiated. |
| `read` | `DataReply` | A byte vector or a sequence of byte vectors. Cached reads should fill the request except at EOF or on error. Direct I/O can return a short count. |
| `write` | `WriteReply` | 32-bit count. The request includes write flags separately from open flags. With `FUSE_ASYNC_DIO`, a short direct write submitted through AIO or io_uring, or a short write to an `O_DIRECT` file, fails with `EIO`. |
| `flush`, `fsync`, `fsyncdir` | `()` | Flush may run repeatedly for duplicated descriptors. `fsync` and `fsyncdir` carry the data-only choice. |
| `release`, `releasedir` | `()` | Success. Release is the final callback for a handle. File release errors do not reach `close` or `munmap`. |
| `readdir`, `readdirplus` | `DirectoryReply`, `DirectoryPlusReply` | `DirectoryCookie` is an opaque resume token. The request supplies a byte limit. [#3][protocol] implements serialized bounds, including headers and alignment. An attributed entry that fits counts as a lookup except for `.` and `..`. `DirectoryPlusEntry.WithoutAttr` does not add a lookup or populate the inode cache. |
| `statfs` | `StatfsReply` | Empty counts, block size 512, name limit 255, and fragment size zero. |
| `access` | `()` | Takes an access mask. The kernel performs checks instead when `DefaultPermissions` applies. |
| `setxattr`, `removexattr` | `()` | `setxattr` carries Linux's ACL-related `kill_sgid` bit. There is no macOS resource fork position. A missing attribute uses `Errno.NO_XATTR`. |
| `getxattr`, `listxattr` | `XattrReply` | Size zero queries bytes required; otherwise answer with the bytes or `ERANGE`. List names are NUL-separated. `XattrReply.from_bytes` applies this size contract and `XattrReply.from_names` encodes the NUL-separated list first. |
| `getlk`, `setlk`, `flock` | `LockReply` for `getlk`; `()` otherwise | `flock` defaults to `setlk` on `0..=i64.MAX`, preserving owner, type, PID, and wait choice. The kernel negotiates POSIX and BSD flock separately. |
| `bmap` | `BlockReply` | Applies to block-device backed filesystems. |
| `ioctl` | `IoctlReply` | Integer result and bounded output bytes. The session rejects unrestricted ioctl with `ENOSYS` before calling the filesystem. Output longer than `out_size` is passed through; the kernel fails the call with `EIO`. |
| `poll` | `bfuser.flags.PollEvents` | `bfuser.flags.PollFlags.FUSE_POLL_SCHEDULE_NOTIFY` requests wakeups. The callback receives a `PollHandle` only when the kernel sets that bit. |
| `fallocate` | `()` | Uses file position, length, and allocation flags. |
| `lseek` | `SeekReply` | Uses file position and seek origin. |
| `copy_file_range` | `CopyReply` | Independent source and destination positions, 64-bit length and count, and a distinct 64-bit flag type. |
| `syncfs` | `()` | Whole-filesystem durability. On ordinary mounts the kernel offers `FUSE_HAS_SYNCFS` from ABI 7.47 only with `CAP_SYS_ADMIN` in the initial user namespace; otherwise `syncfs(2)` succeeds without a callback. `fuseblk` and virtiofs connections from `from_fd` get the call regardless. |

Rust binds a typed sync reply to the request and wraps typed async results in
futures. The foundation exposes the shared operation results and one set of
defaults through `Filesystem`. [#4][session] adds deferred sync completion with
abandonment returning `EIO`, and session-worker execution with selective
interruption. A callback can borrow request bytes. Work that keeps them after the
callback must own a copy. Sync interrupt delivery differs from async cancellation,
and forget never sends a reply. Tokio runtime modes are outside the contract.

## Values and serialization

| Upstream capability | Blood API |
| --- | --- |
| Request, inode, generation, file handle, and lock owner IDs | `bfuser.values.RequestId`, `INodeNo`, `Generation`, `FileHandle`, `LockOwner`. Root has inode number 1. |
| Credentials, creation ownership, and security labels | `bfuser.filesystem.RequestContext`, `bfuser.values.Owner`, `bfuser.filesystem.SecurityContext`. Caller UID and GID can be absent, independently of creation ownership. Labels use byte names and values. |
| Metadata, partial updates, and Unix times | `bfuser.values.FileType`, `FileAttr`, `StatxAttr`, `SetAttr`, `TimeOrNow`, `Timestamp`. `FileAttr.blocks` counts allocated 512-byte blocks. `StatxAttr` carries optional birth time separately. Filesystem authors construct `FileAttr` explicitly. Blood's portable `std.sys.Stat` lacks fields such as UID and allocated blocks, so there is no automatic conversion from it. |
| Linux mode, caller flags, reply flags, and capability flags | `bfuser.flags` has separate types for each flag domain, including `OpenFlags`, `FopenFlags`, and `InitFlags`. Exposing a bit does not mean a session requests it from the kernel. |
| Native errors and I/O conversion | `bfuser.errno.Errno.from_i32` preserves positive Linux codes and uses `EIO` for invalid numeric values. `from_io_parts` prefers a raw code and otherwise maps portable kinds, including `ENOTSUP` for unsupported I/O. `from_io_error` can recover only what Blood's `std.sys.IoError` retains. For example, Blood can collapse `EPERM` and `EACCES` to `.Denied`. |
| Seven upstream serializable types | Use `std.json.encode` and `std.json.decode<T>` for `FileType`, `FileAttr`, `RequestId`, `INodeNo`, `FileHandle`, `LockOwner`, and `Version`. Blood-native JSON is independent of FUSE frames and Rust Serde. |

## Session and Linux adapter capabilities

| Upstream capability | Foundation value and implementation issue |
| --- | --- |
| INIT ABI, offered flags, atomic add and remove, and negotiated limits | `Version`, `InitFlags`, and `KernelConfig`. The protocol layer implements handshake decisions, capability checks, defaults, limit setters, and INIT reply encoding; the session owns the handshake. |
| `mount`, `spawn_mount`, owned external `from_fd`, session `run` and `spawn` | `bfuser.linux.Config` records mount options, ACL, worker count, and fd cloning. The session owns readiness and INIT. The Linux adapter owns the mount and device fd. External fds carry no mount ownership. [#4][session], [#5][linux], [#6][helper]. |
| Unmounter, join, unmount-then-join, and background teardown | [#4][session] owns serving and destroy ordering. [#5][linux] owns native unmount and detach outcomes. |
| Kernel poll wakeup, entry and inode invalidation, store, delete, expiry, epoch, prune, and resend | `bfuser.notifier` implements ABI and capability gates, `ENOENT` handling, `PollNotifier`, and callback or connection-bound delivery. Codec and session dispatch preserve the kernel's resend high bit. [L-sync-arm64-20261227-a](parity/evidence/L-sync-arm64-20261227-a.md) verifies connection-bound entry invalidation; [L-sync-arm64-20261227-d](parity/evidence/L-sync-arm64-20261227-d.md) verifies delete, `inc_epoch`, prune, and single-request resend; [E-arm64-20261227-c](parity/evidence/E-arm64-20261227-c.md) records connection-bound example poll, inode invalidation/store, and entry invalidation/expiry; earlier callback-delivered smoke is in [E-arm64-20261227-b](parity/evidence/E-arm64-20261227-b.md). |
| Linux backing-file registration and passthrough | `OpenReply.passthrough` takes a wire `bfuser.filesystem.BackingId`, also usable in `CreateReply.passthrough`; `OpenReply.ordinary` and `CreateReply.ordinary` return `EINVAL` if given the passthrough flag. `bfuser.linux.BackingId` implements raw and managed registration lifetime, `BackingChannel` liveness, reuse helpers, the ioctl seam, and `BackingEligibility`. [P-arm64-20261227-a](parity/evidence/P-arm64-20261227-a.md) records the live open-reply path and [P-arm64-20261227-b](parity/evidence/P-arm64-20261227-b.md) records the live create-reply path; general session wiring through `RequestContext` remains pending. |

### Mount helper boundary and consumer authority

`bfuser.linux.mount` validates options, applies the upstream `AutoUnmount` plus
`Owner` helper-version rule when not root (`fusermount3` 3.15 or later), and
canonicalizes the mountpoint. It tries direct `mount(2)` when no `AutoUnmount`
is requested, falls back to a helper on `EPERM`, and otherwise uses the helper.
Discovery honors `FUSERMOUNT_PATH`, then probes `fusermount3`, `fusermount`,
`mount_fusefs`, and their `/sbin` and `/bin` locations. Helper options escape
Linux `fsname` values and append `allow_other` for non-owner ACLs.

`bfuser.linux.MountOwner.unmount` is independent of session serving. It lazily
detaches through `umount2(MNT_DETACH)`, falls back to `fusermount -u -q -z --`
on `EPERM`, skips unmount by path when the connection is already dead, and
releases an `AutoUnmount` watcher by closing its handoff socket and reaping the
helper. A failed unmount keeps the owner attached for retry.

A separate GNU/Linux consumer fetches `bfuser` with `allow_ffi: true` and grants
the capabilities its call path reaches: `.Fs`, `.Env`, and `.Process` for
`MountHelperHost.Live`, plus `.Stdio` and `.Clock` for session serving (and any
other capabilities its own entry uses). If the consumer root-provides
`std.os.Libc` as below, it also declares an empty `ffi: Ffi {}` in its own
package manifest. The production root wiring is:

```blood
provide {
    std.sys.Host,
    std.os.Libc,
    bfuser.linux.NativeMountSyscalls,
    bfuser.linux.NativeWritevSys,
    bfuser.linux.NativeProcessIdentity,
    bfuser.mount_helper.Native,
    bfuser.linux.MountSyscalls.Native,
    bfuser.linux.Kernel.Libc,
    bfuser.linux.MountHelperHost.Live,
    bfuser.linux.ProcessIdentity.Native,
} { ... }
```

The mount-helper handoff and detached watcher reaper use Blood code and
libc FFI. Close and reap cleanup failures report to stderr through `std.sys.Stdio`;
public helper, mount, and unmount entry points therefore require `std.sys.Stdio` in
their `needs` and preserve the original errno after reporting cleanup failures.
The package does not link libfuse. `mount` is the session-adapter seam:
the session owns INIT and request serving over `Mounted.connection`, while the
caller retains `Mounted.owner` for unmount and teardown.

## Backend availability

There is no live backend in the foundation. The planned GNU/Linux `/dev/fuse`
backend uses native FUSE with an ABI ceiling of 7.47. The negotiated ABI and kernel
offer determine whether a feature is usable. Unrestricted ioctl gets an explicit
`ENOSYS`. Unsupported notifier calls get `ENOTSUP`; connection-bound notifier methods send
through the session's `Connection` service, while callback methods remain for tests and
examples. An operation such as `statx` can stop arriving after `ENOSYS`.

Backing passthrough has deterministic adapter and reply-encoding tests plus a privileged
Linux arm64 live run recorded as [P-arm64-20261227-a](parity/evidence/P-arm64-20261227-a.md)
with direct `/dev/fuse`, FUSE ABI 7.45, root in the initial user namespace,
`CAP_SYS_ADMIN`, and `CONFIG_FUSE_PASSTHROUGH=y`. That run exercises backing bytes,
concurrent reuse of one backing ID, filesystem-supplied stat size, and backing open and
close effects. Live x86-64, live async, and full parity remain pending.

macOS backends are outside this Linux port. The upstream FSKit backend cannot
deliver Linux kernel notification effects and may report a successful `chown`
without a callback. Upstream experimental NFS does not deliver operations such as
xattr and `readdirplus`. Its successful store notification invalidates instead of
storing supplied bytes. `setvolname` is macOS-only and has no Linux callback here.
Linux io_uring transport, passthrough V2 `BACKING_CREATE`, and virtiofs-only
features are also outside scope at the pinned revision.

[fuser]: https://github.com/cberner/fuser/tree/b5b0f1d681914755582087bfe8b86bf754ff6509
[inventory]: https://github.com/vinimdocarmo/bfuser-sha256-archive/issues/3
[contract]: https://github.com/vinimdocarmo/bfuser-sha256-archive/issues/5
[protocol]: https://github.com/vinimdocarmo/bfuser/issues/3
[session]: https://github.com/vinimdocarmo/bfuser/issues/4
[linux]: https://github.com/vinimdocarmo/bfuser/issues/5
[helper]: https://github.com/vinimdocarmo/bfuser/issues/6
[notifier]: https://github.com/vinimdocarmo/bfuser/issues/7
[backing]: https://github.com/vinimdocarmo/bfuser/issues/8
