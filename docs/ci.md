# CI

## Mount-free workflow

[`.github/workflows/mount-free.yml`](../.github/workflows/mount-free.yml) runs on
every pull request, pushes to `main`, and manual dispatch for `bfuser` on native
GNU/Linux x86-64 and arm64. Feature branches do not trigger a separate `push`
run while a pull request is open.
It installs the official Blood v0.0.30 assets with SHA-256 verification and runs
the normal package commands:

- `blood check`
- `blood lint`
- `blood test --skip-tag live`

The workflow does not use `/dev/fuse`, a mount helper, mount privileges, or CPU
emulation. Tests that need a real mount or helper carry the `live` tag, so
`--skip-tag live` excludes them from selection instead of running them and
counting an unavailable environment as a pass. Live-mount suites remain in
issue #14 and do not run here.

Each target runs `blood test --skip-tag live --no-color --format=json` with
`BLOOD_NO_VERDICT_CACHE=1`. `scripts/parity/record_mount_free_evidence.py`
validates `scripts/parity/mount-free-map.tsv` against the matrix and the selected
tests, maps every capability row to its test selectors, and writes
`row-results.tsv`, `row-results.md`, `summary.md`, and `metadata.txt`. The
summary is appended to the job summary, and the directory is uploaded as the
`mount-free-parity-<target>` artifact; the row-level results are recorded in the
committed [D-x64-20261230-a](parity/evidence/D-x64-20261230-a.md) and
[D-arm64-20261230-a](parity/evidence/D-arm64-20261230-a.md) records. A row is
marked `pass` only when every mapped test executed and passed on that target;
skipped, unavailable, cached, missing, or failed tests never count as a pass.

A live-enabled run selects those tests explicitly with `blood test --tag live`
on a GNU/Linux host with accessible `/dev/fuse` and the required privileges or
helper (use `--skip-tag live-unprivileged` as root, or `--tag live-unprivileged`
as a non-root user with a helper). Live tests fail when a mount, helper handoff,
or expected mount-table effect cannot be achieved; they do not silently return a
pass. Privileged direct mounts need root or `CAP_SYS_ADMIN`, and non-root
`AutoUnmount` with the `Owner` ACL needs `fusermount3` 3.15 or later.

### Replay a Session fault campaign

The mount-free suite runs the campaign with Blood's default seeds `0` through
`7`. To run a particular seed and print its choice token:

```sh
BLOOD_NO_VERDICT_CACHE=1 blood test --engine native session_campaign_tests.blood \
  -k 'strictly replays' --seed 40257 --show-output
```

Copy the `bt1_...` value from `replay=` in the output. On the same revision and
configuration, pass it to the native test through `BFUSER_SESSION_REPLAY`:

```sh
BFUSER_SESSION_REPLAY='<bt1_... token>' BLOOD_NO_VERDICT_CACHE=1 \
  blood test --engine native session_campaign_tests.blood \
  -k 'strictly replays' --seed 0 --show-output
```

The token supplies the seed and choices. `--seed 0` selects one test case so the
runner uses the token once. The test rejects out-of-range, missing, or unread
choices. A failed campaign prints the seed, limits, and bounded trace of virtual
time, wire IDs, routes, queued completions, and send outcomes.

## Live Linux workflow

[`.github/workflows/live-linux.yml`](../.github/workflows/live-linux.yml) is the
native `/dev/fuse` live lane for the already runnable live coverage. It is
not a PR workflow: no `pull_request` trigger is present, it references no
secrets, and it has only `contents: read` permission. It runs on:

- `workflow_dispatch` (explicit operator dispatch);
- an intentional push to `task/parity-integration` or `main` touching the live
  lane inputs (the workflow, `scripts/live/**`, `examples/**`, root `*.blood`,
  `native/**`, or the package/workspace manifests).

The workflow uses the same native `ubuntu-24.04` / `ubuntu-24.04-arm` matrix and
the same checksum-pinned Blood v0.0.30 install step as the mount-free workflow.
It does not use a container, CPU emulation, or a self-hosted runner.

The workflow first runs a distinct unprivileged helper case as the non-root
runner user, before the root lane can create root-owned build state. It
requires a real non-root uid/euid, opens `/dev/fuse`, detects the helper, and
runs `blood test --no-color --format=tty --show-output --engine native --tag live-unprivileged`.
It requires a nonempty, no-skip native test selection and
records uid, capability, helper, and per-case outcome separately in
`unprivileged-metadata.txt` and `unprivileged-results.tsv`. It does not modify
`/etc/fuse.conf` or gain privileges; missing prerequisites are `not-verified`,
never a pass.

