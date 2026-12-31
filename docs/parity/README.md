# Parity matrix

The record of required full-parity evidence and its outcome for the GNU/Linux port.
It holds one row for each in-scope public capability from the
[fuser API parity inventory][inventory] and the
[full-parity evidence decision][evidence-decision].

## Publication state

| Field | Value |
| --- | --- |
| Reference revision | [cberner/fuser `b5b0f1d681914755582087bfe8b86bf754ff6509`][reference], manifest version 0.23.0 |
| Reference basis | The pinned manifest identifies 0.23.0 and the pinned ABI source advertises 7.47. Older upstream changelog headings and README usage snippets do not override the pin. |
| Blood version | 0.0.27 |
| Targets | GNU/Linux x86-64 (`linux-x64`) and GNU/Linux arm64 (`linux-arm64`) |
| Planned FUSE ABI ceiling | 7.47 |
| Backends in scope | Linux `/dev/fuse` through direct mount, `fusermount3`, and legacy `fusermount` |
| Harness and CI | Latest hosted mount-free aggregate run [52728324197](https://github.com/vinimdocarmo/bfuser/actions/runs/52728324197) passed on native x86-64 and arm64 at `75a4401` with Blood 0.0.27: `blood check` ok, `blood lint` ran on both targets, and 466 mount-free tests passed per target (`skipped=0`). The mount-free workflow now maps all 150 rows through `scripts/parity/mount-free-map.tsv` and uploads the `mount-free-parity-<target>` artifact; its first hosted row-level dispatch [52850504680](https://github.com/vinimdocarmo/bfuser/actions/runs/52850504680) is pending GitHub Actions runner availability after the 2026-12-30 run-start incident. Committed records [D-x64-20261230-a](evidence/D-x64-20261230-a.md) (hosted aggregate at `75a4401` plus local emulated x86-64 check at `937d9df`) and [D-arm64-20261230-a](evidence/D-arm64-20261230-a.md) (local native linux-arm64 container at `937d9df`, 466/466) record row-level evidence for all 150 rows. Hosted Live Linux CI run [52157641694](https://github.com/vinimdocarmo/bfuser/actions/runs/52157641694) remains the latest recorded live evidence at `775654b` with 46 root-lane rows (14/14 root-live aggregate + 45 smoke commands), the separate unprivileged helper pass (47 total rows), host-suite config-absent 4/4 and config-active 3/3 rows, and the separate required pinned pjdfstest sync and async variants passing 205 files and 2,732 assertions each, all `pass`/0, `not-applicable` count 0, and passthrough probe `result=supported`; notifier-test ABI diagnostics are scoped to those tests and hosted kernels. Historical failed arm64 run [52109430119](https://github.com/vinimdocarmo/bfuser/actions/runs/52109430119) remains a resolved backing release-race result. The workflow now also binds pinned fuse-xfstests sync/async (separate required step), legacy `fusermount` host-suite cases, the new session-thread async backing live tests, and explicit non-pass classification of every `Not run`/excluded/expected-difference/environment-limited/upstream-unsupported outcome; local arm64 container validation at `b883ad7` passes the runner and new cases, while the hosted x86-64/arm64 rerun was queued during the GitHub Actions incident and is not yet evidence. The [standalone fetched-consumer fixture](../../fixtures/fetched-consumer/README.md) includes lock and smoke scripts; canonical anonymous `F-x64`/`F-arm64` evidence remains pending because the canonical repository is private and has no release tag and no hosted run exercised it. |
| Matrix state | Build and API cells pass on both targets for all 150 rows from [D-x64-20261230-a](evidence/D-x64-20261230-a.md) and [D-arm64-20261230-a](evidence/D-arm64-20261230-a.md); deterministic protocol cells pass for all 150 rows from the same mount-free records. Row outcomes are recomputed from the matrix rules: 32 rows pass (every applicable cell has complete evidence), and 118 remain pending because at least one required live or qualified cell still names unfinished scope from [#14][issue-14] or another open blocker. Scoped live records, including local arm64 `b883ad7` validation of the bound xfstests runner, async backing live tests, and legacy `fusermount` cases, are listed in [Environments and evidence](environments.md); hosted x86-64/arm64 rerun and remaining required cells stay pending. |
| Blood API reference | Foundation public names follow [PR #16][pr-16] at the time of writing; the foundation is not merged on this branch. Names for later session, mount, async, and backing entry points are planned names owned by their issues; notifier entry points are implemented in `bfuser.notifier`. |

Environment metadata for the recorded and future runs is defined in [Environments and evidence](environments.md).
The ledger includes local pass records, hosted target pass records, the two
pjdfstest baseline failures, the local arm64 and hosted x86-64/arm64 pjdfstest
sync and session-thread async pass records that resolved those failures, eight
bounded fuse-xfstests baseline failures (two at `06551c1`, two at `b461302`, two
at `bb59a18`, two at `e589b4d`), the bounded arm64 extended-simple subset at
`9478429` that is not a full 743-test xfstests pass, and the final arm64
three-phase xfstests records at `bd0eb9f`/`775654b` where the historical `e589b4d`
fixture failures are fixed and only linuxkit environment/upstream-kernel
limitations remain. Historical failed arm64 run `52109430119` is kept as a
resolved test-race result, not a pass record.

## How to read the matrix

Each capability row has these evidence columns.

| Column | Required evidence |
| --- | --- |
| Build and API (x64, arm64) | A Blood build and API check compiles on each GNU/Linux target. The left value is x86-64. The right value is arm64. |
| Deterministic protocol | A mount-free test through a socket pair or in-memory connection checks encoded requests, replies, defaults, errors, or negotiation. |
| Live sync | A real mount with a synchronous `Filesystem` observes the kernel-visible outcome and the callback or reply where useful. |
| Live async | A real mount with `AsyncFilesystem` on session threads observes the same outcome. |
| Outcome | `pass` only when every required cell has evidence in its required environment or holds an explicit accepted exception. Skipped, unavailable, and not-applicable cells never count as pass. |

Evidence cells and row outcomes use these values. A row outcome is `pending` until every required cell has been evaluated.

| Value | Meaning |
| --- | --- |
| `pending` | Required evidence is not recorded yet. In an Outcome cell this is the row summary; the evidence cells name the blockers. |
| `pending [blockers]` | Required evidence is not recorded. The list names open blockers from the blocker table below. |
| `pass` | Required evidence exists in the required environment and links to a run record. |
| `fail` | Evidence exists and shows a mismatch with the reference contract. |
| `skipped` | An explicit filter excluded the case. This is not a pass. |
| `unavailable` | A required kernel, ABI, helper, privilege, or upstream capability was absent. This is not a pass. |
| `excluded` | The capability is outside the in-scope Linux port by decision. |
| `accepted-exception` | A decision record explicitly accepts the gap. |
| `n/a` | The evidence lane does not apply to the capability. This is not a pass. |

Blockers name implementation and test work in the `bfuser` tracker.

| Code | Issue |
| --- | --- |
| `api` | [#2][issue-2] package foundation, public API types, and native serialization ([PR #16][pr-16]) |
| `codec` | [#3][issue-3] Linux FUSE protocol codec and INIT negotiation |
| `session` | [#4][issue-4] session core, replies, interrupts, and teardown |
| `mount` | [#5][issue-5] Linux connection adapter and direct mount lifecycle |
| `helper` | [#6][issue-6] Linux mount-helper path, AutoUnmount, and Blood FFI handoff |
| `notifier` | [#7][issue-7] Linux notifier operations |
| `backing` | [#8][issue-8] Linux passthrough backing-ID operations |
| `callbacks` | [#9][issue-9] metadata and namespace, [#10][issue-10] file and directory I/O, [#11][issue-11] xattr, locks, and extended callbacks |
| `examples` | [#12][issue-12] upstream examples as Blood author workflows |
| `runner` | [#13][issue-13] deterministic protocol tests and mount-free CI |
| `live` | [#14][issue-14] live-mount and POSIX parity suites |
| `fetched` | [#15][issue-15] GitHub-fetched consumer and release pinning |

## Scope and exclusions

In scope are the 46 Linux `Filesystem` callbacks, the public values, flag domains,
and error types that feed them, request and reply ownership, INIT negotiation,
synchronous interrupts, session-thread async execution, Linux notifications,
backing-file passthrough, session and mount lifecycle, external connections,
shared and cloned descriptors, and native serialization of the seven upstream
Serde types.

The following rows stay visible as excluded so no capability disappears silently.

| Capability | Reason | Source |
| --- | --- | --- |
| macOS FSKit backend and macOS experimental NFS backend | The port targets GNU/Linux. | [#7][evidence-decision] |
| Other Linux libc or CPU targets and non-Linux operating systems | The backend decision limits initial targets to GNU/Linux x86-64 and arm64 with Blood v0.0.23. | [#4][backend-decision] |
| `setvolname` callback and macOS-only `SetAttr` delivery | The callback is macOS-only. Linux does not deliver creation, change, backup time, or macOS file flags through `SetAttr`. | [API inventory][inventory] |
| Tokio runtime modes `with_own_runtime` and `with_runtime` | Excluded. Session-thread async execution remains in scope. | [#7][evidence-decision] |
| io_uring transport, passthrough V2 `BACKING_CREATE`, and virtiofs-only submounts or DAX | Outside the pinned upstream Linux capability set. | [API inventory][inventory] |
| Rust Serde and `rmp-serde` byte compatibility for the seven serializable types | The API decision chose Blood-native JSON. No cross-language wire schema was chosen. | [#5][api-decision] |
| Rust source signatures and deprecated aliases such as `Request::unique` | The API decision keeps observable behavior and idiomatic Blood names; Rust signatures and deprecated aliases are not compatibility requirements. | [#5][api-decision] |
| `retrieve` notification | Upstream decodes the opcode but rejects it and exposes no public retrieve call. | [API inventory][inventory] |
| macOS `AsFd` placeholder behavior, `Session::from_fd` on macOS, `noowners` masked `chown`, and macOS cached ACL behavior | macOS-only behavior. | [API inventory][inventory] |

## Matrix documents

- [Callbacks](callbacks.md) lists all 46 Linux `Filesystem` callbacks, their defaults,
  reply shapes, and ABI or capability gates.
- [Protocol](protocol.md) lists request and reply contracts, error boundaries,
  INIT negotiation, interrupts, the session-thread async adapter, notifications,
  Linux backing passthrough, native serialization, and public values and flags.
- [Session and mount](session-mount.md) lists session entry points, mount modes,
  ACLs, workers, descriptors, external connections, and teardown.
- [Environments and evidence](environments.md) defines target and environment
  metadata, coverage axes, the upstream test basis, pending test lanes, and the
  evidence ledger.
- [Evidence storage](evidence/README.md) defines run record names and the template
  for future evidence files.

## Coverage

| Document | Rows | Pending | Passing |
| --- | --- | --- | --- |
| [Callbacks](callbacks.md) | 46 | 44 | 2 |
| [Session and mount](session-mount.md) | 31 | 25 | 6 |
| [Protocol](protocol.md) | 73 | 49 | 24 |
| Total | 150 | 118 | 32 |

Records D-x64-20261230-a and D-arm64-20261230-a cover all 150 rows:
D-arm64 is a full local native linux-arm64 container run at `937d9df` (466/466
tests, `skipped=0`); D-x64 combines hosted run 52728324197 at `75a4401` (same
unchanged 466-test suite, 466/466 passed) with a local QEMU x86-64 `blood check`
at `937d9df`. Every Build and API and deterministic protocol cell is `pass`. The
local D-arm64-20261227-a mapping remains in the ledger as historical evidence.
D-arm64-20261230-a also covers the deterministic notification encoding and
notifier tests; L-sync-arm64-20261230-a and L-async-arm64-20261230-a record live
arm64 absent-entry kernel `ENOENT` handling for `inval_entry`, `inval_inode`,
`store`, and `delete`. P-arm64-20261227-a marks live sync cells `pass`
in protocol rows PR-53 and PR-54 and qualifies PR-51 live sync to the open-reply
path on linux-arm64; P-arm64-20261227-b extends the live sync evidence to the
create-reply path and create registration reuse. E-arm64-20261227-a marks
qualified live sync and session-thread async cells `pass` for the supported
hello/null/simple smoke paths, including PR-40, SM-04, SM-22, SM-26 (root helper
mount), and the basic callback paths listed in that record. L-sync-arm64-20261227-a
records the cached-entry refresh scenario only. L-sync-arm64-20261227-d marks
PR-45, PR-47, PR-48, and PR-49 live sync `pass` for the observed delete, epoch,
prune, and single-request resend scenarios. The latest hosted records confirm 46
root-lane rows on both targets plus the separate unprivileged helper row,
host-suite config-absent 4/4 and config-active 3/3 rows, with 0 not-applicable
cases and `passthrough` probe supported; named ABI diagnostics are scoped to
their source tests and kernels. Row outcomes are `pass` only where every
applicable cell has complete evidence; qualified live evidence leaves the row
`pending` until its remaining scope is recorded. The pinned pjdfstest baseline
failures at revision `1658f60` were
resolved by the hard-link and permission fixes: local arm64 sync and
session-thread async pass all 2,732 assertions across 205 files with no
exclusions, and the hosted required step passes both variants on both x86-64
and arm64 at `41a3baf`, `0e97d80`, and `775654b` with the same 205 files and
2,732 assertions
([sync x64](evidence/PJDFS-sync-x64-20261227-a.md),
[async x64](evidence/PJDFS-async-x64-20261227-a.md),
[sync arm64](evidence/PJDFS-sync-arm64-20261227-c.md),
[async arm64](evidence/PJDFS-async-arm64-20261227-c.md)); the later reruns are
recorded in [L-sync-x64-20261227-e](evidence/L-sync-x64-20261227-e.md),
[L-sync-arm64-20261227-g](evidence/L-sync-arm64-20261227-g.md),
[L-sync-x64-20261227-f](evidence/L-sync-x64-20261227-f.md), and
[L-sync-arm64-20261227-h](evidence/L-sync-arm64-20261227-h.md). The bounded
`fuse-xfstests` arm64 baselines at revision `06551c1`
([sync](evidence/XFSTESTS-sync-arm64-20261227-a.md),
[async](evidence/XFSTESTS-async-arm64-20261227-a.md)) timed out in the main
auto phase, recorded a sync `generic/013` failure/OOM, and could not mount the
rejected `--idmap`/`--posix-acl` phases; they are baseline failures pending
compatibility, not passes. After the bounded write log and signal-preserving
runner at `b461302`, bounded sync and async baselines
([sync b](evidence/XFSTESTS-sync-arm64-20261227-b.md),
[async b](evidence/XFSTESTS-async-arm64-20261227-b.md)) made heavy tests fast
but still timed out in the main phase with `persistent simple store is already
locked` remount races, permission mismatches (`generic/125`/`126`), and repeated
fuser OOM-kill / `_check_dmesg` cascades; their partial result trees and
terminated metadata were preserved, and neither run is a pass. At `bb59a18` the
new disk-backed content store removed the OOM kills and slowness: full
three-phase sync and async baselines
([sync c](evidence/XFSTESTS-sync-arm64-20261227-c.md),
[async c](evidence/XFSTESTS-async-arm64-20261227-c.md)) completed inside the
1800 s bound (566 s sync, 590 s async) with no timeout, termination metadata, or
OOM (`memory.peak` 2.30 GB, `oom_kill` 0). Both are still failures, not passes:
sync main `Ran: 723` (115 passed, 90 failed, 518 not run, 58 expunged), idmapped
`Failed 6 of 8`, ACL `Failed 1 of 15`; async main `Ran: 723` (116 passed, 94
failed, 513 not run, 58 expunged), idmapped `Failed 6 of 8`, ACL `Failed 1 of
15`. Remaining blockers are `persistent simple store is already locked`
remount races (118 sync / 123 async mount-log lines causing 77 / 81 main
failures), permission/ownership mismatches (9 main plus ACL `generic/318`), and
functional mismatches (`generic/285` SEEK_HOLE, `generic/528` btime,
`generic/633` fscaps, `generic/697` POSIX ACL/setgid) plus idmapped failures
(`generic/633`, `644`, `689`, `696`, `697`, `698`). The observed phase selection
is 723 main + 8 idmapped + 15 ACL = 746 tests. At historical `e589b4d` (code fixes
`8c11a5d`), fresh arm64 sync and session-thread async full three-phase baselines
([sync d](evidence/XFSTESTS-sync-arm64-20261227-d.md),
[async d](evidence/XFSTESTS-async-arm64-20261227-d.md)) completed within the
1800 s bound (704 s sync, 694 s async) with no timeout, termination metadata,
OOM, or mount-lock log lines; all previously failing fixture tests except
`generic/696`/`697` passed. Both remained failures at that commit: sync and async
main `Ran: 723` (158 passed, 2 failed: `generic/633`/`697`; 563 not run, 58
expunged; `Failed 2 of 723 tests`), idmapped `Failed 5 of 8` (`generic/633`,
`644`, `689`, `696`, `697`; `generic/656`/`698` pass, `generic/699` not run,
`generic/645` expunged), and ACL `Passed all 15 tests` (12 executed passes, 3
not run). Environment-limited failures were `generic/633` (main/idmapped) and
`generic/644` (idmapped) from linuxkit FUSE `security.capability` getxattr
`EINVAL`, and `generic/689` (idmapped) from linuxkit tmpfs/userns ACL
`EOPNOTSUPP`. Historical fixture failures at `e589b4d` were `generic/697`
(main/idmapped ACL/setgid create; fixed by `bd0eb9f`) and `generic/696`
(idmapped `O_TMPFILE`; later root-caused to upstream kernel EOVERFLOW
limitation). Fresh sync rerun superseded imported fix-agent sync logs, which
showed `generic/696`/`697` passing and lacked the full result tree and revision
metadata. The observed phase selection remains 746 tests; this is not all-746
pass or x86-64 xfstests evidence. At code `bd0eb9f`/integration `775654b`, final
arm64 full three-phase runs
([sync e](evidence/XFSTESTS-sync-arm64-20261227-e.md),
[async e](evidence/XFSTESTS-async-arm64-20261227-e.md)) fix those fixture
failures: main summary reports only environment-limited `generic/633` (563 not
run, 58 expunged, `generic/696`/`697` pass), ACL reports `Passed all 15 tests`,
and idmapped passes `generic/656`/`698` with `633`/`644`/`689` environment-limited
and `696`/`697` failing only on upstream linuxkit kernel O_TMPFILE EOVERFLOW
(`539dce114465`); `generic/699` not run. Runner exit remains 1 from those
environment/upstream-kernel limitations; no x86-64 xfstests or full parity
claim is made. The bounded extended-simple arm64 subset at `9478429`
([XFSTESTS-subset-arm64-20261227-a](evidence/XFSTESTS-subset-arm64-20261227-a.md))
passes the seven executed targeted main tests in sync/async (`001`/`004`/`008`/
`013`/`020`/`037`/`075`; sync also records `012`/`032` `Not run`), ACL 9/9 in
each variant, idmap `696`/`697`/`698` in each variant with `644`/`689`
environment-limited failures, and pjdfstest sync/async `Files=205, Tests=2732`
with `Result: PASS`; it is not the full 743-test matrix or a full row outcome.
Local arm64 container validation at `b883ad7` of the new bound runner reproduces
the sync and session-thread async three-phase outcomes with every `Not run`
outcome classified separately (`environment-limited`, `upstream-unsupported`,
`expected-difference`, `unavailable`) and exclusions recorded as `skipped`;
it also passes the new session-thread async backing open/create live tests
(16/16 root live) and legacy `fusermount` 2.9.9 sync/async helper cases (2/2)
([sync a](evidence/XFSTESTS-sync-arm64-20261230-a.md),
[async a](evidence/XFSTESTS-async-arm64-20261230-a.md),
[L-sync-arm64-20261230-b](evidence/L-sync-arm64-20261230-b.md)). Hosted x86-64
and arm64 execution of the newly bound steps remains unrun after the dispatched
workflow stayed queued during the GitHub Actions incident, so no hosted
x86-64 xfstests or full parity claim is made. See
[Environments and evidence](environments.md).

[E-arm64-20261227-b](evidence/E-arm64-20261227-b.md) adds arm64 live example
evidence for restricted ioctl, poll wakeup, inode invalidation/store, and entry
invalidation/expiry. [E-arm64-20261227-c](evidence/E-arm64-20261227-c.md)
records live poll and notification effects through the owned
`Connection.Linux` handle and background session. Hosted records also preserve historical failed arm64 run
`52109430119` as a resolved backing release-race test result. The local arm64 and
hosted x86-64/arm64 pjdfstest pass records mark live sync and session-thread
async cells for the simple-supported metadata and namespace operations exercised
by that suite. The bounded extended-simple arm64 subset and final arm64
three-phase xfstests records additionally mark only scoped live cells for
tmpfile, fallocate zero range, xattr/ACL, and setattr paths exercised; they do
not mark a full 743-test matrix, x86-64 xfstests, or any full row outcome. The
local arm64 `b883ad7` record confirms the same scoped suite cells through the
bound runner, adds explicit session-thread async backing open/create coverage,
and records legacy `fusermount` 2.9.9 mount/read/deny/helper-unmount coverage;
hosted x86-64/arm64 rerun remains pending.

The protocol count contains 62 request, error, INIT, interrupt, async,
notification, backing, and serialization rows plus 11 public value and flag rows.
Regenerate counts with
`grep -Ec '^\| (CB|PR|PV|SM)-[0-9]+' docs/parity/*.md`.

## Updating the matrix

1. Record a run with the metadata required by [Environments and evidence](environments.md).
   Store it under `docs/parity/evidence/`.
2. Replace the matching `pending` cell with `pass`, `fail`, `skipped`, or
   `unavailable`, and link the run record.
3. Recompute the row outcome. Use `pass` only when all required cells pass or hold
   an accepted exception.
4. Keep the reference revision, Blood version, target, and environment metadata
   on every run record. Do not reuse a run from another environment as a universal
   claim.

[reference]: https://github.com/cberner/fuser/tree/b5b0f1d681914755582087bfe8b86bf754ff6509
[inventory]: https://github.com/vinimdocarmo/bfuser-sha256-archive/issues/3
[api-decision]: https://github.com/vinimdocarmo/bfuser-sha256-archive/issues/5
[evidence-decision]: https://github.com/vinimdocarmo/bfuser-sha256-archive/issues/7
[backend-decision]: https://github.com/vinimdocarmo/bfuser-sha256-archive/issues/4
[pr-16]: https://github.com/vinimdocarmo/bfuser/pull/16
[issue-2]: https://github.com/vinimdocarmo/bfuser/issues/2
[issue-3]: https://github.com/vinimdocarmo/bfuser/issues/3
[issue-4]: https://github.com/vinimdocarmo/bfuser/issues/4
[issue-5]: https://github.com/vinimdocarmo/bfuser/issues/5
[issue-6]: https://github.com/vinimdocarmo/bfuser/issues/6
[issue-7]: https://github.com/vinimdocarmo/bfuser/issues/7
[issue-8]: https://github.com/vinimdocarmo/bfuser/issues/8
[issue-9]: https://github.com/vinimdocarmo/bfuser/issues/9
[issue-10]: https://github.com/vinimdocarmo/bfuser/issues/10
[issue-11]: https://github.com/vinimdocarmo/bfuser/issues/11
[issue-12]: https://github.com/vinimdocarmo/bfuser/issues/12
[issue-13]: https://github.com/vinimdocarmo/bfuser/issues/13
[issue-14]: https://github.com/vinimdocarmo/bfuser/issues/14
[issue-15]: https://github.com/vinimdocarmo/bfuser/issues/15
