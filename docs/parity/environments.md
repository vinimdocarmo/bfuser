# Environments and evidence

Targets, environment metadata, coverage axes, the upstream test basis, and the
pending test lanes for the parity matrix. Four Linux arm64 evidence records
exist at this baseline: one mount-free deterministic record, one privileged live
backing passthrough record, one privileged live hello/null/simple smoke
record, and one privileged live notifier entry-invalidation record.

## Target toolchain

| Field | Required value |
| --- | --- |
| Reference revision | [fuser `b5b0f1d681914755582087bfe8b86bf754ff6509`][reference], manifest 0.23.0 |
| Blood version | 0.0.23 |
| Targets | `linux-x64` and `linux-arm64`, GNU Linux with glibc |
| Build floor | glibc 2.27 or later and Clang 16 or later on the Linux host. |
| Default CPU output | x86-64-v3 on x86-64 and Armv8.2-A with dot product and LSE on arm64. `BLOOD_CPU=generic` changes generated code and does not change the prebuilt Blood compiler's host requirement. |
| Planned FUSE ABI ceiling | 7.47. The kernel offer and negotiated flags decide which features are usable. |
| Excluded targets and runtimes | Non-GNU or other Linux libc/CPU targets, macOS backends, and Tokio-owned or host-runtime constructors |

## Environment metadata fields

Each run record stores these fields. Use `n/a` with a reason when a field does
not apply to the lane.

| Field | Recorded value | Required for |
| --- | --- | --- |
| `run_id` | Stable identifier that matches the evidence file name | every run |
| `bfuser_revision` | Tested commit of this repository | every run |
| `reference_revision` | `b5b0f1d681914755582087bfe8b86bf754ff6509` | every run |
| `blood_version` | `0.0.23` | every run |
| `target` | `linux-x64` or `linux-arm64` | every run |
| `cpu_mode` | `default` or the exact `BLOOD_CPU` setting | build and live run |
| `libc` | glibc version | build and live run |
| `kernel` | Kernel release from `uname -r` | live run |
| `fuse_abi_ceiling` | ABI advertised by the kernel or device | live run |
| `negotiated_abi` | ABI in the INIT exchange | live run |
| `negotiated_capabilities` | Accepted and refused INIT flags | live run |
| `mount_mode` | `direct`, `fusermount3`, `fusermount`, or `external_fd` | live run |
| `helper_version` | Helper binary version or `n/a` | live run with helper |
| `privilege` | UID, effective UID, capabilities, and user namespace | live run |
| `dev_fuse` | Presence and access check for `/dev/fuse` | live run |
| `fuse_conf` | Relevant `/etc/fuse.conf` settings such as `user_allow_other` | live run that uses ACL options |
| `workers` | Session worker count | live run |
| `descriptor_mode` | `shared` or `cloned` | live run with workers above one |
| `connection_kind` | Owned mount or external fd | live and connection run |
| `backing_mode` | None, backing open and close, or passthrough | backing run |
| `suite_revisions` | Upstream suite and runner revisions | suite run |
| `filters_and_exclusions` | Applied filters and recorded exclusions | suite run |
| `command` | Exact command line | every run |
| `started_at` | UTC timestamp | every run |
| `outcome` | Per-case `pass`, `fail`, `skipped`, or `unavailable` | every run |
| `artifacts` | Log or result file path or URL | every run |

## Coverage axes

Each axis value needs evidence on both targets unless the target does not support
the value. A run covers one or more values and records them in its metadata.

| Axis | Required values | Evidence required | Status |
| --- | --- | --- | --- |
| Target | `linux-x64`, `linux-arm64` | Build, mount-free, and live runs on both targets | partial: D-arm64, P-arm64, E-arm64, and L-sync-arm64 recorded; x64 build/mount-free and live runs pending [api, runner, live] |
| Mount mode | Direct, `fusermount3`, legacy `fusermount` | Live runs with each available mode per target | partial: arm64 direct and root AutoUnmount helper smoke recorded; unprivileged helper modes and x64 pending [mount, helper, live] |
| Privilege | Elevated with root or `CAP_SYS_ADMIN`, unprivileged | Live runs for each mode. Record effective IDs, capabilities, and helper availability. | partial: elevated arm64 root/CAP_SYS_ADMIN smoke recorded; unprivileged and x64 pending [mount, helper, live] |
| Descriptor topology | Shared `/dev/fuse` fd, cloned fd per worker with multiple workers | Live runs with `clone_fd` false and true and more than one worker | pending [mount, live] |
| Connection source | Owned mount, external fd | Mount-free socket or fd tests and live external connection run | pending [session, mount, live] |
| Backing | Backing open and close, passthrough | Live run with ABI 7.40 or later, root in the initial user namespace, and `CAP_SYS_ADMIN` | partial: P-arm64 direct passthrough recorded; x64 and live async pending [backing, live] |
| Interrupts | Sync `EINTR` and `EAGAIN` retry, sync `ENOSYS` disable, async interruptible cancellation | Deterministic frames and live blocked-request runs | partial: deterministic frame/tracker cases recorded; live and async pending [session, runner, live] |
| Notifications | Poll, entry invalidation, inode invalidation, store, delete, entry expiry, epoch, prune, resend | Deterministic encoding and gate tests plus live effect runs on capable ABIs | partial: deterministic encoding and gate cases recorded; PR-42 live sync cached-entry invalidation refresh recorded on arm64; other notification live effects and live async pending [notifier, runner, live] |
| Linux operations | Statx, tmpfile, security contexts, idmapped mounts, xattrs and ACLs, locks, bmap, ioctl, poll, fallocate, lseek, copy_file_range, syncfs | Per-callback rows and live runs on a capable kernel and ABI | partial: deterministic codec/session cells recorded; live runs pending [callbacks, live] |
| Serialization | Seven upstream Serde types as Blood-native JSON | Mount-free round trips on both targets and fetched-dependency build | partial: arm64 mount-free round trips recorded; x64 and fetched-dependency build pending [api, runner, fetched] |
| Session-thread async | All operation families without `interrupt` and with slice `forget` | Live async runs matching each live sync row | partial: arm64 hello/simple session-thread smoke recorded; full live async coverage pending [session, mount, live] |