The root lane still runs as root via passwordless `sudo` on the hosted runner
host, even if the unprivileged case could not run, so its results are always
collected. Before running any test it probes and records the actual environment:

- `/dev/fuse` exists as a character device and can be opened;
- `fuse` is listed in `/proc/filesystems`;
- uid 0, euid 0, and effective `CAP_SYS_ADMIN` from `/proc/self/status`;
- uid/gid maps for the user namespace;
- a real tmpfs mount/unmount probe for root mount permission;
- `FUSERMOUNT_PATH` or detected `fusermount3`/`fusermount` helper path and
  `-V` version;
- `/etc/fuse.conf` `user_allow_other` state;
- kernel, libc, OS release, runner label/name/image/arch/environment, Blood
  version, and revision.

It then runs the root live-tagged tests with
`blood test --no-color --show-output --tag live --skip-tag live-unprivileged`
and the forty-five verified example smoke and persistence commands:

```sh
bash examples/hello/smoke.sh
bash examples/hello/smoke.sh --async
bash examples/hello/smoke.sh --n-threads 2
bash examples/hello/smoke.sh --n-threads 2 --clone-fd
bash examples/hello/smoke.sh --auto-unmount --allow-root
bash examples/async_hello/smoke.sh
bash examples/async_hello/smoke.sh --n-threads 2
bash examples/async_hello/smoke.sh --n-threads 2 --clone-fd
bash examples/async_hello/smoke.sh --auto-unmount --allow-root
bash examples/null/smoke.sh
bash examples/null/smoke.sh --n-threads 2
bash examples/null/smoke.sh --n-threads 2 --clone-fd
bash examples/null/smoke.sh --auto-unmount --allow-root
bash examples/simple/smoke.sh
bash examples/simple/smoke.sh --async
bash examples/simple/smoke.sh --direct-io
bash examples/simple/smoke.sh --n-threads 2
bash examples/simple/smoke.sh --n-threads 2 --clone-fd
bash examples/simple/smoke.sh --suid --dev
bash examples/simple/smoke.sh --auto-unmount
bash examples/simple/persistence_smoke.sh
bash examples/simple/persistence_smoke.sh --async
bash examples/simple/symlink_smoke.sh
bash examples/simple/symlink_smoke.sh --async
bash examples/simple/hardlink_smoke.sh
bash examples/simple/hardlink_smoke.sh --async
bash examples/ioctl/smoke.sh
bash examples/ioctl/smoke.sh --auto-unmount
bash examples/poll_client/smoke.sh
bash examples/poll/smoke.sh
bash examples/poll/smoke.sh --auto-unmount
bash examples/notify_inval_inode/smoke.sh
bash examples/notify_inval_inode/smoke.sh --notify-store
bash examples/notify_inval_inode/smoke.sh --no-notify
bash examples/notify_inval_inode/smoke.sh --auto-unmount --notify-store
bash examples/notify_inval_entry/smoke.sh
bash examples/notify_inval_entry/smoke.sh --only-expire
bash examples/notify_inval_entry/smoke.sh --no-notify
bash examples/notify_inval_entry/smoke.sh --auto-unmount --only-expire
bash examples/passthrough/smoke.sh
bash examples/passthrough/smoke.sh --async
bash examples/passthrough/smoke.sh --auto-unmount --allow-root
bash examples/passthrough_fork/smoke.sh
bash examples/passthrough_fork/smoke.sh --async
bash examples/passthrough_fork/smoke.sh --auto-unmount --allow-root
```

The six `passthrough`/`passthrough_fork` cases are feature-dependent.
`scripts/live/probe-fuse-passthrough.sh` mounts a short-lived direct `/dev/fuse`
mount, reads the kernel INIT offer, requires ABI 7.40+ with
`FUSE_PASSTHROUGH`, and tries `FUSE_DEV_IOC_BACKING_OPEN` on a disposable
backing file. If a valid kernel/device lacks usable passthrough (probe exit 2),
those six cases are recorded separately as `not-applicable` with the probe
evidence/log and the required cases still determine the lane outcome. A probe
error records `not-verified` and fails the lane; a supported-kernel smoke
failure records `fail`. A skipped effect is never recorded as a pass.

