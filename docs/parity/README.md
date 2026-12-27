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
| Blood version | 0.0.23 |
| Targets | GNU/Linux x86-64 (`linux-x64`) and GNU/Linux arm64 (`linux-arm64`) |
| Planned FUSE ABI ceiling | 7.47 |
| Backends in scope | Linux `/dev/fuse` through direct mount, `fusermount3`, and legacy `fusermount` |
| Harness and CI | Hosted mount-free run [52110121008](https://github.com/vinimdocarmo/bfuser/actions/runs/52110121008) passed on native x86-64 and arm64 at `9a9798c`: `blood check` ok, `blood lint` completed with one `advice lint[unmarked_copy]` message (advice only), and 331 mount-free tests passed per target (`skipped=0`). Hosted Live Linux CI run [52110121016](https://github.com/vinimdocarmo/bfuser/actions/runs/52110121016) passed on both targets with aggregate 9/9 root live tests, unprivileged helper fallback, eleven hello/null/simple smoke and persistence cases, and two-worker shared-FD and cloned-FD tests; the notifier test printed the only ABI diagnostic, scoped to that test and hosted kernels. Historical failed arm64 run [52109430119](https://github.com/vinimdocarmo/bfuser/actions/runs/52109430119) is retained as a resolved backing release-race test result. The [standalone fetched-consumer fixture](../../fixtures/fetched-consumer/README.md) includes lock and smoke scripts; canonical anonymous `F-x64`/`F-arm64` evidence remains pending because the canonical repository is private and has no release tag and no hosted run exercised it. |
| Matrix state | Every row outcome is still pending. One mount-free Linux arm64 deterministic run, [D-arm64-20261227-a](evidence/D-arm64-20261227-a.md), records evidence for deterministic protocol cells; one privileged Linux arm64 backing run, [P-arm64-20261227-a](evidence/P-arm64-20261227-a.md), records live sync evidence for the PR-51 open-reply path, PR-53, and PR-54; one privileged Linux arm64 example smoke run, [E-arm64-20261227-a](evidence/E-arm64-20261227-a.md), records live sync and session-thread async evidence for the supported hello/null/simple paths; one privileged Linux arm64 notifier run, [L-sync-arm64-20261227-a](evidence/L-sync-arm64-20261227-a.md), records the PR-42 live synchronous cached-entry refresh effect only; one additional local arm64 effect example run, [E-arm64-20261227-b](evidence/E-arm64-20261227-b.md), records the effect smoke slice; two first-run hosted target records, [L-sync-x64-20261227-a](evidence/L-sync-x64-20261227-a.md) and [L-sync-arm64-20261227-b](evidence/L-sync-arm64-20261227-b.md), record the first hosted privileged run with 7/7 root aggregate and nine smoke cases; and latest hosted target records, [L-sync-x64-20261227-b](evidence/L-sync-x64-20261227-b.md) and [L-sync-arm64-20261227-c](evidence/L-sync-arm64-20261227-c.md), add unprivileged helper, persistence sync/async, shared/cloned FD worker tests, and the notifier-test ABI diagnostic scoped to those kernels; all other cells stay pending. Pinned #14 pjdfstest and xfstests remain pending. |
| Blood API reference | Foundation public names follow [PR #16][pr-16] at the time of writing; the foundation is not merged on this branch. Names for later session, mount, notifier, async, and backing entry points are planned names owned by their issues. |

Environment metadata for the recorded and future runs is defined in [Environments and evidence](environments.md).
The evidence ledger includes five local pass records and four hosted live target
pass records, plus the scoped hosted mount-free pass on both targets. Historical
failed arm64 run `52109430119` is retained as a resolved test-race result, not a
pass record.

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
| `helper` | [#6][issue-6] Linux mount-helper path, AutoUnmount, and C handoff wrapper |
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

## Coverage at baseline

| Document | Rows | Pending | Passing |
| --- | --- | --- | --- |
| [Callbacks](callbacks.md) | 46 | 46 | 0 |
| [Session and mount](session-mount.md) | 31 | 31 | 0 |
| [Protocol](protocol.md) | 73 | 73 | 0 |
| Total | 150 | 150 | 0 |

D-arm64-20261227-a marks deterministic protocol cells `pass` in 51 protocol-document
rows, 40 callback rows, and 5 session-and-mount rows. P-arm64-20261227-a marks live
sync cells `pass` in protocol rows PR-53 and PR-54 and qualifies PR-51 live sync to the open-reply path on linux-arm64. E-arm64-20261227-a marks qualified live
sync and session-thread async cells `pass` for the supported hello/null/simple smoke paths, including PR-40, SM-04, SM-22, SM-26 (root helper mount), and the basic
callback paths listed in that record. L-sync-arm64-20261227-a marks PR-42 live sync `pass` for its cached-entry refresh scenario only. The first-run hosted target records L-sync-x64-20261227-a and L-sync-arm64-20261227-b confirm qualified hello/null/simple smoke and aggregate 7/7 root-live results on both hosted targets; their artifacts did not record negotiated FUSE ABI or capability flags, and unprivileged mode was excluded. The latest hosted target records L-sync-x64-20261227-b and L-sync-arm64-20261227-c confirm 9/9 root-live aggregate results including 2-worker shared-FD and cloned-FD tests, unprivileged helper fallback, and synchronous/session-thread persistence smoke; their notifier entry-invalidation test observed negotiated 7.45 and offered/reply/negotiated flags on hosted kernels `7.0.0-1020-azure`, scoped to that test and those kernels only, while the backing test did not print its own ABI/flags. Row outcomes remain pending until every required cell is evaluated. The pinned pjdfstest and fuse-xfstests suites remain pending because `examples/simple` does not satisfy their fixture flags or extended callback requirements; hosted live artifacts report them as `not-run-fixture-incompatible`. See [Environments and evidence](environments.md).

[E-arm64-20261227-b](evidence/E-arm64-20261227-b.md) adds arm64 live example
evidence for restricted ioctl, poll wakeup, inode invalidation/store, and entry
invalidation/expiry. The latest hosted records also preserve historical failed
arm64 run `52109430119` as a resolved backing release-race test result.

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