## Upstream test basis

The port adapts the pinned upstream suites and examples with their revisions,
filters, and reasons. It does not select a smaller convenient subset.

| Upstream basis | Pinned revision | Required coverage |
| --- | --- | --- |
| Upstream Linux host, mount, session, and helper tests | Reference revision | Direct mount, both helpers, `AutoUnmount`, ACLs, shared and cloned descriptors, external-fd sessions, replacement and concurrent mounts, teardown and reaping, mount-table names, and mounted syscall cases such as statx, tmpfile, caller IDs, and blocked-request `EINTR`, including the `simple` smoke fixture. |
| pjdfstest | `d3beed6f5f15c204a8af3df2f518241931a42e94` | Sync and session-thread async Linux variants through the writable example filesystem. Tokio variant excluded. Upstream reported 205 files and 2,732 assertions per variant. |
| fuse-xfstests | `fleetfs-xfs-v2026.03.20` | Sync and session-thread async Linux variants, including separate idmapped-mount and POSIX ACL groups. Keep explicit exclusions and runner `Not run` records with a reason. |
| Example workflows | Reference revision | `hello`, `async_hello`, `null`, `simple`, `passthrough`, `passthrough_fork`, `ioctl`, `poll`, `poll_client`, `notify_inval_inode`, and `notify_inval_entry`. Port work is tracked in [#12][issue-12]. |
| Native serialization | Reference revision | Round trips for `FileType`, `FileAttr`, `RequestId`, `INodeNo`, `FileHandle`, `LockOwner`, and `Version` through Blood `std.json`. |
| Fetched consumer | #15 | A separate Blood consumer with no local path override fetches and locks a pinned `bfuser` revision on both targets, grants the documented FFI authority, builds any required native wrapper, and runs the documented protocol and real-mount checks through its normal build. |

Live runs must record early returns and missing prerequisites as `unavailable` or
`skipped`, not `pass`. Upstream cases can return early when the kernel ABI or
mount environment lacks idmap, statx, tmpfile, or fusectl support. Each live case
records both the kernel-visible result and the filesystem callback or reply where
that adds evidence.

The pinned pjdfstest and fuse-xfstests suites remain pending. The runnable
`examples/simple` package is currently an in-memory layer and rejects the pinned
upstream fixture flags `--data-dir`, `--suid`, `--dev`, `--idmap`, and
`--posix-acl`, as well as `--fsck`, extra workers, and `--clone-fd`. It also lacks
the extended simple callbacks and effects required by those suites: symlink,
hard link, mknod, tmpfile, xattr and POSIX ACL operations, locks, bmap, ioctl,
poll, fallocate, lseek, copy_file_range, syncfs, readdirplus, statx, and
durable/backing-file semantics. A suite run against this fixture would fail or
skip those paths and cannot meet #14 acceptance; see
[`examples/simple/README.md`](../../examples/simple/README.md) and the
[E-arm64 smoke record](evidence/E-arm64-20261227-a.md).

Linux live prerequisites include a FUSE kernel, accessible `/dev/fuse`, and
either permission to mount directly or a usable helper. Permission cases need
controlled users and `/etc/fuse.conf`. Backing passthrough additionally needs ABI
7.40 or later, root in the initial user namespace, and `CAP_SYS_ADMIN`.

## Pending test lanes

Each lane runs after its blockers land. Mount-free lanes must run on every change
on both targets. Live lanes record the environment metadata above and do not act
as universal claims.

| Lane | Scope | Targets | Trigger | Status |
| --- | --- | --- | --- | --- |
| `B-x64`, `B-arm64` | Blood build and API check for the package and public types | `linux-x64`, `linux-arm64` | Every change | pending [api, runner] |
| `D-x64`, `D-arm64` | Deterministic protocol tests through a socket pair or in-memory connection | `linux-x64`, `linux-arm64` | Every change | partial: [hosted mount-free tests passed on both targets](https://github.com/vinimdocarmo/bfuser/actions/runs/52080910247); the D-arm64 record maps a local run to individual rows, and remaining row-level evidence is pending |
| `L-sync-x64`, `L-sync-arm64` | Real mounts with a synchronous `Filesystem` across the coverage axes except backing passthrough (P lanes) | `linux-x64`, `linux-arm64` | Live environment run | partial: arm64 PR-42 cached-entry invalidation refresh recorded; other notification effects, axes, live async, and x86-64 pending [codec, session, callbacks, notifier, mount, helper, live] |
| `L-async-x64`, `L-async-arm64` | Real mounts with `AsyncFilesystem` on session threads across the coverage axes except backing passthrough (P lanes) | `linux-x64`, `linux-arm64` | Live environment run | pending [codec, session, callbacks, notifier, mount, helper, live] |
| `P-x64`, `P-arm64` | Backing passthrough live checks | `linux-x64`, `linux-arm64` | Live environment run | partial: P-arm64 direct privileged run recorded; P-x64 pending [backing, mount, live] |
| `E-x64`, `E-arm64` | Ported example workflows | `linux-x64`, `linux-arm64` | Live environment run | partial: E-arm64 hello/null/simple supported smoke recorded; x64 and remaining example workflows pending [examples, live] |
| `F-x64`, `F-arm64` | GitHub-fetched consumer build and checks | `linux-x64`, `linux-arm64` | Release pin | pending [fetched]: fixture added at `fixtures/fetched-consumer/`; canonical tag/commit locks and anonymous evidence remain pending because the canonical repository is private and has no release tag |

The native privileged `/dev/fuse` workflow
[`.github/workflows/live-linux.yml`](../../.github/workflows/live-linux.yml) is
prepared for the root live tests and the supported hello/null/simple smoke slice
on hosted `linux-x64` and `linux-arm64`, capturing kernel, runner, helper,
privilege, and per-case outcome metadata. No hosted live run or evidence record
exists yet. Pinned pjdfstest and fuse-xfstests are deliberately not bound to it
while `examples/simple` remains fixture-incompatible; a live run reports their
status separately as not run rather than counting them as passes. See
[`docs/ci.md`](../ci.md).

## Evidence ledger

Four evidence records exist at this baseline. Future records live under
`docs/parity/evidence/` and use the template in
[the evidence guide](evidence/README.md). Add one ledger row for each recorded
run and link it from the changed matrix cells.

| Evidence ID | Lane | Target | Environment summary | Scope | Outcome | Record |
| --- | --- | --- | --- | --- | --- | --- |
| D-arm64-20261227-a | D-arm64 | linux-arm64 | Ubuntu 20.04.6, glibc 2.31, Linux 7.0.14-linuxkit Docker container, Blood 0.0.23, mount-free | Deterministic codec/session tests for capability IDs in the run record | pass | [D-arm64-20261227-a](evidence/D-arm64-20261227-a.md) |
| P-arm64-20261227-a | P-arm64 | linux-arm64 | Ubuntu 20.04.6, glibc 2.31, Linux 7.0.14-linuxkit privileged Docker container, Blood 0.0.23, direct `/dev/fuse`, FUSE ABI 7.45 | Linux backing passthrough live test for the PR-51 open-reply path, PR-53, and PR-54 | pass | [P-arm64-20261227-a](evidence/P-arm64-20261227-a.md) |
| E-arm64-20261227-a | E-arm64 | linux-arm64 | Ubuntu 20.04.6, glibc 2.31, Linux 7.0.14-linuxkit privileged Docker container, Blood 0.0.23, `/dev/fuse`, direct + AutoUnmount helper, FUSE ABI 7.45 | Supported hello/null/simple smoke: sync, session-thread async, `--direct-io`, and `AutoUnmount` | pass | [E-arm64-20261227-a](evidence/E-arm64-20261227-a.md) |
| L-sync-arm64-20261227-a | L-sync-arm64 | linux-arm64 | Ubuntu 20.04.6, glibc 2.31, Linux 7.0.14-linuxkit privileged Docker container, Blood 0.0.23, direct `/dev/fuse`, FUSE ABI 7.45 | PR-42 live synchronous cached-entry invalidation refresh compared cached kernel stat with post-notification lookup | pass | [L-sync-arm64-20261227-a](evidence/L-sync-arm64-20261227-a.md) |

[reference]: https://github.com/cberner/fuser/tree/b5b0f1d681914755582087bfe8b86bf754ff6509
[issue-12]: https://github.com/vinimdocarmo/bfuser/issues/12