`--show-output` exposes the existing live-test diagnostic line (including the
notifier live test's `negotiated=...` ABI and raw flag values) in
`root-live-tests.log` and `metadata.txt` without adding per-test noise or
inferring feature status from it.

The privileged workflow then creates the ephemeral host-suite users
`fusertest1`, `fusertest2`, and `fusertestnoallow` when absent and runs the
pinned-upstream host-suite adaptations in two clearly separated root phases:

- **config-absent**: requires `/etc/fuse.conf` to have no active
  `user_allow_other` line and runs `direct-no-helper`, `helper-auto-exit`,
  `no-user-allow-other-sync`, and `no-user-allow-other-async`.
- **config-active**: backs up `/etc/fuse.conf`, appends `user_allow_other` only
  when absent, restores the exact backup with an `EXIT` trap on both success and
  failure, and runs `allow-root-sync`, `allow-root-async`, and
  `acl-all-helper`. The change never persists outside the ephemeral runner
  root step.

Both phases use `scripts/live/run-host-suite.sh` and write separate
`host-metadata.txt` and `host-results.tsv` files under
`host-absent/` and `host-active/`. The summary publishes each phase separately,
each phase has its own uploaded artifact, and the final enforcement step fails
the job unless user setup, unprivileged, root, config-absent, and config-active
steps all succeeded. Mock and local validation never edits the host
`/etc/fuse.conf` or executes the workflow's root configuration step.

The workflow then ensures the pjdfstest build/runtime prerequisites, clones and
builds only the exact pinned `pjdfstest` checkout with
`prepare-suites.sh --cache "$RUNNER_TEMP/bfuser-live-suites" --suite pjdfstest`
(no credentials, and it does not clone or build `fuse-xfstests`), and runs
`scripts/live/run-live-pjdfstest.sh` as root. For each required variant
(`sync` and `async-session-thread`) that script builds `examples/simple` once,
creates a fresh disposable `--data-dir` and mount, launches simple with
`--suid --dev --auto-unmount` (plus `--async` for session-thread), runs
`run-pjdfstest.sh` with no exclusions, verifies a real `Result: PASS` with no
skipped/failed files and matching `Files=`/`ok` counts, unmounts and cleans up
on success or failure, and records separate `pjdfstest-metadata.txt`,
`pjdfstest-results.tsv`, per-variant `results-*` logs, and build/server logs.
Missing prerequisites record both variants as `not-verified` and fail the step;
actual suite, launcher, cleanup, or build failures record `fail`; skipped output
never counts as a pass. The summary publishes the pjdfstest metadata/results,
a separate pjdfstest artifact is uploaded, and the final enforcement step fails
unless the prerequisite, prepare, and pjdfstest run steps also succeeded.

The workflow separately ensures fuse-xfstests build/runtime prerequisites
(including `fsgqa`/`fsgqa2` users and `libfuse2t64` for legacy fusermount),
prepares only the exact pinned `fuse-xfstests` checkout with
`prepare-suites.sh --suite xfstests`, prepares a writable `/code/logs`, and
runs `scripts/live/run-live-xfstests.sh` as root. It runs both required
variants (`sync` and `async-session-thread`) through the three upstream phases
(main with the pinned 58-entry exclusions, idmapped `-g idmapped -e
generic/645`, ACL `-g acl`), preserves phase result trees, mount logs,
exclusion snapshots, and per-case `Not run` reasons, and records separate
`xfstests-metadata.txt`, `xfstests-results.tsv`, and `xfstests-not-run.tsv`.
Known outcomes are kept distinct: `environment-limited`,
`upstream-unsupported`, `expected-difference`, `unavailable`/`Not run`,
`skipped`/excluded, `port-failure`, and `not-verified`. A phase is `pass` only
when xfstests reports no failures; `Not run` and excluded cases never count as
passes. Missing prerequisites, timeouts/signals, and missing phase summaries
record `not-verified` and fail the step; unexpected fixture/toolchain failures
record `port-failure` and fail the step; recognized limitation-only runs record
non-pass outcomes and exit zero so the lane stays reproducible without claiming
unavailable coverage as passing. The summary publishes xfstests metadata,
results, and Not run outcome counts, a separate xfstests artifact is uploaded,
and enforcement fails unless the user setup, prerequisite, prepare, and run
steps succeeded.

Because Ubuntu 24.04's `fuse` package conflicts with installed `fuse3`, the
workflow downloads the Ubuntu `fuse` `.deb` and extracts only its legacy
`fusermount` binary into a root-owned setuid helper at
`/usr/local/libexec/bfuser-legacy-fuse/fusermount` instead of replacing
`fusermount3`. A separate `host-legacy` step then runs
`scripts/live/run-host-suite.sh --helper
/usr/local/libexec/bfuser-legacy-fuse/fusermount --case legacy-helper-sync
--case legacy-helper-async` as root. It records `host-metadata.txt` and
`host-results.tsv` under `host-legacy/` and publishes a separate artifact; a
helper that is not legacy `fusermount` is recorded `not-verified` rather than
silently passing. The legacy step runs after prerequisite installation and
before xfstests preparation.

`scripts/live/run-live-ci-unprivileged.sh` and `scripts/live/run-live-ci.sh`
write their separate metadata, results, per-command logs, and the shared
`posix-suites.txt` under the runner temp directory. The workflow publishes all
of them to the step summary and uploads them as a run artifact, then fails the
job if the unprivileged, root, host-suite, legacy-helper, pjdfstest, or
xfstests steps did not succeed.
Prerequisite detection is fail-closed: a missing `/dev/fuse`, mount permission,
capability, helper, or native machine records the affected cases as
`not-verified` and exits non-zero; it never counts a missing prerequisite as a
pass. The test summaries are parsed so `failed`, `refused`, or `skipped` cases
and an empty or missing native selection fail or report `not-verified` instead
of passing.

The pinned `pjdfstest` and `fuse-xfstests` suites are bound to this lane in
separate required steps. The runnable `examples/simple` persists a Blood-native snapshot
across mounts for `--data-dir`, maps `--suid` and `--dev` to mount options,
supports session-thread `--async` plus shared/cloned workers, and now handles
the `--idmap`/`--posix-acl` fixture flags plus extended callbacks mknod,
tmpfile, statx, fallocate, lseek, copy_file_range, sync operations, readdirplus,
xattrs, and POSIX ACLs; locks, bmap, ioctl, poll, and full backing/sparse
semantics remain gaps; see
[`examples/simple/README.md`](../examples/simple/README.md). `posix-suites.txt`
records pjdfstest as `separate-pjdfstest-step` and fuse-xfstests as
`separate-xfstests-step`, not `pass`. Local arm64 pjdfstest sync
and session-thread async runs through `examples/simple` pass all 2,732 assertions
each with no exclusions
([PJDFS-sync-arm64-20261227-b](parity/evidence/PJDFS-sync-arm64-20261227-b.md),
[PJDFS-async-arm64-20261227-b](parity/evidence/PJDFS-async-arm64-20261227-b.md)),
and the bound hosted step now passes both variants on both targets
([sync x64](parity/evidence/PJDFS-sync-x64-20261227-a.md),
[async x64](parity/evidence/PJDFS-async-x64-20261227-a.md),
[sync arm64](parity/evidence/PJDFS-sync-arm64-20261227-c.md),
[async arm64](parity/evidence/PJDFS-async-arm64-20261227-c.md)).
The bounded arm64 extended-simple subset at
`9478429` is recorded in
[XFSTESTS-subset-arm64-20261227-a](parity/evidence/XFSTESTS-subset-arm64-20261227-a.md).
Final arm64 sync and async full three-phase runs at code `bd0eb9f`/integration
`775654b` are recorded in
[XFSTESTS-sync-arm64-20261227-e](parity/evidence/XFSTESTS-sync-arm64-20261227-e.md)
and
[XFSTESTS-async-arm64-20261227-e](parity/evidence/XFSTESTS-async-arm64-20261227-e.md):
main reports only environment-limited `generic/633` (`563` not run, `58`
expunged, `generic/696`/`697` pass), ACL reports `Passed all 15 tests`, and
idmapped passes `generic/656`/`698` with `633`/`644`/`689` environment-limited
and `696`/`697` failing only on upstream linuxkit kernel O_TMPFILE EOVERFLOW
(`539dce114465`); `generic/699` not run. Hosted x86-64 and arm64 xfstests
results are recorded separately in the evidence ledger and never promote
`Not run` cases to passes.

## Runners and prerequisites

Runner labels and private-repository behavior follow the official
[GitHub-hosted runners reference][hosted-runners] and
[GitHub Actions billing][actions-billing].

| Target | Runner label | Machine | Runner image basis |
| --- | --- | --- | --- |
| `linux-x64` | `ubuntu-24.04` | `x86_64` | [Ubuntu 24.04 image][ubuntu-x64] |
| `linux-arm64` | `ubuntu-24.04-arm` | `aarch64` | [Ubuntu 24.04 arm64 image][ubuntu-arm64] |

Both images provide the Blood Linux host floor: glibc 2.39 (requires 2.27 or
later) and Clang 16.0.6, 17.0.6, and 18.1.3 (requires 16 or later on x86-64 and
18 or later on arm64). The prebuilt
Blood compiler requires x86-64-v3 on `linux-x64`; arm64 generated code defaults
to Armv8.2-A with dot product and LSE. The workflow keeps the default CPU mode
and asserts `uname -s`, `uname -m`, and `blood --version` before running the
package commands. It also prints `clang --version` and the linked glibc version.
If the host cannot run the pinned compiler, the workflow fails rather than
falling back to emulation.

This repository is private and has GitHub Actions enabled. No self-hosted runners
are currently configured. Standard GitHub-hosted arm64 usage requires no runner
registration or repository permission beyond Actions being available, but on a
private repository it draws from the account's included compute usage and is
then billed at the standard Linux 2-core arm64 rate. The account needs included
compute usage or a valid payment method; GitHub Actions is not available for
private repositories on legacy per-repository plans. GitHub Free includes USD 12
per month of compute usage, and standard Linux rates are USD 0.006 per minute for
2-core x64 and USD 0.005 per minute for 2-core arm64 ([runner pricing][pricing],
[included usage][billing]).

If hosted `ubuntu-24.04-arm` capacity is unavailable to this account, configure a
self-hosted Linux arm64 runner and point the `linux-arm64` matrix entry at it.
Do not replace it with QEMU or cross-architecture emulation, and do not skip the
arm64 job.

## Pinned Blood assets

Both assets come from the official
[Blood v0.0.30 release][blood-release]. The workflow downloads the archive and
`SHA256SUMS.txt`, requires the matching entry to equal the pinned digest below,
verifies it with `sha256sum -c`, extracts `blood` and `std-store/sysroot.k2`,
and adds `blood` to `GITHUB_PATH`.

| Host | Asset | SHA-256 |
| --- | --- | --- |
| `linux-x86_64` | `blood-0.0.30-linux-x86_64.tar.gz` | `634709a5df3dcea0b6922ad6d48c426cfe92987f1457c4a13e678ab4915cf1ab` |
| `linux-arm64` | `blood-0.0.30-linux-arm64.tar.gz` | `db755c912a1de54152ba1cb7bebcc0cf7266356416df4f29e650df3bae96a387` |

The live workflow reuses these exact assets and checksums. `actions/checkout`
is pinned to the `v7.0.1` commit SHA in both workflows, and the live workflow
pins `actions/upload-artifact` to the `v4.6.2` commit SHA.

## Scope and pending evidence

`blood test` discovers `*_tests.blood` files, so executable protocol and session
tests run in the mount-free workflow. Latest hosted aggregate mount-free run
[52728324197](https://github.com/vinimdocarmo/bfuser/actions/runs/52728324197)
passed on both native targets at revision `75a4401` with Blood 0.0.27:
`blood check` was ok, `blood lint` ran on both targets, and 466 mount-free tests
passed per target (`skipped=0`). The workflow now maps all 150 matrix rows from
`scripts/parity/mount-free-map.tsv` and uploads the `mount-free-parity-<target>`
artifact; the first hosted dispatch of that row-level artifact on branch
`task/issue-13-parity-matrix-ci` is
[52850504680](https://github.com/vinimdocarmo/bfuser/actions/runs/52850504680),
which was queued during the GitHub Actions run-start incident. Local row-level
validation is recorded in
[D-x64-20261230-a](parity/evidence/D-x64-20261230-a.md) (hosted aggregate at
`75a4401` plus local QEMU x86-64 `blood check` at `937d9df`) and
[D-arm64-20261230-a](parity/evidence/D-arm64-20261230-a.md) (local native
linux-arm64 container run at `937d9df`, 466/466 tests). The previous hosted
records remain in
[D-x64-20261227-a](parity/evidence/D-x64-20261227-a.md) and
[D-arm64-20261227-b](parity/evidence/D-arm64-20261227-b.md).

Latest hosted [Live Linux CI run
52157641694](https://github.com/vinimdocarmo/bfuser/actions/runs/52157641694)
passed on both hosted `linux-x64` and `linux-arm64` at `775654b`:
`results.tsv` has 46 root-lane rows (root-live-tests aggregate picked/executed/passed
14/14 plus 45 example smoke commands), the separate unprivileged helper row
passed (47 total rows), host-suite config-absent passed 4/4 rows and
config-active passed 3/3 rows, and the separate required pjdfstest step passed
both sync and async variants with 205 files and 2,732 assertions each, all
`pass` with exit status 0. `optional_not_applicable_cases=0`, and the passthrough
probe on both targets reported `result=supported` (init offer 7.45,
`FUSE_PASSTHROUGH` offered, `backing_open id=1`, close ok). Its per-target
records are [L-sync-x64-20261227-f](parity/evidence/L-sync-x64-20261227-f.md)
and [L-sync-arm64-20261227-h](parity/evidence/L-sync-arm64-20261227-h.md)
(with separate hosted pjdfstest results recorded there). Notifier tests printed
exact observed ABI diagnostics (entry invalidation, delete, inc_epoch, prune,
resend): negotiated 7.45, offered flags `0x5ff73fffffb`, reply flags
`0x60408021`, negotiated flags `0x20408021`, kernel capabilities
`0x5ff33fffffb` on both hosted kernels; these are scoped to those tests and
kernels, not all-kernel assumptions. Historical failed arm64 run
[52109430119](https://github.com/vinimdocarmo/bfuser/actions/runs/52109430119)
remains preserved as a resolved test-race result. The dedicated pjdfstest
prepare/run steps passed on both hosted targets. The workflow now binds pinned
fuse-xfstests sync/async in a separate required step, runs legacy `fusermount`
host-suite sync/async cases from an extracted setuid helper, and includes
explicit session-thread async backing live tests; local arm64 container
validation at `b883ad7` passes the new xfstests runner (with every `Not run`
outcome classified as non-pass), the new async backing tests (16/16 root live),
and legacy helper cases (2/2), recorded in
[XFSTESTS-sync-arm64-20261230-a](parity/evidence/XFSTESTS-sync-arm64-20261230-a.md),
[XFSTESTS-async-arm64-20261230-a](parity/evidence/XFSTESTS-async-arm64-20261230-a.md),
and [L-sync-arm64-20261230-b](parity/evidence/L-sync-arm64-20261230-b.md).
Final arm64 fixture evidence remains in
[XFSTESTS-sync-arm64-20261227-e](parity/evidence/XFSTESTS-sync-arm64-20261227-e.md)
and [XFSTESTS-async-arm64-20261227-e](parity/evidence/XFSTESTS-async-arm64-20261227-e.md),
the historical `e589b4d` record marked fixed. The hosted x86-64/arm64 rerun of
the new steps was dispatched but stayed queued during the GitHub Actions
incident, so hosted x86-64 xfstests evidence is still pending. The canonical
fetched consumer was not exercised. Full live async coverage and feature-specific
live rows remain pending. The mount-free workflow records Build and API and
deterministic protocol row evidence and the matrix marks 32 rows pass where all
applicable cells are complete; live-only cells stay pending.

The live workflow's run metadata and per-case results are attached to each run
as artifacts. A hosted live run becomes evidence only after its run record is
added under `docs/parity/evidence/` and linked from
[Environments and evidence](parity/environments.md); a completed workflow alone
is not a parity claim.

[hosted-runners]: https://docs.github.com/en/actions/reference/runners/github-hosted-runners
[actions-billing]: https://docs.github.com/en/billing/concepts/product-billing/github-actions
[pricing]: https://docs.github.com/en/billing/reference/actions-runner-pricing
[billing]: https://docs.github.com/en/billing/concepts/product-billing/github-actions#included-compute-usage-and-storage
[ubuntu-x64]: https://github.com/actions/runner-images/blob/main/images/ubuntu/Ubuntu2404-Readme.md
[ubuntu-arm64]: https://github.com/actions/runner-images/blob/main/images/ubuntu/Ubuntu2404-Arm64-Readme.md
[blood-release]: https://github.com/anomalyco/blood/releases/tag/v0.0.30
