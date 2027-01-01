# Environments and evidence

Targets, environment metadata, coverage axes, the upstream test basis, and the
pending test lanes for the parity matrix. The ledger below records local arm64
runs, hosted native Linux CI runs, the pjdfstest baseline failures and their
resolved local and hosted passes, the bounded fuse-xfstests baseline failures
plus the bounded arm64 extended-simple subset, and final arm64 three-phase
xfstests evidence. Hosted mount-free run `52728324197` at revision `75a4401`
passed on both targets with Blood 0.0.27 (466/466 tests each, `skipped=0`).
Row-level Build/API and deterministic protocol evidence for all 150 rows is
recorded in [D-arm64-20261230-a](evidence/D-arm64-20261230-a.md) (local native
linux-arm64 container at `937d9df`, 466/466) and
[D-x64-20261230-a](evidence/D-x64-20261230-a.md) (hosted run `52728324197` at
`75a4401` plus local QEMU x86-64 `blood check` at `937d9df`); the first hosted
row-level artifact dispatch [52850504680](https://github.com/vinimdocarmo/bfuser/actions/runs/52850504680)
is pending GitHub Actions runner availability after the 2026-12-30 incident.
Hosted live run
`52157641694` passed all 46 root-lane rows, the separate unprivileged helper row
(47 total, no not-applicable cases), the 7 host-suite config-absent/active rows,
and both pinned pjdfstest variants (205 files, 2,732 assertions each) on both
targets. Local arm64 pinned pjdfstest runs at `c9cb216` also passed all 2,732
assertions in sync and session-thread async with no exclusions, and the bounded
extended-simple arm64 subset at `9478429` passes its targeted main/ACL cases,
idmap `696`/`697`/`698`, and the local pjdfstest recheck. Final arm64
three-phase xfstests runs at code `bd0eb9f`/integration `775654b` resolve the
`e589b4d` fixture failures; only linuxkit environment/upstream-kernel
limitations remain. Local arm64 container validation at `b883ad7` of the newly
bound xfstests runner reproduces the full three-phase sync and session-thread
async outcomes, records every `Not run` entry with a distinct non-pass outcome,
and passes the new session-thread async backing tests (16/16 root live) and
legacy `fusermount` 2.9.9 sync/async helper cases (2/2). The hosted x86-64 and
arm64 rerun of the newly bound xfstests/legacy/async-backing steps was
dispatched but remained queued during the GitHub Actions incident and is not
claimed as run evidence. These scoped outcomes are recorded in the lanes below;
row outcomes remain pending wherever a required live scope is still unfilled.

## Target toolchain

| Field | Required value |
| --- | --- |
| Reference revision | [fuser `b5b0f1d681914755582087bfe8b86bf754ff6509`][reference], manifest 0.23.0 |
| Blood version | 0.0.30 |
| Targets | `linux-x64` and `linux-arm64`, GNU Linux with glibc |
| Build floor | glibc 2.27 or later and Clang 16 or later on x86-64 Linux hosts; Clang 18 or later on AArch64 Linux hosts (Apple Clang 17 or later on AArch64 macOS hosts). |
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
| `blood_version` | `0.0.30` | every run |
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
| Target | `linux-x64`, `linux-arm64` | Build, mount-free, and live runs on both targets | partial: hosted mount-free run 52728324197 at `75a4401` passed 466 tests on both targets and records [D-x64-20261230-a](evidence/D-x64-20261230-a.md) and [D-arm64-20261230-a](evidence/D-arm64-20261230-a.md) map all 150 rows to that unchanged test selection (arm64 also verified in local native container at `937d9df`; x64 also checked locally under QEMU at `937d9df`); hosted live run 52157641694 at `775654b` records live, pjdfstest sync/async, and example evidence on both targets; full live parity axes remain pending [live] and the canonical fetched consumer remains pending [fetched] |
| Mount mode | Direct, `fusermount3`, legacy `fusermount` | Live runs with each available mode per target | partial: hosted x64/arm64 and local arm64 direct, root/non-root AutoUnmount helper, helper-disabled direct mount, host-suite ACL config phases, and unprivileged helper fallback with fusermount3 3.14.0 recorded; local arm64 legacy `fusermount` 2.9.9 sync/async owner mount/read/deny/unmount passes; hosted x64/arm64 legacy rerun still pending queued CI ([L-sync-arm64-20261230-b](evidence/L-sync-arm64-20261230-b.md)) [mount, helper, live] |
| Privilege | Elevated with root or `CAP_SYS_ADMIN`, unprivileged | Live runs for each mode. Record effective IDs, capabilities, and helper availability. | partial: elevated root/CAP_SYS_ADMIN, unprivileged uid/euid 1001 CapEff 0 helper fallback, and host-suite multi-user uid 1002/1003/1004 ACL phases recorded on hosted x64/arm64; broader unprivileged coverage pending [mount, helper, live] |
| Descriptor topology | Shared `/dev/fuse` fd, cloned fd per worker with multiple workers | Live runs with `clone_fd` false and true and more than one worker | pass (hosted x64/arm64 root-live aggregate includes 2-worker shared-FD and cloned-FD background tests; example smokes also cover 2-worker shared/cloned FD) ([L-sync-x64-20261227-c](evidence/L-sync-x64-20261227-c.md), [L-sync-arm64-20261227-e](evidence/L-sync-arm64-20261227-e.md)) |
| Connection source | Owned mount, external fd | Mount-free socket or fd tests and live external connection run | pending [session, mount, live] |
| Backing | Backing open and close, passthrough | Live run with ABI 7.40 or later, root in the initial user namespace, and `CAP_SYS_ADMIN` | partial: local P-arm64 open and create-reply passthrough recorded; local arm64 container at `b883ad7` passes the new session-thread async backing open/create live tests in the 16/16 root-live selection; hosted x64/arm64 prior run includes both sync backing tests (14/14 root-live aggregate) and passthrough probe result=supported (init offer 7.45/FUSE_PASSTHROUGH, backing_open id=1, close ok); example passthrough/passthrough_fork smokes pass sync/async/auto-unmount; per-backing-test ABI/flags not printed and hosted async-backing rerun pending queued CI ([L-sync-arm64-20261230-b](evidence/L-sync-arm64-20261230-b.md)) [backing, live] |
| Interrupts | Sync `EINTR` and `EAGAIN` retry, sync `ENOSYS` disable, async interruptible cancellation | Deterministic frames and live blocked-request runs | partial: deterministic frame/tracker cases recorded; live and async pending [session, runner, live] |
| Notifications | Poll, entry invalidation, inode invalidation, store, delete, entry expiry, epoch, prune, resend | Deterministic encoding and gate tests plus live effect runs on capable ABIs | partial: deterministic notification records and notifier gates/errors in [D-arm64-20261230-a](evidence/D-arm64-20261230-a.md), arm64 live connection-bound poll/invalidate/store/expiry in [E-arm64-20261227-c](evidence/E-arm64-20261227-c.md), earlier callback-seam examples in [E-arm64-20261227-b](evidence/E-arm64-20261227-b.md), connection-bound entry invalidation in [L-sync-arm64-20261227-a](evidence/L-sync-arm64-20261227-a.md), delete/inc_epoch/prune/resend in [L-sync-arm64-20261227-d](evidence/L-sync-arm64-20261227-d.md), live arm64 absent-entry ENOENT ignore sync and async in [L-sync-arm64-20261230-a](evidence/L-sync-arm64-20261230-a.md) and [L-async-arm64-20261230-a](evidence/L-async-arm64-20261230-a.md), and hosted x64/arm64 notifier named tests with exact scoped ABI diagnostics plus effect smokes; live async effect coverage beyond absent-entry pending [live] |
| Linux operations | Statx, tmpfile, security contexts, idmapped mounts, xattrs and ACLs, locks, bmap, ioctl, poll, fallocate, lseek, copy_file_range, syncfs | Per-callback rows and live runs on a capable kernel and ABI | partial: deterministic codec/session cells recorded; hosted x64/arm64 restricted-ioctl, poll, symlink, hard-link, persistence, and mount-flag smokes; hosted x64/arm64 pinned pjdfstest sync/async pass covers simple-supported POSIX paths; bounded arm64 xfstests subsets at `9478429` cover tmpfile, fallocate zero range, xattr/ACL paths, and idmap `696`/`697`/`698`; final arm64 three-phase runs at `bd0eb9f`/`775654b` pass fixture tests with only linuxkit environment limitations (`generic/633`/`644`/`689`), upstream-kernel idmapped `696`/`697` EOVERFLOW, and `generic/699` not run ([sync e](evidence/XFSTESTS-sync-arm64-20261227-e.md), [async e](evidence/XFSTESTS-async-arm64-20261227-e.md)); local arm64 new runner at `b883ad7` reproduces both variants and classifies every `Not run` entry as a separate non-pass outcome ([sync a](evidence/XFSTESTS-sync-arm64-20261230-a.md), [async a](evidence/XFSTESTS-async-arm64-20261230-a.md)); x86-64 full matrix, security contexts, locks, bmap, and other live operations remain pending [callbacks, live] |
| Serialization | Seven upstream Serde types as Blood-native JSON | Mount-free round trips on both targets and fetched-dependency build | partial: hosted mount-free selection passed on both targets at `75a4401` and is mapped row by row in [D-x64-20261230-a](evidence/D-x64-20261230-a.md) and [D-arm64-20261230-a](evidence/D-arm64-20261230-a.md); fetched-dependency build pending [fetched] |
| Session-thread async | All operation families without `interrupt` and with slice `forget` | Live async runs matching each live sync row | partial: local arm64 and hosted x64/arm64 async_hello, hello/simple/passthrough, persistence, symlink/hard-link, and worker smokes recorded; local arm64 and hosted x64/arm64 pinned pjdfstest session-thread async passes (2,732/2,732 assertions each) recorded; final arm64 session-thread async three-phase xfstests at `bd0eb9f`/`775654b` passes fixture tests with only linuxkit environment limitations (`generic/633`/`644`/`689`) and upstream-kernel idmapped `696`/`697` EOVERFLOW ([async e](evidence/XFSTESTS-async-arm64-20261227-e.md)); local arm64 at `b883ad7` adds session-thread async backing open/create live tests and the bound xfstests runner ([async a](evidence/XFSTESTS-async-arm64-20261230-a.md), [L-sync-arm64-20261230-b](evidence/L-sync-arm64-20261230-b.md)); full live async matrix coverage pending [session, mount, live] |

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

The pinned suites are not yet fully satisfied on both targets. A local Linux
arm64 pjdfstest baseline at revision `1658f60`, before hard-link and launcher
changes, ran both sync
([PJDFS-sync-arm64-20261227-a](evidence/PJDFS-sync-arm64-20261227-a.md)) and
session-thread `--async`
([PJDFS-async-arm64-20261227-a](evidence/PJDFS-async-arm64-20261227-a.md)) over
205 files and 2,732 assertions with no upstream exclusions or test edits. Each
failed 268 assertions across 24 files (2,464 passed, 0 skipped, 0 not-run).
Those failures were pending fixture compatibility, not parity passes. The
recorded failures included the then-missing hard links plus path-search,
sticky-directory, ownership, and timestamp permission checks.

After the hard-link changes and the directory search, sticky-directory, chown,
and timestamp permission fixes in `c9cb216`, the pinned pjdfstest
[sync](evidence/PJDFS-sync-arm64-20261227-b.md) and
[session-thread async](evidence/PJDFS-async-arm64-20261227-b.md) local arm64 runs
pass all 2,732 assertions across 205 files with no exclusions, skipped, or
not-run cases. The hosted required pjdfstest step at `41a3baf` passes both
variants on both targets with no exclusions: x86-64
[sync](evidence/PJDFS-sync-x64-20261227-a.md) and
[async](evidence/PJDFS-async-x64-20261227-a.md), and arm64
[sync](evidence/PJDFS-sync-arm64-20261227-c.md) and
[async](evidence/PJDFS-async-arm64-20261227-c.md), each 205 files and 2,732 of
2,732 assertions. The latest hosted run at `775654b` keeps both targeted
variants passing with 205 files and 2,732 assertions each (the earlier `0e97d80`
run also passed). The bounded
extended-simple arm64 recheck at `9478429` also keeps local pjdfstest sync and
async at 205 files and 2,732 assertions each
([XFSTESTS-subset-arm64-20261227-a](evidence/XFSTESTS-subset-arm64-20261227-a.md)).
The launcher supports `--suid`, `--dev`, positive `--n-threads N`, `--clone-fd`,
`--idmap`, and `--posix-acl`, and adds extended callbacks and bounded
incremental persistence. Locks, bmap, ioctl, poll, and complete backing/sparse
semantics remain gaps for full xfstests and #14.

Historical local Linux arm64 fuse-xfstests baselines at revision `06551c1` used
the documented three-phase runner and a `fusermount3`-mode `examples/simple
--data-dir --auto-unmount` fixture. Both hit their bounded timeouts in the main
auto phase and are recorded honestly as failures pending fixture compatibility,
not parity passes: the 30-minute sync run
([XFSTESTS-sync-arm64-20261227-a](evidence/XFSTESTS-sync-arm64-20261227-a.md))
reached 66 of 723 included main tests (11 passed, `generic/013` failed with exit
137/output mismatch and a separate OOM kill was logged, 53 not run with inline
reasons, and `generic/075` terminated at timeout); the 15-minute async run
([XFSTESTS-async-arm64-20261227-a](evidence/XFSTESTS-async-arm64-20261227-a.md))
reached 9 of 723 (4 passed, 4 not run, `generic/013` terminated). Both runs
recorded `--idmap`/`--posix-acl` rejected with exit 2; later fixture changes add
those flags and extended callbacks, with bounded targeted xfstests subsets and
the ACL/idmap cases passing. Preparation root cause was missing
`pkg-config`/`pkg.m4` plus stale configure state; `prepare-suites.sh` now checks
prerequisites and cleans stale configure state. No exclusions or tests were
edited or weakened, and no phase or matrix cell is marked pass.

After the bounded write log (`fc4d2b5`) and signal-preserving runner (`15c74ca`)
landed in `b461302`, local arm64 sync and session-thread async baselines were
rerun with the same documented three-phase contract. The bounded log made heavy
tests fast (`generic/001` 2 s, `generic/075` 1 s in both variants), but both main
phases still hit bounded timeouts and are failures, not passes: the 30-minute
sync run
([XFSTESTS-sync-arm64-20261227-b](evidence/XFSTESTS-sync-arm64-20261227-b.md))
reached `Ran: 272` of 723 included main tests (`Not run: 151`, `Failures: 87`,
`Failed 87 of 272 tests`; 33 passed, 87 failed, 151 not run, 19 expunged,
`generic/292` interrupted) and its runner preserved the partial result tree and
terminated metadata before the outer timeout returned 137 after its 30 s
kill-after; the 20-minute async
run
([XFSTESTS-async-arm64-20261227-b](evidence/XFSTESTS-async-arm64-20261227-b.md))
reached `Ran: 326` (`Not run: 202`, `Failures: 80`, `Failed 80 of 326 tests`;
43 passed, 80 failed, 202 not run, 25 expunged, `generic/355` interrupted) and
was cleaned up cleanly after `TERM`. Both records expose new fixture blockers:
repeated `persistent simple store is already locked` mount-log messages (10
sync, 28 async) break rapid cycle/remount paths; `generic/125`/`126` show
permission-semantics mismatches; and shared-host global OOM kills of `fuser`
start at `generic/125` in sync (anon-rss 1.33 GB; 75 captured fuser OOM kills
plus 6 other host OOM dmesg captures) and `generic/285` in async (anon-rss
typically ~4.5-5.3 GB, min ~3.7 GB; 61 captured fuser OOM kills), producing
`_check_dmesg` cascades. At that revision, `--idmap` and `--posix-acl` were
rejected with exit 2, so the 7 idmapped and 13 ACL tests could not mount or
execute. No exclusions or tests were edited and no parity cell is marked pass.

At `bb59a18` the disk-backed content store removed the OOM kills and slowness:
local arm64 sync and session-thread async full three-phase baselines
([XFSTESTS-sync-arm64-20261227-c](evidence/XFSTESTS-sync-arm64-20261227-c.md),
[XFSTESTS-async-arm64-20261227-c](evidence/XFSTESTS-async-arm64-20261227-c.md))
both completed within the 1800 s bound (566 s sync, 590 s async) with no
timeout, termination metadata, or OOM (`memory.peak` 2.30 GB, `oom_kill` 0).
Both are still failures, not parity passes: sync main `Ran: 723` (115 passed,
90 failed, 518 not run, 58 expunged; `Failed 90 of 723 tests`), idmapped
`Failed 6 of 8`, ACL `Failed 1 of 15`; async main `Ran: 723` (116 passed, 94
failed, 513 not run, 58 expunged; `Failed 94 of 723 tests`), idmapped `Failed 6
of 8`, ACL `Failed 1 of 15`. The observed phase selection is 723 main + 8
idmapped (`-g idmapped -e generic/645`) + 15 ACL = 746 tests; earlier records
labeled it 743 with 7 idmapped and 13 ACL. Remaining blockers are the
`persistent simple store is already locked` rapid-remount race (118 sync / 123
async mount-log lines causing 77 / 81 main failures), permission/ownership
mismatches (9 main plus ACL `generic/318`), and functional mismatches
(`generic/285` SEEK_HOLE, `generic/528` btime, `generic/633` fscaps,
`generic/697` POSIX ACL/setgid) plus idmapped failures (`generic/633`, `644`,
`689`, `696`, `697`, `698`). No exclusions or tests were edited and no parity
cell is marked pass.

At historical integration `e589b4d` (code fixes `8c11a5d`), fresh arm64 sync and
session-thread async full three-phase baselines
([XFSTESTS-sync-arm64-20261227-d](evidence/XFSTESTS-sync-arm64-20261227-d.md),
[XFSTESTS-async-arm64-20261227-d](evidence/XFSTESTS-async-arm64-20261227-d.md))
completed within the 1800 s bound (704 s sync, 694 s async) in the same fresh
disposable container with no timeout, termination metadata, OOM, or mount-lock
log lines (`memory.peak` 2.11 GB cumulative, `oom_kill` 0). Both remain failures,
not parity passes: sync and async main `Ran: 723` (158 passed, 2 failed:
`generic/633`/`697`; 563 not run, 58 expunged; `Failed 2 of 723 tests`),
idmapped `Failed 5 of 8` (`generic/633`, `644`, `689`, `696`, `697`;
`generic/656`/`698` pass, `generic/699` not run, `generic/645` expunged), and
ACL `Passed all 15 tests` (12 executed passes, 3 not run). Environment-limited
failures are `generic/633` (main/idmapped) and `generic/644` (idmapped) from
linuxkit FUSE `security.capability` getxattr `EINVAL`, and `generic/689`
(idmapped) from linuxkit tmpfs/userns ACL `EOPNOTSUPP`. Remaining real fixture
failures at this historical commit were `generic/697` (main/idmapped ACL/setgid
create; fixed by `bd0eb9f`) and `generic/696` (idmapped `O_TMPFILE` `EOVERFLOW`;
passes in main; later attributed to upstream linuxkit kernel limitation). A fresh sync rerun superseded imported fix-agent
sync logs, which showed `generic/696`/`697` passing and lacked the full result
tree and revision metadata. The observed phase selection remains 746 tests; no
exclusions or tests were edited, and no all-746 claim is made.

At final code commit `bd0eb9f` (integration `775654b`), fresh arm64 sync and
session-thread async full three-phase runs supersede that historical `e589b4d`
baseline:
[XFSTESTS-sync-arm64-20261227-e](evidence/XFSTESTS-sync-arm64-20261227-e.md)
and
[XFSTESTS-async-arm64-20261227-e](evidence/XFSTESTS-async-arm64-20261227-e.md).
The main phase reports `Failed 1 of 723 tests` with only the environment-limited
linuxkit `generic/633` failure, 563 `Not run` tests with reasons, and 58 pinned
upstream expunged exclusions; `generic/696`/`697` pass in main. ACL reports
`Passed all 15 tests` (12 executed passes, 3 not run; `generic/697` passes).
Idmapped passes `generic/656`/`698`; `generic/633`/`644`/`689` are
environment-limited and `generic/696`/`697` fail only with
`openat_tmpfile_supported` EOVERFLOW due upstream Linux commit `539dce114465`
(`fs: refuse O_TMPFILE creation with an unmapped fsuid or fsgid`), not fixture
failures; `generic/699` is not run. Runner `exit_status` remains 1 from those
environment/upstream-kernel limitations. No linux x86-64 xfstests or full-parity
claim is made.

Bounded arm64 extended-simple subsets at revision `9478429` are recorded in
[XFSTESTS-subset-arm64-20261227-a](evidence/XFSTESTS-subset-arm64-20261227-a.md)
and are not a full 743-test matrix pass. The targeted main sync log lists
`generic/001`/`004`/`008`/`013`/`020`/`037`/`075` as executed passes with
`generic/012`/`032` `Not run` for fiemap; the async log lists the same seven
executed passes and `Passed all 7 tests`. ACL sync and async each ran nine tests
(`generic/099`, `105`, `237`, `307`, `319`, `375`, `389`, `444`, `697`) and
reported `Passed all 9 tests`. Idmap sync and async passed `generic/696`/`697`/
`698`; `generic/644` and `generic/689` failed with environment-limited fscaps/
setfacl output (sync idmap also recorded `generic/699` not run for overlayfs
idmapped layers). The same record's pjdfstest recheck logs report `Files=205,
Tests=2732` and `Result: PASS` in sync and async. Full fuse-xfstests, x86-64
suite evidence, and the canonical fetched consumer remain pending.

Hosted live run `52157641694` at `775654b` records the same five named
notifier-test ABI diagnostics on both hosted kernels `7.0.0-1020-azure`:
negotiated 7.45, offered `0x5ff73fffffb`, reply `0x60408021`, negotiated
`0x20408021` where printed, and kernel capabilities `0x5ff33fffffb`. These are
scoped to those tests and kernels. The passthrough probe observed INIT offer 7.45
and `backing_open`/`close` ok (`result=supported`). No case was not-applicable.
The separate unprivileged helper pass, 46 root-lane rows (14/14 aggregate plus
45 smoke commands), host-suite config-absent (4/4) and config-active (3/3)
rows, and both hosted pjdfstest variants (205 files, 2,732 assertions each)
passed on both targets; records are
[L-sync-x64-20261227-f](evidence/L-sync-x64-20261227-f.md) and
[L-sync-arm64-20261227-h](evidence/L-sync-arm64-20261227-h.md). Hosted mount-free
run `52728324197` at `75a4401` passed 466 tests per target with `blood check` ok
and Blood 0.0.27; row-level evidence for all 150 matrix rows is recorded in
[D-x64-20261230-a](evidence/D-x64-20261230-a.md) (hosted aggregate plus local
emulated x64 check) and [D-arm64-20261230-a](evidence/D-arm64-20261230-a.md)
(local native linux-arm64 container at `937d9df`, 466/466); the hosted row-level
artifact dispatch 52850504680 is pending runner availability. The prior hosted
runs remain recorded in their own evidence records.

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
| `B-x64`, `B-arm64` | Blood build and API check for the package and public types | `linux-x64`, `linux-arm64` | Every change | pass: hosted mount-free run 52728324197 at `75a4401` passed `blood check` on both targets with Blood 0.0.27; local emulated x64 check at `937d9df` also passed; all 150 row Build/API cells recorded in [D-x64](evidence/D-x64-20261230-a.md) and [D-arm64](evidence/D-arm64-20261230-a.md) |
| `D-x64`, `D-arm64` | Deterministic protocol tests through a socket pair or in-memory connection | `linux-x64`, `linux-arm64` | Every change | pass: hosted run 52728324197 at `75a4401` passed 466/466 mount-free tests per target (`skipped=0`); local native linux-arm64 container at `937d9df` passed 466/466 and wrote row-level results for all 150 rows; `scripts/parity/mount-free-map.tsv` maps each row to its tests and the workflow uploads `mount-free-parity-<target>` artifacts; hosted row-level dispatch 52850504680 pending runner availability ([D-x64](evidence/D-x64-20261230-a.md), [D-arm64](evidence/D-arm64-20261230-a.md)) |
| `L-sync-x64`, `L-sync-arm64` | Real mounts with a synchronous `Filesystem` across the coverage axes except backing passthrough (P lanes) | `linux-x64`, `linux-arm64` | Live environment run | partial: hosted live run 52157641694 records 46 root-lane rows (14/14 live aggregate + 45 smoke commands), separate unprivileged pass, and host-suite config-absent 4/4 plus config-active 3/3 rows on both targets, with 0 not-applicable; local arm64 at `b883ad7` passes 16/16 root live (including new async backing tests) and legacy fusermount sync/async host-suite 2/2 ([L-sync-arm64-20261230-b](evidence/L-sync-arm64-20261230-b.md)); local arm64 entry invalidation, effect examples, and delete/inc_epoch/prune/resend recorded; hosted rerun with legacy/xfstests pending queued CI; remaining axes pending |
| `L-async-x64`, `L-async-arm64` | Real mounts with `AsyncFilesystem` on session threads across the coverage axes except backing passthrough (P lanes) | `linux-x64`, `linux-arm64` | Live environment run | partial: hosted x64/arm64 async_hello, hello/simple/passthrough async smokes, shared/cloned worker smokes, sync/async persistence, symlink, and hard-link smokes, host-suite RootAndOwner/rejection async cases, and bounded arm64 xfstests async ACL/idmap subsets recorded; local arm64 at `b883ad7` adds session-thread async backing tests and full three-phase xfstests async results ([async a](evidence/XFSTESTS-async-arm64-20261230-a.md), [L-sync-arm64-20261230-b](evidence/L-sync-arm64-20261230-b.md)); full live async matrix coverage pending [codec, session, callbacks, mount, helper, live] |
| `P-x64`, `P-arm64` | Backing passthrough live checks | `linux-x64`, `linux-arm64` | Live environment run | partial: P-arm64 local direct privileged open and create-reply runs recorded; local arm64 container at `b883ad7` passes new session-thread async backing open/create live tests in 16/16 root live; hosted x64/arm64 prior root-live aggregate includes both sync backing tests and passthrough probe supported, with passthrough/fork example smokes sync/async/auto-unmount; per-backing-test ABI/flags not printed and hosted async-backing rerun pending queued CI ([L-sync-arm64-20261230-b](evidence/L-sync-arm64-20261230-b.md)) [backing, mount, live] |
| `E-x64`, `E-arm64` | Ported example workflows | `linux-x64`, `linux-arm64` | Live environment run | pass (hosted live run 52157641694 passed all 45 example smoke commands on both targets, including async_hello, symlink/hard-link persistence, effects, and passthrough/fork; pinned pjdfstest is a separate hosted pass lane and xfstests/canonical consumer remain pending) ([L-sync-x64-20261227-f](evidence/L-sync-x64-20261227-f.md), [L-sync-arm64-20261227-h](evidence/L-sync-arm64-20261227-h.md)) |
| `PJDFS-sync` | Pinned pjdfstest synchronous variant through `examples/simple` with no upstream exclusions | `linux-x64`, `linux-arm64` | Fixture compatibility and disposable privileged Linux environment | pass on hosted x64 and arm64 at `41a3baf`, `0e97d80`, and `775654b` (205 files, 2,732/2,732 assertions each, no exclusions) ([PJDFS-sync-x64-20261227-a](evidence/PJDFS-sync-x64-20261227-a.md), [PJDFS-sync-arm64-20261227-c](evidence/PJDFS-sync-arm64-20261227-c.md), [L-sync-x64-20261227-f](evidence/L-sync-x64-20261227-f.md), [L-sync-arm64-20261227-h](evidence/L-sync-arm64-20261227-h.md), [XFSTESTS-sync-arm64-20261227-e](evidence/XFSTESTS-sync-arm64-20261227-e.md)); historical baseline failures resolved |
| `PJDFS-async` | Pinned pjdfstest session-thread `--async` variant through `examples/simple` with no upstream exclusions | `linux-x64`, `linux-arm64` | Fixture compatibility and disposable privileged Linux environment | pass on hosted x64 and arm64 at `41a3baf`, `0e97d80`, and `775654b` (205 files, 2,732/2,732 assertions each, no exclusions) ([PJDFS-async-x64-20261227-a](evidence/PJDFS-async-x64-20261227-a.md), [PJDFS-async-arm64-20261227-c](evidence/PJDFS-async-arm64-20261227-c.md), [L-sync-x64-20261227-f](evidence/L-sync-x64-20261227-f.md), [L-sync-arm64-20261227-h](evidence/L-sync-arm64-20261227-h.md), [XFSTESTS-async-arm64-20261227-e](evidence/XFSTESTS-async-arm64-20261227-e.md)); historical baseline failures resolved |
| `XFSTESTS-subset` | Bounded extended-simple subsets through `examples/simple` (not the full matrix) | `linux-arm64` | Fixture subset run | partial: bounded arm64 subset at `9478429` passes targeted main, ACL 9/9, and idmap `696`/`697`/`698` (sync/async), with `644`/`689` environment-limited and local pjdfstest still 205 files/2,732 assertions each ([XFSTESTS-subset-arm64-20261227-a](evidence/XFSTESTS-subset-arm64-20261227-a.md)); not full 743-test matrix |
| `XFSTESTS-sync`, `XFSTESTS-async` | Full pinned fuse-xfstests matrix through `examples/simple` | `linux-x64`, `linux-arm64` | Fixture compatibility and disposable privileged Linux environment | partial: full arm64 runs at code `bd0eb9f`/integration `775654b` pass fixture tests; main reports only environment-limited `generic/633` (563 not run, 58 expunged), ACL `Passed all 15 tests`, idmapped `656`/`698` pass with `633`/`644`/`689` environment-limited and `696`/`697` upstream-kernel EOVERFLOW limitation, `699` not run; historical `e589b4d` fixture failures fixed ([sync e](evidence/XFSTESTS-sync-arm64-20261227-e.md), [async e](evidence/XFSTESTS-async-arm64-20261227-e.md)); new bound runner validates both variants on local arm64 at `b883ad7`, recording every `Not run`/excluded outcome separately as non-pass ([sync a](evidence/XFSTESTS-sync-arm64-20261230-a.md), [async a](evidence/XFSTESTS-async-arm64-20261230-a.md)); hosted x86-64/arm64 rerun pending queued CI [live] |
| `F-x64`, `F-arm64` | GitHub-fetched consumer build and checks | `linux-x64`, `linux-arm64` | Release pin | pending [fetched]: fixture added at `fixtures/fetched-consumer/`; canonical tag/commit locks and anonymous evidence remain pending because the canonical repository is private and has no release tag; no hosted live or mount-free run exercised the canonical consumer |

The native `/dev/fuse` workflow
[`.github/workflows/live-linux.yml`](../../.github/workflows/live-linux.yml)
passed its latest hosted live run, [52157641694](https://github.com/vinimdocarmo/bfuser/actions/runs/52157641694),
on `775654b` for both hosted `linux-x64` and `linux-arm64`. Per-target root,
unprivileged, host-suite, smoke, and separate pjdfstest summary evidence is
[L-sync-x64-20261227-f](evidence/L-sync-x64-20261227-f.md) and
[L-sync-arm64-20261227-h](evidence/L-sync-arm64-20261227-h.md). Each target
reported 46 root-lane rows (`root-live-tests` 14/14 plus 45 smoke commands), the
separate unprivileged helper row (47 total), host-suite config-absent 4/4 and
config-active 3/3 rows, and pjdfstest sync plus async passes of 205 files and
2,732 assertions, all `pass` with exit 0; `optional_not_applicable_cases=0`; the
passthrough probe reported `result=supported`. Hosted mount-free run 52728324197
passed 466 tests per target at `75a4401` with Blood 0.0.27; row-level evidence
for all 150 rows is recorded in [D-x64-20261230-a](evidence/D-x64-20261230-a.md)
and [D-arm64-20261230-a](evidence/D-arm64-20261230-a.md), and hosted row-level
artifact dispatch 52850504680 is pending runner availability. The previous hosted
runs and resolved test-race run remain recorded in their own records.
`fuse-xfstests` fixture parity is recorded for arm64 at `bd0eb9f`/`775654b` in
[XFSTESTS-sync-arm64-20261227-e](evidence/XFSTESTS-sync-arm64-20261227-e.md)
and [XFSTESTS-async-arm64-20261227-e](evidence/XFSTESTS-async-arm64-20261227-e.md);
x86-64 full matrix and canonical fetched-consumer were not exercised. Notifier
ABI diagnostics are scoped to those tests and hosted kernels, not all kernels.
See [`docs/ci.md`](../ci.md).

## Evidence ledger

Evidence records are listed below. Future records live under
`docs/parity/evidence/` and use the template in
[the evidence guide](evidence/README.md). Add one ledger row for each recorded
run and link it from the changed matrix cells.

| Evidence ID | Lane | Target | Environment summary | Scope | Outcome | Record |
| --- | --- | --- | --- | --- | --- | --- |
| D-arm64-20261227-a | D-arm64 | linux-arm64 | Ubuntu 20.04.6, glibc 2.31, Linux 7.0.14-linuxkit Docker container, Blood 0.0.23, mount-free | Deterministic codec/session tests for capability IDs in the run record | pass | [D-arm64-20261227-a](evidence/D-arm64-20261227-a.md) |
| P-arm64-20261227-a | P-arm64 | linux-arm64 | Ubuntu 20.04.6, glibc 2.31, Linux 7.0.14-linuxkit privileged Docker container, Blood 0.0.23, direct `/dev/fuse`, FUSE ABI 7.45 | Linux backing passthrough live test for the PR-51 open-reply path, PR-53, and PR-54 | pass | [P-arm64-20261227-a](evidence/P-arm64-20261227-a.md) |
| P-arm64-20261227-b | P-arm64 | linux-arm64 | Ubuntu 20.04.6, glibc 2.31, Linux 7.0.14-linuxkit privileged Docker container, Blood 0.0.23, direct `/dev/fuse`, kernel ABI 7.45 image | Linux backing passthrough live create-reply path for PR-51, PR-53, and PR-54 | pass | [P-arm64-20261227-b](evidence/P-arm64-20261227-b.md) |
| E-arm64-20261227-a | E-arm64 | linux-arm64 | Ubuntu 20.04.6, glibc 2.31, Linux 7.0.14-linuxkit privileged Docker container, Blood 0.0.23, `/dev/fuse`, direct + AutoUnmount helper, FUSE ABI 7.45 | Supported hello/null/simple smoke: sync, session-thread async, `--direct-io`, and `AutoUnmount` | pass | [E-arm64-20261227-a](evidence/E-arm64-20261227-a.md) |
| L-sync-arm64-20261227-a | L-sync-arm64 | linux-arm64 | Ubuntu 20.04.6, glibc 2.31, Linux 7.0.14-linuxkit privileged Docker container, Blood 0.0.23, direct `/dev/fuse`, FUSE ABI 7.45 | PR-42 live synchronous cached-entry invalidation refresh compared cached kernel stat with post-notification lookup | pass | [L-sync-arm64-20261227-a](evidence/L-sync-arm64-20261227-a.md) |
| L-sync-x64-20261227-a | L-sync-x64 (also E-x64) | linux-x64 | Ubuntu 24.04.5 hosted runner, glibc 2.39, Linux 7.0.0-1020-azure x86_64, Blood 0.0.23, root `/dev/fuse`, fusermount3 3.14.0, ABI unknown | Hosted Live Linux CI run 52107453646: aggregate 7/7 root live tests and nine hello/null/simple smoke commands | pass | [L-sync-x64-20261227-a](evidence/L-sync-x64-20261227-a.md) |
| L-sync-arm64-20261227-b | L-sync-arm64 (also E-arm64) | linux-arm64 | Ubuntu 24.04.5 hosted runner, glibc 2.39, Linux 7.0.0-1020-azure aarch64, Blood 0.0.23, root `/dev/fuse`, fusermount3 3.14.0, ABI unknown | Hosted Live Linux CI run 52107453646: aggregate 7/7 root live tests and nine hello/null/simple smoke commands | pass | [L-sync-arm64-20261227-b](evidence/L-sync-arm64-20261227-b.md) |
| E-arm64-20261227-b | E-arm64 | linux-arm64 | Ubuntu 20.04.6, glibc 2.31, Linux 7.0.14-linuxkit privileged Docker container, Blood 0.0.23, direct `/dev/fuse` and `fusermount3` | Live smoke for runnable effect examples: ioctl, poll + poll_client, notify_inval_inode, notify_inval_entry | pass | [E-arm64-20261227-b](evidence/E-arm64-20261227-b.md) |
| L-sync-x64-20261227-b | L-sync-x64 (also E-x64) | linux-x64 | Ubuntu 24.04.5 hosted runner, glibc 2.39, Linux 7.0.0-1020-azure x86_64, Blood 0.0.23, root + unprivileged uid 1001, `/dev/fuse`, fusermount3 3.14.0; notifier test observed negotiated 7.45 | Hosted Live Linux CI run 52110121016: 9/9 root live aggregate (shared/cloned FD workers), unprivileged helper fallback, 11 smoke/persistence cases | pass | [L-sync-x64-20261227-b](evidence/L-sync-x64-20261227-b.md) |
| L-sync-arm64-20261227-c | L-sync-arm64 (also E-arm64) | linux-arm64 | Ubuntu 24.04.5 hosted runner, glibc 2.39, Linux 7.0.0-1020-azure aarch64, Blood 0.0.23, root + unprivileged uid 1001, `/dev/fuse`, fusermount3 3.14.0; notifier test observed negotiated 7.45 | Hosted Live Linux CI run 52110121016: 9/9 root live aggregate (shared/cloned FD workers), unprivileged helper fallback, 11 smoke/persistence cases; prior failed run retained as resolved test race | pass | [L-sync-arm64-20261227-c](evidence/L-sync-arm64-20261227-c.md) |
| PJDFS-sync-arm64-20261227-a | PJDFS-sync (pjdfstest baseline) | linux-arm64 | Ubuntu 24.04.5, glibc 2.39, Linux 7.0.14-linuxkit privileged Docker container without host mounts, Blood 0.0.23, root `/dev/fuse`, fusermount3 3.14.0, `examples/simple --data-dir --auto-unmount` | Pinned pjdfstest `d3beed6` synchronous variant, no upstream exclusions: 205 files, 2,732 assertions, 2,464 passed, 268 failed, 0 skipped, 0 not-run | fail (baseline pending compatibility; not a parity pass) | [PJDFS-sync-arm64-20261227-a](evidence/PJDFS-sync-arm64-20261227-a.md) |
| PJDFS-async-arm64-20261227-a | PJDFS-async (pjdfstest baseline) | linux-arm64 | Ubuntu 24.04.5, glibc 2.39, Linux 7.0.14-linuxkit privileged Docker container without host mounts, Blood 0.0.23, root `/dev/fuse`, fusermount3 3.14.0, `examples/simple --async --data-dir --auto-unmount` | Pinned pjdfstest `d3beed6` session-thread async variant, no upstream exclusions: 205 files, 2,732 assertions, 2,464 passed, 268 failed, 0 skipped, 0 not-run | fail (baseline pending compatibility; not a parity pass) | [PJDFS-async-arm64-20261227-a](evidence/PJDFS-async-arm64-20261227-a.md) |
| PJDFS-sync-arm64-20261227-b | PJDFS-sync | linux-arm64 | Ubuntu 24.04.5, glibc 2.39, Linux 7.0.14-linuxkit privileged Docker container without host mounts, Blood 0.0.23, root `/dev/fuse`, fusermount3 3.14.0, `examples/simple --data-dir --suid --dev --auto-unmount` | Pinned pjdfstest `d3beed6` synchronous variant at `c9cb216`, no upstream exclusions: 205 files, 2,732 assertions, all passed, 0 failed/skipped/not-run; resolves recorded arm64 baseline failures | pass (local arm64 only; not x86-64 or hosted) | [PJDFS-sync-arm64-20261227-b](evidence/PJDFS-sync-arm64-20261227-b.md) |
| PJDFS-async-arm64-20261227-b | PJDFS-async | linux-arm64 | Ubuntu 24.04.5, glibc 2.39, Linux 7.0.14-linuxkit privileged Docker container without host mounts, Blood 0.0.23, root `/dev/fuse`, fusermount3 3.14.0, `examples/simple --async --data-dir --suid --dev --auto-unmount` | Pinned pjdfstest `d3beed6` session-thread async variant at `c9cb216`, no upstream exclusions: 205 files, 2,732 assertions, all passed, 0 failed/skipped/not-run; resolves recorded arm64 baseline failures | pass (local arm64 only; not x86-64 or hosted) | [PJDFS-async-arm64-20261227-b](evidence/PJDFS-async-arm64-20261227-b.md) |
| PJDFS-sync-x64-20261227-a | PJDFS-sync | linux-x64 | Ubuntu 24.04.5 hosted runner, glibc 2.39, Linux 7.0.0-1020-azure x86_64, Blood 0.0.23, root `/dev/fuse`, fusermount3 3.14.0, `examples/simple --data-dir --suid --dev --auto-unmount` | Pinned pjdfstest `d3beed6` synchronous variant at `41a3baf`, no upstream exclusions: 205 files, 2,732 assertions, all passed, 0 failed/skipped/not-run | pass (hosted linux-x64) | [PJDFS-sync-x64-20261227-a](evidence/PJDFS-sync-x64-20261227-a.md) |
| PJDFS-async-x64-20261227-a | PJDFS-async | linux-x64 | Ubuntu 24.04.5 hosted runner, glibc 2.39, Linux 7.0.0-1020-azure x86_64, Blood 0.0.23, root `/dev/fuse`, fusermount3 3.14.0, `examples/simple --async --data-dir --suid --dev --auto-unmount` | Pinned pjdfstest `d3beed6` session-thread async variant at `41a3baf`, no upstream exclusions: 205 files, 2,732 assertions, all passed, 0 failed/skipped/not-run | pass (hosted linux-x64) | [PJDFS-async-x64-20261227-a](evidence/PJDFS-async-x64-20261227-a.md) |
| PJDFS-sync-arm64-20261227-c | PJDFS-sync | linux-arm64 | Ubuntu 24.04.5 hosted runner, glibc 2.39, Linux 7.0.0-1020-azure aarch64, Blood 0.0.23, root `/dev/fuse`, fusermount3 3.14.0, `examples/simple --data-dir --suid --dev --auto-unmount` | Pinned pjdfstest `d3beed6` synchronous variant at `41a3baf`, no upstream exclusions: 205 files, 2,732 assertions, all passed, 0 failed/skipped/not-run | pass (hosted linux-arm64) | [PJDFS-sync-arm64-20261227-c](evidence/PJDFS-sync-arm64-20261227-c.md) |
| PJDFS-async-arm64-20261227-c | PJDFS-async | linux-arm64 | Ubuntu 24.04.5 hosted runner, glibc 2.39, Linux 7.0.0-1020-azure aarch64, Blood 0.0.23, root `/dev/fuse`, fusermount3 3.14.0, `examples/simple --async --data-dir --suid --dev --auto-unmount` | Pinned pjdfstest `d3beed6` session-thread async variant at `41a3baf`, no upstream exclusions: 205 files, 2,732 assertions, all passed, 0 failed/skipped/not-run | pass (hosted linux-arm64) | [PJDFS-async-arm64-20261227-c](evidence/PJDFS-async-arm64-20261227-c.md) |
| E-arm64-20261227-c | E-arm64 | linux-arm64 | Ubuntu 20.04.6, glibc 2.31, Linux 7.0.14-linuxkit privileged Docker container, Blood 0.0.23, direct `/dev/fuse` and `fusermount3` | Connection-bound background effect example smokes plus targeted live notifier and ioctl regression | pass | [E-arm64-20261227-c](evidence/E-arm64-20261227-c.md) |
| L-sync-arm64-20261227-d | L-sync-arm64 | linux-arm64 | Ubuntu 20.04.6, glibc 2.31, Linux 7.0.14-linuxkit privileged Docker container, Blood 0.0.23, direct `/dev/fuse`, FUSE ABI 7.45 | PR-45/47/48/49 live synchronous delete, epoch, prune, and resend effects through `Session.with_background_context` and owned connection | pass | [L-sync-arm64-20261227-d](evidence/L-sync-arm64-20261227-d.md) |
| L-sync-x64-20261227-c | L-sync-x64 (also E-x64) | linux-x64 | Ubuntu 24.04.5 hosted runner, glibc 2.39, Linux 7.0.0-1020-azure x86_64, Blood 0.0.23, root + unprivileged uid 1001, `/dev/fuse`, fusermount3 3.14.0, notifier diagnostics negotiated 7.45, probe supported | Hosted Live Linux CI run 52118219591: 46 root-lane rows (14/14 live aggregate incl notifier rest + backing create, 45 smoke commands) + unprivileged pass = 47 rows, 0 not-applicable | pass | [L-sync-x64-20261227-c](evidence/L-sync-x64-20261227-c.md) |
| L-sync-arm64-20261227-e | L-sync-arm64 (also E-arm64) | linux-arm64 | Ubuntu 24.04.5 hosted runner, glibc 2.39, Linux 7.0.0-1020-azure aarch64, Blood 0.0.23, root + unprivileged uid 1001, `/dev/fuse`, fusermount3 3.14.0, notifier diagnostics negotiated 7.45, probe supported | Hosted Live Linux CI run 52118219591: 46 root-lane rows (14/14 live aggregate incl notifier rest + backing create, 45 smoke commands) + unprivileged pass = 47 rows, 0 not-applicable | pass | [L-sync-arm64-20261227-e](evidence/L-sync-arm64-20261227-e.md) |
| L-sync-x64-20261227-d | L-sync-x64 (also E-x64, host-suite) | linux-x64 | Ubuntu 24.04.5 hosted runner, glibc 2.39, Linux 7.0.0-1020-azure x86_64, Blood 0.0.23, root + unprivileged uid 1001 + host-suite users uid 1002/1003/1004, `/dev/fuse`, fusermount3 3.14.0, notifier diagnostics negotiated 7.45, probe supported | Hosted Live Linux CI run 52123959641: 46 root-lane rows (14/14 live aggregate incl notifier rest + backing create, 45 smoke commands) + unprivileged pass = 47 rows, host-suite absent 4/4 + active 3/3, 0 not-applicable | pass | [L-sync-x64-20261227-d](evidence/L-sync-x64-20261227-d.md) |
| L-sync-arm64-20261227-f | L-sync-arm64 (also E-arm64, host-suite) | linux-arm64 | Ubuntu 24.04.5 hosted runner, glibc 2.39, Linux 7.0.0-1020-azure aarch64, Blood 0.0.23, root + unprivileged uid 1001 + host-suite users uid 1002/1003/1004, `/dev/fuse`, fusermount3 3.14.0, notifier diagnostics negotiated 7.45, probe supported | Hosted Live Linux CI run 52123959641: 46 root-lane rows (14/14 live aggregate incl notifier rest + backing create, 45 smoke commands) + unprivileged pass = 47 rows, host-suite absent 4/4 + active 3/3, 0 not-applicable | pass | [L-sync-arm64-20261227-f](evidence/L-sync-arm64-20261227-f.md) |
| L-sync-x64-20261227-e | L-sync-x64 (also E-x64, host-suite) | linux-x64 | Ubuntu 24.04.5 hosted runner, glibc 2.39, Linux 7.0.0-1020-azure x86_64, Blood 0.0.23, root + unprivileged uid 1001 + host-suite users uid 1002/1003/1004, `/dev/fuse`, fusermount3 3.14.0, notifier diagnostics negotiated 7.45, probe supported | Hosted Live Linux CI run 52133247220: 46 root-lane rows (14/14 live aggregate incl notifier rest + backing create, 45 smoke commands) + unprivileged pass = 47 rows, host-suite absent 4/4 + active 3/3, pjdfstest sync/async 205 files/2,732 assertions each, 0 not-applicable | pass | [L-sync-x64-20261227-e](evidence/L-sync-x64-20261227-e.md) |
| L-sync-arm64-20261227-g | L-sync-arm64 (also E-arm64, host-suite) | linux-arm64 | Ubuntu 24.04.5 hosted runner, glibc 2.39, Linux 7.0.0-1020-azure aarch64, Blood 0.0.23, root + unprivileged uid 1001 + host-suite users uid 1002/1003/1004, `/dev/fuse`, fusermount3 3.14.0, notifier diagnostics negotiated 7.45, probe supported | Hosted Live Linux CI run 52133247220: 46 root-lane rows (14/14 live aggregate incl notifier rest + backing create, 45 smoke commands) + unprivileged pass = 47 rows, host-suite absent 4/4 + active 3/3, pjdfstest sync/async 205 files/2,732 assertions each, 0 not-applicable | pass | [L-sync-arm64-20261227-g](evidence/L-sync-arm64-20261227-g.md) |
| XFSTESTS-sync-arm64-20261227-a | XFSTESTS-sync (fuse-xfstests baseline) | linux-arm64 | Ubuntu 24.04.5, glibc 2.39, Linux 7.0.14-linuxkit privileged Docker container without host mounts, Blood 0.0.23, root `/dev/fuse`, fusermount3 3.14.0, `examples/simple --data-dir --auto-unmount` | Pinned fuse-xfstests `2fde5ed` synchronous documented runner under 1800 s timeout: main phase reached 66/723 included tests (11 pass, generic/013 failure exit 137/output mismatch with separate OOM kill logged, 53 not run, generic/075 terminated); idmapped/ACL phases not reached; `--idmap`/`--posix-acl` mount probes fail exit 2 | fail (baseline incomplete pending compatibility; not a parity pass) | [XFSTESTS-sync-arm64-20261227-a](evidence/XFSTESTS-sync-arm64-20261227-a.md) |
| XFSTESTS-async-arm64-20261227-a | XFSTESTS-async (fuse-xfstests baseline) | linux-arm64 | Ubuntu 24.04.5, glibc 2.39, Linux 7.0.14-linuxkit privileged Docker container without host mounts, Blood 0.0.23, root `/dev/fuse`, fusermount3 3.14.0, `examples/simple --async --data-dir --auto-unmount` | Pinned fuse-xfstests `2fde5ed` session-thread async documented runner under 900 s timeout: main phase reached 9/723 included tests (4 pass, 4 not run, generic/013 terminated); idmapped/ACL phases not reached; `--idmap`/`--posix-acl` mount probes fail exit 2 | fail (baseline incomplete pending compatibility; not a parity pass) | [XFSTESTS-async-arm64-20261227-a](evidence/XFSTESTS-async-arm64-20261227-a.md) |
| XFSTESTS-sync-arm64-20261227-b | XFSTESTS-sync (fuse-xfstests baseline) | linux-arm64 | Ubuntu 24.04.5, glibc 2.39, Linux 7.0.14-linuxkit privileged Docker container without host mounts, Blood 0.0.23, root `/dev/fuse`, fusermount3 3.14.0, `examples/simple --data-dir --auto-unmount` at `b461302` | Pinned fuse-xfstests `2fde5ed` synchronous documented runner under 1800 s timeout: main `Ran: 272`, 33 pass, 87 fail (store lock/permission/OOM cascade), 151 not run, 19 expunged, generic/292 interrupted; 451 main not reached plus idmapped(7)/ACL(13) not executed; partial results tree/terminated metadata preserved | fail (baseline incomplete pending compatibility; not a parity pass) | [XFSTESTS-sync-arm64-20261227-b](evidence/XFSTESTS-sync-arm64-20261227-b.md) |
| XFSTESTS-async-arm64-20261227-b | XFSTESTS-async (fuse-xfstests baseline) | linux-arm64 | Ubuntu 24.04.5, glibc 2.39, Linux 7.0.14-linuxkit privileged Docker container without host mounts, Blood 0.0.23, root `/dev/fuse`, fusermount3 3.14.0, `examples/simple --async --data-dir --auto-unmount` at `b461302` | Pinned fuse-xfstests `2fde5ed` session-thread async documented runner under 1200 s timeout: main `Ran: 326`, 43 pass, 80 fail (store lock/permission/OOM cascade), 202 not run, 25 expunged, generic/355 interrupted; 397 main not reached plus idmapped(7)/ACL(13) not executed; partial results tree/terminated metadata preserved | fail (baseline incomplete pending compatibility; not a parity pass) | [XFSTESTS-async-arm64-20261227-b](evidence/XFSTESTS-async-arm64-20261227-b.md) |
| XFSTESTS-sync-arm64-20261227-c | XFSTESTS-sync (fuse-xfstests baseline) | linux-arm64 | Ubuntu 24.04.5, glibc 2.39, Linux 7.0.14-linuxkit privileged Docker container without host mounts, Blood 0.0.23, root `/dev/fuse`, fusermount3 3.14.0, disk-backed `examples/simple --data-dir --auto-unmount` at `bb59a18` | Pinned fuse-xfstests `2fde5ed` synchronous documented runner, 1800 s bound, completed in 566 s with no timeout/OOM: main `Ran: 723`, 115 pass, 90 fail (77 store-lock mount, 9 permission, 4 functional), 518 not run, 58 expunged; idmapped `Ran: 8`, 1 pass/6 fail/1 not run (`generic/645` expunged); ACL `Ran: 15`, 11 pass/1 fail/3 not run; 118 `already locked` mount-log lines | fail (full baseline completed but fixture/behavior failures remain; not a parity pass) | [XFSTESTS-sync-arm64-20261227-c](evidence/XFSTESTS-sync-arm64-20261227-c.md) |
| XFSTESTS-async-arm64-20261227-c | XFSTESTS-async (fuse-xfstests baseline) | linux-arm64 | Ubuntu 24.04.5, glibc 2.39, Linux 7.0.14-linuxkit privileged Docker container without host mounts, Blood 0.0.23, root `/dev/fuse`, fusermount3 3.14.0, disk-backed `examples/simple --async --data-dir --auto-unmount` at `bb59a18` | Pinned fuse-xfstests `2fde5ed` session-thread async documented runner, 1800 s bound, completed in 590 s with no timeout/OOM: main `Ran: 723`, 116 pass, 94 fail (81 store-lock mount, 9 permission, 4 functional), 513 not run, 58 expunged; idmapped `Ran: 8`, 1 pass/6 fail/1 not run (`generic/645` expunged); ACL `Ran: 15`, 11 pass/1 fail/3 not run; 123 `already locked` mount-log lines | fail (full baseline completed but fixture/behavior failures remain; not a parity pass) | [XFSTESTS-async-arm64-20261227-c](evidence/XFSTESTS-async-arm64-20261227-c.md) |
| XFSTESTS-sync-arm64-20261227-d | XFSTESTS-sync (historical fuse-xfstests baseline; fixed by bd0eb9f) | linux-arm64 | Ubuntu 24.04.5, glibc 2.39, Linux 7.0.14-linuxkit privileged Docker container without host mounts, Blood 0.0.23, root `/dev/fuse`, fusermount3 3.14.0, disk-backed `examples/simple --data-dir --auto-unmount` at `e589b4d` | Fresh pinned fuse-xfstests `2fde5ed` synchronous full three-phase run, 1800 s bound, completed in 704 s with no timeout/OOM/lock lines: main `Ran: 723`, 158 pass, 2 fail (`generic/633` env-limited, `generic/697` real fixture), 563 not run, 58 expunged; idmapped `Ran: 8`, 2 pass/5 fail (env-limited `633`/`644`/`689`; real fixture `696`/`697`)/1 not run (`645` expunged); ACL `Ran: 15`, 12 pass/0 fail/3 not run (`Passed all 15 tests`); all other executed tests pass; imported fix-agent sync log superseded by fresh rerun | fail (environment-limited plus remaining fixture failures; not a parity pass); historical fixture failures fixed by bd0eb9f, see XFSTESTS-sync-arm64-20261227-e or XFSTESTS-async-arm64-20261227-e | [XFSTESTS-sync-arm64-20261227-d](evidence/XFSTESTS-sync-arm64-20261227-d.md) |
| XFSTESTS-async-arm64-20261227-d | XFSTESTS-async (historical fuse-xfstests baseline; fixed by bd0eb9f) | linux-arm64 | Ubuntu 24.04.5, glibc 2.39, Linux 7.0.14-linuxkit privileged Docker container without host mounts, Blood 0.0.23, root `/dev/fuse`, fusermount3 3.14.0, disk-backed `examples/simple --async --data-dir --auto-unmount` at `e589b4d` | Fresh pinned fuse-xfstests `2fde5ed` session-thread async full three-phase run, 1800 s bound, completed in 694 s with no timeout/OOM/lock lines: main `Ran: 723`, 158 pass, 2 fail (`generic/633` env-limited, `generic/697` real fixture), 563 not run, 58 expunged; idmapped `Ran: 8`, 2 pass/5 fail (env-limited `633`/`644`/`689`; real fixture `696`/`697`)/1 not run (`645` expunged); ACL `Ran: 15`, 12 pass/0 fail/3 not run (`Passed all 15 tests`); all other executed tests pass | fail (environment-limited plus remaining fixture failures; not a parity pass); historical fixture failures fixed by bd0eb9f, see XFSTESTS-sync-arm64-20261227-e or XFSTESTS-async-arm64-20261227-e | [XFSTESTS-async-arm64-20261227-d](evidence/XFSTESTS-async-arm64-20261227-d.md) |
| XFSTESTS-subset-arm64-20261227-a | XFSTESTS-subset (bounded arm64) | linux-arm64 | Linux 7.0.14-linuxkit aarch64 host, `fuse.fuser`, extended `examples/simple` at `9478429` (subset logs do not capture libc, privilege, ABI, helper, or exact commands) | Bounded local arm64 subsets: targeted main sync/async executed passes 001/004/008/013/020/037/075 (sync also `Not run` 012/032 for fiemap); ACL 9/9 each variant; idmap 696/697/698 pass each variant with 644/689 environment-limited failures; local pjdfstest sync/async `Files=205, Tests=2732`, `Result: PASS` | pass (bounded subset only; not full 743-test xfstests matrix or full row outcome; idmap 644/689 environment-limited) | [XFSTESTS-subset-arm64-20261227-a](evidence/XFSTESTS-subset-arm64-20261227-a.md) |
| D-x64-20261227-a | D-x64 (hosted mount-free) | linux-x64 | Hosted `ubuntu-24.04` runner at `775654b`, workflow `BLOOD_VERSION: 0.0.23`, mount-free | Hosted Mount-free CI run 52157641756: `blood check` ok, two advice-only lint messages, `blood test --skip-tag live` picked/executed/passed 377/377, skipped 0 | pass | [D-x64-20261227-a](evidence/D-x64-20261227-a.md) |
| D-arm64-20261227-b | D-arm64 (hosted mount-free) | linux-arm64 | Hosted `ubuntu-24.04-arm` runner at `775654b`, workflow `BLOOD_VERSION: 0.0.23`, mount-free | Hosted Mount-free CI run 52157641756: `blood check` ok, two advice-only lint messages, `blood test --skip-tag live` picked/executed/passed 377/377, skipped 0 | pass | [D-arm64-20261227-b](evidence/D-arm64-20261227-b.md) |
| D-x64-20261230-a | D-x64 (hosted aggregate + local emulated check; row-level mapped) | linux-x64 | Hosted `ubuntu-24.04` runner run 52728324197 at `75a4401`, Blood 0.0.27, mount-free; local QEMU x86-64 `blood check` at `937d9df` | Hosted aggregate passed 466/466 tests at `75a4401`; unchanged 466-test selection at `937d9df` mapped to all 150 rows via `scripts/parity/mount-free-map.tsv`; hosted row-level artifact dispatch 52850504680 pending runner availability | pass | [D-x64-20261230-a](evidence/D-x64-20261230-a.md) |
| D-arm64-20261230-a | D-arm64 (local native container; row-level mapped) | linux-arm64 | Local Docker `bfuser-ci-linux` Ubuntu 24.04 arm64 container at `937d9df`, Blood 0.0.27, mount-free | `blood check` ok, `blood test --skip-tag live --format=json` 466/466 passed, `skipped=0`; all 150 rows mapped to tests; hosted main run 52728324197 at `75a4401` also passed 466/466 aggregate | pass | [D-arm64-20261230-a](evidence/D-arm64-20261230-a.md) |
| L-sync-x64-20261227-f | L-sync-x64 (also E-x64, host-suite) | linux-x64 | Ubuntu 24.04.5 hosted runner, glibc 2.39, Linux 7.0.0-1020-azure x86_64, Blood 0.0.23, root + unprivileged uid 1001 + host-suite users uid 1002/1003/1004, `/dev/fuse`, fusermount3 3.14.0, notifier diagnostics negotiated 7.45, probe supported | Hosted Live Linux CI run 52157641694 at `775654b`: 46 root-lane rows (14/14 live aggregate incl notifier rest + backing create, 45 smoke commands) + unprivileged pass = 47 rows, host-suite absent 4/4 + active 3/3, pjdfstest sync/async 205 files/2,732 assertions each, 0 not-applicable | pass | [L-sync-x64-20261227-f](evidence/L-sync-x64-20261227-f.md) |
| L-sync-arm64-20261227-h | L-sync-arm64 (also E-arm64, host-suite) | linux-arm64 | Ubuntu 24.04.5 hosted runner, glibc 2.39, Linux 7.0.0-1020-azure aarch64, Blood 0.0.23, root + unprivileged uid 1001 + host-suite users uid 1002/1003/1004, `/dev/fuse`, fusermount3 3.14.0, notifier diagnostics negotiated 7.45, probe supported | Hosted Live Linux CI run 52157641694 at `775654b`: 46 root-lane rows (14/14 live aggregate incl notifier rest + backing create, 45 smoke commands) + unprivileged pass = 47 rows, host-suite absent 4/4 + active 3/3, pjdfstest sync/async 205 files/2,732 assertions each, 0 not-applicable | pass | [L-sync-arm64-20261227-h](evidence/L-sync-arm64-20261227-h.md) |
| XFSTESTS-sync-arm64-20261227-e | XFSTESTS-sync (final fixture parity) | linux-arm64 | Privileged Linux arm64 container kernel 7.0.14-linuxkit, Blood-native `examples/simple` fixture at code `bd0eb9f`/integration `775654b`, binary sha256 `0bb1bc2e...`, metadata does not capture libc/ABI/privilege details | Fresh pinned fuse-xfstests `2fde5ed` synchronous full three-phase run: main `Ran: 723`, `Failed 1 of 723 tests` only env-limited `generic/633`, 563 not run with reasons, 58 expunged, `696`/`697` pass; ACL `Passed all 15 tests` (12 executed pass, 3 not run); idmapped 8 ran, `656`/`698` pass, `633`/`644`/`689` env-limited, `696`/`697` upstream-kernel idmapped O_TMPFILE EOVERFLOW (commit `539dce114465`), `699` not run; pjdfstest sync/async 205 files/2,732 assertions pass; runner exit_status 1 | fail (fixture tests pass on arm64; linuxkit env limitations and upstream-kernel limitation remain; runner exit 1; not full parity) | [XFSTESTS-sync-arm64-20261227-e](evidence/XFSTESTS-sync-arm64-20261227-e.md) |
| XFSTESTS-async-arm64-20261227-e | XFSTESTS-async (final fixture parity) | linux-arm64 | Privileged Linux arm64 container kernel 7.0.14-linuxkit, Blood-native `examples/simple` fixture at code `bd0eb9f`/integration `775654b`, binary sha256 `0bb1bc2e...`, metadata does not capture libc/ABI/privilege details | Fresh pinned fuse-xfstests `2fde5ed` session-thread async full three-phase run: main `Ran: 723`, `Failed 1 of 723 tests` only env-limited `generic/633`, 563 not run with reasons, 58 expunged, `696`/`697` pass; ACL `Passed all 15 tests` (12 executed pass, 3 not run); idmapped 8 ran, `656`/`698` pass, `633`/`644`/`689` env-limited, `696`/`697` upstream-kernel idmapped O_TMPFILE EOVERFLOW (commit `539dce114465`), `699` not run; pjdfstest sync/async 205 files/2,732 assertions pass; runner exit_status 1 | fail (fixture tests pass on arm64; linuxkit env limitations and upstream-kernel limitation remain; runner exit 1; not full parity) | [XFSTESTS-async-arm64-20261227-e](evidence/XFSTESTS-async-arm64-20261227-e.md) |
| L-sync-arm64-20261230-a | L-sync-arm64 | linux-arm64 | Ubuntu 24.04.5, glibc 2.39, Linux 7.0.14-linuxkit privileged Docker container, Blood 0.0.27, direct `/dev/fuse`, FUSE ABI 7.45 | PR-50 live synchronous absent-entry case: raw kernel ENOENT for entry/inode/store/delete was ignored by the connection notifier calls | pass | [L-sync-arm64-20261230-a](evidence/L-sync-arm64-20261230-a.md) |
| L-async-arm64-20261230-a | L-async-arm64 | linux-arm64 | Ubuntu 24.04.5, glibc 2.39, Linux 7.0.14-linuxkit privileged Docker container, Blood 0.0.27, direct `/dev/fuse`, FUSE ABI 7.45 | PR-50 live session-thread async absent-entry case: raw kernel ENOENT for entry/inode/store/delete was ignored by the connection notifier calls | pass | [L-async-arm64-20261230-a](evidence/L-async-arm64-20261230-a.md) |
| XFSTESTS-sync-arm64-20261230-a | XFSTESTS-sync (bound CI runner local validation) | linux-arm64 | Ubuntu 24.04.5 container, glibc 2.39, Linux 7.0.14-linuxkit aarch64, Blood 0.0.27, root + uid 0 caps, `/dev/fuse`, fusermount3 3.14.0, ABI probe offer/reply 7.45, at `b883ad7` | New `run-live-xfstests.sh` sync three-phase run: main 723 ran/159 passed/563 not run/1 failure (`generic/633` env-limited), idmapped 8 ran/2 passed/1 not run/5 failures (633/644/689 env-limited, 696/697 upstream-unsupported), ACL 15 ran/12 passed/3 not run/0 failures; 58 exclusions recorded skipped; all Not run rows classified separately; runner exit 1, gate_outcome pass, outcome known-limitations | known-limitations (gate pass; recorded non-pass outcomes; not full parity) | [XFSTESTS-sync-arm64-20261230-a](evidence/XFSTESTS-sync-arm64-20261230-a.md) |
| XFSTESTS-async-arm64-20261230-a | XFSTESTS-async (bound CI runner local validation) | linux-arm64 | Ubuntu 24.04.5 container, glibc 2.39, Linux 7.0.14-linuxkit aarch64, Blood 0.0.27, root + uid 0 caps, `/dev/fuse`, fusermount3 3.14.0, ABI probe offer/reply 7.45, at `b883ad7` | New `run-live-xfstests.sh` session-thread async three-phase run: main 723 ran/159 passed/563 not run/1 failure (`generic/633` env-limited), idmapped 8 ran/2 passed/1 not run/5 failures (633/644/689 env-limited, 696/697 upstream-unsupported), ACL 15 ran/12 passed/3 not run/0 failures; 58 exclusions recorded skipped; all Not run rows classified separately; runner exit 1, gate_outcome pass, outcome known-limitations | known-limitations (gate pass; recorded non-pass outcomes; not full parity) | [XFSTESTS-async-arm64-20261230-a](evidence/XFSTESTS-async-arm64-20261230-a.md) |
| L-sync-arm64-20261230-b | L-sync-arm64 (also legacy helper / async backing local validation) | linux-arm64 | Ubuntu 24.04.5 container, glibc 2.39, Linux 7.0.14-linuxkit aarch64, Blood 0.0.27, root + uid 0 caps, `/dev/fuse`, fusermount3 3.14.0, legacy fusermount 2.9.9 extracted setuid helper, at `b883ad7` | Root live selection 16/16 pass including new session-thread async backing open/create live tests; legacy-helper-sync and legacy-helper-async 2/2 pass (owner read, other denied, helper unmount) | pass | [L-sync-arm64-20261230-b](evidence/L-sync-arm64-20261230-b.md) |

[reference]: https://github.com/cberner/fuser/tree/b5b0f1d681914755582087bfe8b86bf754ff6509
[issue-12]: https://github.com/vinimdocarmo/bfuser/issues/12
