# Live POSIX suite preparation

Prepared runners, checks, and the native `/dev/fuse` live CI lane for issue
#14. Pinned `pjdfstest` is bound into hosted live CI as a separate required step
for both `sync` and `async-session-thread` variants. After the hard-link and
permission fixes, local arm64 runs pass all 205 files and 2,732 assertions with
no exclusions using `examples/simple --data-dir --suid --dev --auto-unmount`
([`PJDFS-sync-arm64-20261227-b`](../../docs/parity/evidence/PJDFS-sync-arm64-20261227-b.md)
and
[`PJDFS-async-arm64-20261227-b`](../../docs/parity/evidence/PJDFS-async-arm64-20261227-b.md)).
The hosted required step passes both variants on both targets at `41a3baf`,
`0e97d80`, and `775654b` with 205 files and 2,732 assertions each:
[`PJDFS-sync-x64`](../../docs/parity/evidence/PJDFS-sync-x64-20261227-a.md),
[`PJDFS-async-x64`](../../docs/parity/evidence/PJDFS-async-x64-20261227-a.md),
[`PJDFS-sync-arm64`](../../docs/parity/evidence/PJDFS-sync-arm64-20261227-c.md),
and
[`PJDFS-async-arm64`](../../docs/parity/evidence/PJDFS-async-arm64-20261227-c.md);
the later reruns are recorded in
[`L-sync-x64-20261227-e`](../../docs/parity/evidence/L-sync-x64-20261227-e.md),
[`L-sync-arm64-20261227-g`](../../docs/parity/evidence/L-sync-arm64-20261227-g.md),
[`L-sync-x64-20261227-f`](../../docs/parity/evidence/L-sync-x64-20261227-f.md),
and
[`L-sync-arm64-20261227-h`](../../docs/parity/evidence/L-sync-arm64-20261227-h.md).
`fuse-xfstests` is bound into hosted live CI as a separate required step for
both `sync` and `async-session-thread` variants through `run-live-xfstests.sh`
on both targets, and legacy `fusermount` host-suite cases run in a separate
hosted step. The runner and new async backing/legacy cases pass local arm64
container validation at `b883ad7`
([sync a](../../docs/parity/evidence/XFSTESTS-sync-arm64-20261230-a.md),
[async a](../../docs/parity/evidence/XFSTESTS-async-arm64-20261230-a.md),
[L-sync-arm64-20261230-a](../../docs/parity/evidence/L-sync-arm64-20261230-a.md));
the hosted x86-64/arm64 rerun was dispatched but queued during the GitHub
Actions incident. Historical local arm64 baselines below are retained as
fixture-compatibility records; current evidence includes the local arm64
three-phase records and the earlier hosted live records. A historical local arm64 baseline
at `06551c1` recorded bounded sync and async failures
(main-phase timeouts and rejected `--idmap`/`--posix-acl` probes); the current
fixture now implements those flags and many extended callbacks, with bounded
subsets passing; see
[`XFSTESTS-sync-arm64-20261227-a`](../../docs/parity/evidence/XFSTESTS-sync-arm64-20261227-a.md)
and
[`XFSTESTS-async-arm64-20261227-a`](../../docs/parity/evidence/XFSTESTS-async-arm64-20261227-a.md).
After the bounded write log and signal-preserving runner at `b461302`, sync and
async baselines again hit bounded main-phase timeouts with store-lock remount
races, permission mismatches, and OOM-kill cascades, while preserving partial
result trees and termination metadata; see
[`XFSTESTS-sync-arm64-20261227-b`](../../docs/parity/evidence/XFSTESTS-sync-arm64-20261227-b.md)
and
[`XFSTESTS-async-arm64-20261227-b`](../../docs/parity/evidence/XFSTESTS-async-arm64-20261227-b.md).
At `bb59a18` the disk-backed content store removed those OOM kills and
slowness: full sync and async three-phase baselines completed within the 1800 s
bound (566 s sync, 590 s async) with no timeout or OOM, but still failed on the
store lock remount race, permission mismatches, and functional mismatches (sync
main 90 failures, async main 94; idmapped 6 of 8 and ACL 1 of 15 both variants);
see
[`XFSTESTS-sync-arm64-20261227-c`](../../docs/parity/evidence/XFSTESTS-sync-arm64-20261227-c.md)
and
[`XFSTESTS-async-arm64-20261227-c`](../../docs/parity/evidence/XFSTESTS-async-arm64-20261227-c.md).
At historical `e589b4d` (code fixes `8c11a5d`), fresh arm64 sync and
session-thread async full three-phase baselines completed within the 1800 s
bound (704 s sync, 694 s async) with no timeout, OOM, or mount-lock log lines;
all previously failing fixture tests except `generic/696`/`697` passed. Both
remained failures at that commit: sync and async main `Ran: 723` (158 pass, 2
fail: `generic/633` environment-limited and `generic/697` fixture; 563 not run,
58 expunged), idmapped 2 pass/5 fail/1 not run (`generic/633`/`644`/`689`
environment-limited; `generic/696`/`697` fixture; `generic/645` expunged), and
ACL `Passed all 15 tests` (12 executed passes, 3 not run). The fresh sync rerun
superseded imported fix-agent logs; see
[`XFSTESTS-sync-arm64-20261227-d`](../../docs/parity/evidence/XFSTESTS-sync-arm64-20261227-d.md)
and
[`XFSTESTS-async-arm64-20261227-d`](../../docs/parity/evidence/XFSTESTS-async-arm64-20261227-d.md).
At code `bd0eb9f`/integration `775654b`, final arm64 full three-phase runs fix
those historical fixture failures:
[`XFSTESTS-sync-arm64-20261227-e`](../../docs/parity/evidence/XFSTESTS-sync-arm64-20261227-e.md)
and
[`XFSTESTS-async-arm64-20261227-e`](../../docs/parity/evidence/XFSTESTS-async-arm64-20261227-e.md)
report main `Failed 1 of 723 tests` only environment-limited `generic/633`
(`563` not run with reasons, `58` expunged, `generic/696`/`697` pass in main),
ACL `Passed all 15 tests` (12 executed passes, 3 not run), idmapped
`generic/656`/`698` pass with `generic/633`/`644`/`689` environment-limited and
`generic/696`/`697` failing only on upstream linuxkit kernel O_TMPFILE EOVERFLOW
(`539dce114465`; `generic/699` not run); runner `exit_status` remains 1 from
those environment/upstream-kernel limitations. The bounded arm64 extended-simple
subset at
`9478429` is recorded in
[`XFSTESTS-subset-arm64-20261227-a`](../../docs/parity/evidence/XFSTESTS-subset-arm64-20261227-a.md):
targeted main executed passes 001/004/008/013/020/037/075, ACL 9/9, idmap
696/697/698 pass with 644/689 environment-limited, and pjdfstest 205 files/2,732
assertions with `Result: PASS` in both variants; it is not the full 743-test
matrix. The hosted live CI lane runs root live tests, the unprivileged helper
case, the host suite, and all example smoke commands; its latest per-target
evidence is recorded in
[`L-sync-x64-20261227-f`](../../docs/parity/evidence/L-sync-x64-20261227-f.md)
and
[`L-sync-arm64-20261227-h`](../../docs/parity/evidence/L-sync-arm64-20261227-h.md)
(run 52157641694 at `775654b`: 46 root-lane rows plus unprivileged helper row,
47 total, host-suite config-absent 4/4 and config-active 3/3, pjdfstest
sync/async 205 files/2,732 assertions each, 0 not-applicable, passthrough probe
supported). Notifier tests printed the scoped ABI diagnostics.

Remaining `fuse-xfstests` work is the full three-phase matrix on Linux x86-64
with `/dev/fuse` and the required privileges/helpers. Arm64 fixture parity is
recorded at `bd0eb9f`/`775654b`; linuxkit environment-limited `generic/633`/
`644`/`689` and upstream-kernel idmapped `generic/696`/`697` EOVERFLOW
limitations remain environment constraints, not fixture failures. Locks, bmap,
ioctl, poll, and full backing/sparse semantics remain gaps. Per-case results
feed the parity matrix owned by #13.

## Pinned upstream inputs

| Input | Revision | Used for |
| --- | --- | --- |
| Reference `cberner/fuser` | `b5b0f1d681914755582087bfe8b86bf754ff6509` | Upstream `pjdfs.sh`, `xfstests.sh`, and `tests/macos_pjdfs.sh` contracts |
| `fleetfs/pjdfstest` | `d3beed6f5f15c204a8af3df2f518241931a42e94` | POSIX suite |
| `fleetfs/fuse-xfstests` | ref `fleetfs-xfs-v2026.03.20`, commit `2fde5edbff502197ec41d90c4b97dc0d961854f0` | xfstests runner and filters |

`prepare-suites.sh` fetches those exact commits and builds them in an explicit
cache directory. `--suite pjdfstest` builds only the pinned pjdfstest checkout
and never clones or builds `fuse-xfstests`; `--suite xfstests` builds only that
suite, and the default `--suite all` keeps the combined path. It does not run
suite cases. Build prerequisites must already be installed in the environment
(the script does not install packages): `git`, `make`, `gcc`/`cc`, `autoconf`,
`automake`, `libtool`, `libtool-bin`, `pkg-config` with `pkg.m4`, `xfslibs-dev`,
`uuid-dev`, `libattr1-dev`, `libacl1-dev`, `libaio-dev`, `libgdbm-dev`,
`liburing-dev`, `xfsprogs`, `e2fsprogs`, `quota`, `attr`, `uuid-runtime`,
`sqlite3`, `fio`, `dbench`, and `gawk` for the pinned fuse-xfstests build and
test environment. On Ubuntu 24.04 arm64 the disposable preparation container
installed `build-essential autoconf automake bc libtool libtool-bin pkg-config
acl attr e2fsprogs fio gawk gettext indent libacl1-dev libaio-dev libattr1-dev
libcap-dev libgdbm-compat-dev libgdbm-dev liburing-dev libuuid1 lvm2 psmisc
python3 quota sed sqlite3 uuid-dev uuid-runtime xfslibs-dev xfsprogs
libtirpc-dev dbench keyutils libbtrfsutil-dev libbtrfs-dev`, plus
`fsgqa`/`fsgqa2` test users. Missing `pkg.m4` leaves `PKG_CHECK_MODULES`
unexpanded and surfaces as autoconf `AC_DEFINE`/`AC_DEFINE_UNQUOTED` errors; the
script fails with a direct missing-prerequisite message and cleans a stale
incomplete fuse-xfstests configure tree before building.

The upstream scripts and their Linux assumptions:

- `fuser@pin/pjdfs.sh` runs `prove -rf /code/pjdfstest/tests` from a mount
  served by the writable example. It applies no Linux exclusions. The three
  upstream variants are synchronous, session-thread async (`--async` without
  the Tokio feature), and Tokio async. The parity decision excludes the Tokio
  variant, so the runner accepts only `sync` and `async-session-thread`.
- `fuser@pin/xfstests.sh` runs three phases against `fuse.fuser`:
  `./check-fuser -E xfs_excludes.txt` for the default `auto` group,
  `./check-fuser -g idmapped -e generic/645` with `--idmap`, and
  `./check-fuser -g acl` with `--posix-acl`. Each mount option list starts
  with `--auto-unmount --dev`, followed by the phase option and the API
  variant option. `xfs_excludes.txt` is built from 58 `generic/NNN` entries in
  that script, with their reasons in comments.
- `fuse-xfstests@pin/common/fuser` invokes `fuser --data-dir DATA --mount-point
  MNT --suid $FUSER_EXTRA_MOUNT_OPTIONS`, and `common/rc` checks the mount with
  `findmnt -rncv -S fuser`. On linuxkit kernels the runner omits that default
  `--suid` option because their FUSE `security.capability` getxattr rejects
  mounted exec with `EINVAL`; other kernels keep it unchanged. The upstream
  scripts write mount logs to `/code/logs`. `check` retains `Not run` entries
  and writes `.notrun` result files under its results directory. On the same
  linuxkit kernel (which includes Linux commit `539dce114465`, "fs: refuse
  O_TMPFILE creation with an unmapped fsuid or fsgid"), `vfs_tmpfile` rejects a
  caller whose uid/gid (uid 0 in the harness) is unmapped by the test's
  idmapped-mount user namespace (`0 10000 10000`) with `EOVERFLOW` before the
  FUSE callback; this reproduces on ext4 and tmpfs, so `generic/696` and the
  idmapped suite in `generic/697` log `openat_tmpfile_supported - Value too
  large for defined data type`. That is an environment/kernel limitation
  rather than a fixture failure.
- `fuser@pin/tests/macos_pjdfs.sh` excludes macOS limit and switch-user cases.
  Those are macOS-specific and are not applied to the Linux runner.

`xfstests-exclusions.txt` carries the pinned upstream entries and reasons
verbatim, with the provenance header added. Do not add or remove exclusions
here without a corresponding reviewed reason.

## Runners

Both runners support `--check` (alias `--dry-run`) to validate inputs and print
the command plan without creating run state or running cases.

### `run-pjdfstest.sh`

```sh
scripts/live/run-pjdfstest.sh --check \
  --mount /tmp/provided-fuse-mount \
  --suite-dir /path/to/live-suites/pjdfstest \
  --results-dir /tmp/pjdfstest-run \
  --variant sync
```

Requirements and guards:

- The operator provides an already-mounted disposable FUSE mount. The runner
  resolves the path, requires it in `/proc/self/mountinfo` with fstype `fuse`,
  `fuse.*`, or `fuseblk`, and refuses `/`, non-directories, unmounted paths,
  and non-FUSE mounts. It does not mount, unmount, or kill the server.
- The suite checkout must be exactly the pinned revision with no tracked
  modifications and have the built `pjdfstest` binary.
- Actual runs require Linux, uid 0, and the commands used by the upstream
  suite (`prove`, `bc`, `openssl`, `dd`).
- Results must be outside the mount and fresh: either a nonexistent path or an
  existing empty directory. A non-empty results directory is refused so old
  logs and `Not run` records cannot be replaced or mixed. The run writes
  `metadata.txt`, `pjdfs.log`, and `exit_status`. A `tee` failure or missing
  log makes the run fail rather than report a pass. No exclusions are added
  for Linux and no passing summary is invented.

### `run-live-pjdfstest.sh`

```sh
scripts/live/run-live-pjdfstest.sh \
  --log-dir /tmp/pjdfstest-ci \
  --suite-dir /path/to/prepared/pjdfstest
```

Run as root on GNU/Linux with `/dev/fuse`, a mount helper, Blood, the pinned
built pjdfstest checkout, and the suite runtime commands (`prove`, `bc`,
`openssl`, `dd`). It builds `examples/simple` once and runs both required
variants (`sync` and `async-session-thread`), each with a fresh disposable
`--data-dir` and mount launched with `--suid --dev --auto-unmount` (plus
`--async` for session-thread). Each variant runs `run-pjdfstest.sh` with no
exclusions, requires `Result: PASS` with no skipped/failed output and matching
`Files=`/`ok` file counts, unmounts and cleans up on success or failure, and
writes separate `pjdfstest-metadata.txt`, `pjdfstest-results.tsv`, per-variant
`results-*` logs, and build/server logs under `--log-dir`. Missing prerequisites
record both variants `not-verified` and exit non-zero; actual suite, launcher,
cleanup, or build failures record `fail`; skipped output never passes. The
hosted live workflow prepares pjdfstest with
`prepare-suites.sh --suite pjdfstest` and prepares fuse-xfstests in its own
separate step, so each suite is built and reported independently.

### `run-live-xfstests.sh`

```sh
scripts/live/run-live-xfstests.sh \
  --log-dir /tmp/xfstests-ci \
  --suite-dir /path/to/prepared/fuse-xfstests \
  [--helper /path/to/fusermount3] [--timeout SECONDS]
```

Run as root on GNU/Linux with `/dev/fuse`, a mount helper, Blood, the pinned
built fuse-xfstests checkout, writable `/code/logs` (or
`BFUSER_LIVE_CODE_LOGS_DIR`), and `fsgqa`/`fsgqa2` users. It builds
`examples/simple` once and runs both required variants (`sync` and
`async-session-thread`), each through the three pinned upstream phases (main
with upstream exclusions, idmapped `-g idmapped -e generic/645`, and ACL `-g
acl`). It preserves each phase's result tree, logs, exclusion snapshot, and
per-case `Not run` reasons, writes `xfstests-metadata.txt`,
`xfstests-results.tsv`, and `xfstests-not-run.tsv` under `--log-dir`, and
classifies failures and `Not run` entries separately as `environment-limited`,
`upstream-unsupported`, `expected-difference`, `unavailable`, or `port-failure`.
Missing prerequisites, timeouts/signals, and missing phase summaries record
`not-verified` and exit non-zero; unexpected fixture/toolchain failures record
`port-failure` and exit non-zero; known environment-limited,
upstream-unsupported, and expected-difference outcomes are recorded explicitly
as non-pass outcomes and exit zero with `gate_outcome=pass` so the lane stays
reproducible without counting unavailable cases as passes. Nothing is recorded
as `pass` unless the phase reports no failures; `Not run` and expunged
exclusions are never counted as passes.

### `run-xfstests.sh`

```sh
scripts/live/run-xfstests.sh --check \
  --fixture /path/to/xfstests-fixture.conf \
  --suite-dir /path/to/live-suites/fuse-xfstests \
  --results-dir /tmp/xfstests-run \
  --variant async-session-thread
```

A fixture file is plain `KEY=VALUE` data, not shell code. See
`fixture.example.conf`:

```ini
DISPOSABLE_ROOT=/var/tmp/bfuser-live-suite-disposable
MOUNT_COMMAND=/path/to/compatible-mount-fixture
# MOUNT_MODE=direct
```

Requirements and guards:

- `DISPOSABLE_ROOT` must be an absolute existing empty directory, not a
  symlink, not `/`, `/tmp`, `/var/tmp`, `/home`, `/mnt`, `/code`, other system
  directories, or `$HOME`. The runner creates one fresh `run.XXXXXX`
  subdirectory and puts all test and scratch data directories below it. It
  refuses results inside that root. xfstests is destructive: never point
  `TEST_DEV`, `SCRATCH_DEV`, or this fixture at a block device or existing
  general storage.
- `MOUNT_COMMAND` must be an absolute executable compatible with the pinned
  upstream `fuser` command contract. The runner exposes it as `fuser` on
  `PATH` and invokes it as:
  `fuser --data-dir DATA --mount-point MNT --suid` plus
  `--auto-unmount --dev [--idmap|--posix-acl] [--async]` (with `--suid` omitted
  on linuxkit kernels as noted above).
  It must run in the foreground until unmounted, mount with a `findmnt` source
  matching `fuser`, and serve the requested synchronous or session-thread async
  variant. No future bfuser CLI names are assumed. The runner makes its fixture
  root and per-phase mount directories traversable so unprivileged xfstests
  accounts can reach the mounted trees.
- Actual runs require Linux, uid 0, `/dev/fuse`, the pinned suite built with
  `check`, `include/builddefs`, and generated group lists, plus a writable
  `/code/logs` directory because the pinned upstream scripts hardcode it.
- Results must be fresh: either a nonexistent path or an existing empty
  directory. Non-empty results directories are refused, so repeated runs
  cannot replace or mix prior logs or `Not run` records.
- The runner stages a copy of the suite under the disposable run directory,
  resets only `/code/logs/xfstests_mount.log`, and runs the three upstream
  phases using the pinned suite's `RESULT_BASE` support. Each phase gets its
  own empty results directory under the run tree, so phase results cannot
  contain earlier phase output. It copies each phase's full results tree
  (including `Not run` records), phase logs, mount logs, the exclusions
  snapshot, `metadata.txt`, and `exit_status` into the fresh results directory.
  A `tee` failure, missing log, missing results tree, or failed copy makes the
  run fail rather than report a pass.
- Cleanup unmounts only the configured fixture mountpoints, then inspects
  mountinfo for every mountpoint equal to or below the whole run tree,
  including bind mounts. If any mount remains, or if mountinfo cannot be
  inspected or parsed, the run tree is left in place with a warning and no
  recursive delete occurs.
- Signal and timeout handling: on `TERM`, `INT`, or `HUP`, the runner stops
  only the active phase process group, copies the current phase's partial
  `RESULT_BASE` tree (including its `.notrun`/result files) and mount log into
  `RESULTS_DIR`, keeps already completed phase result directories, writes
  `terminated.txt` (`phase`, `signal`, `exit_status`, `phase_completed=no`,
  `phase_status=terminated`, copy flags, and partial phase log path), appends
  `terminated=yes` and matching fields to `metadata.txt`, writes a nonzero
  `exit_status`, and exits with `128+signal`. Repeated signals during
  finalization are ignored; cleanup still refuses to delete any tree with a
  remaining mount or failed mountinfo inspection. Planners can wrap the runner
  in GNU `timeout`; the runner does not depend on a second `TERM` to trigger
  finalization, and a timed-out or signaled run is never reported as a pass.

## Verification without live execution

`tests/live/run-tests.sh` runs syntax checks, pure guard tests, exclusion
provenance checks, mock-command orchestration tests, fresh-results isolation
regressions, tee/copy failure regressions, signal/timeout partial-result
preservation regressions, and cleanup mountinfo regressions. Mock commands
replace `prove`, `check`, `git`, `uname`, `id`, `mountpoint`, `umount`, `tee`,
and `cp`, so the tests never execute real suite cases or touch a real mount.

## Remaining work

- Bind the fixture command to a bfuser example filesystem that can serve both
  variants and the upstream mount options (sync, idmap, ACL, auto-unmount).
  The runnable `examples/simple` accepts `--data-dir`, `--auto-unmount`,
  session-thread `--async`, `--suid`, `--dev`, `--idmap`, `--posix-acl`,
  `--n-threads N`, and `--clone-fd`, persists a bounded log plus atomic
  Blood-native snapshots, and implements extended xattr/ACL and file callbacks.
  It still uses its own store format rather than Rust `rmp-serde`, rejects
  `--fsck`/verbosity, and leaves locks, bmap, ioctl, poll, and full
  backing/sparse semantics unimplemented. See `examples/simple/README.md`.
- Complete the remaining pinned host/session, helper, `simple`, and passthrough
  cases. The supported hello/null/simple smoke slice is recorded in
  [`E-arm64-20261227-a`](../../docs/parity/evidence/E-arm64-20261227-a.md).
- The native `/dev/fuse` CI lane in `.github/workflows/live-linux.yml` runs a
  distinct unprivileged helper case as the non-root runner user
  (`run-live-ci-unprivileged.sh`,
  `blood test --engine native --tag live-unprivileged`) before the privileged
  root lane (`run-live-ci.sh`) so root build state cannot block it. It probes
  and records uid, capability,
  helper, privilege, mount permission, and per-case outcomes separately, fails
  missing prerequisites or empty/skipped selections as `not-verified`/fail,
  and keeps pinned POSIX suites separate. The root lane still runs and reports
  even if the unprivileged case cannot run, and the job fails if either step
  fails. The root lane includes the runnable example smokes (dedicated
  async_hello, simple symlink/hardlink/persistence/worker/suid-dev, ioctl,
  poll_client, poll, notification, and passthrough/passthrough_fork examples);
  passthrough cases are gated by `probe-fuse-passthrough.sh`, which checks the
  live kernel INIT offer and `FUSE_DEV_IOC_BACKING_OPEN`, recording absent
  optional support as `not-applicable` with probe evidence rather than failing
  a valid kernel or passing a skipped effect. Latest hosted run
  [52157641694](https://github.com/vinimdocarmo/bfuser/actions/runs/52157641694)
  passed on both targets at `775654b` with 46 root-lane rows (14/14 root-live
  aggregate + 45 smoke commands), unprivileged helper (47 total rows),
  host-suite config-absent 4/4 and config-active 3/3, pjdfstest sync/async
  205 files/2,732 assertions each, 0 not-applicable, and probe
  `result=supported`; records are
  [`L-sync-x64-20261227-f`](../../docs/parity/evidence/L-sync-x64-20261227-f.md)
  and
  [`L-sync-arm64-20261227-h`](../../docs/parity/evidence/L-sync-arm64-20261227-h.md).
  Notifier tests printed exact ABI diagnostics scoped to those tests and hosted
  kernels; per-backing-test ABI/flags were not printed. Historical failed arm64
  run 52109430119 is kept in those records as a resolved release-race test
  result.
- The pjdfstest prepare/run steps are bound to `.github/workflows/live-linux.yml`
  for hosted x86-64 and arm64, and their hosted runs passed both variants on
  both targets at `41a3baf`, `0e97d80`, and `775654b`; records are
  [`PJDFS-sync-x64`](../../docs/parity/evidence/PJDFS-sync-x64-20261227-a.md),
  [`PJDFS-async-x64`](../../docs/parity/evidence/PJDFS-async-x64-20261227-a.md),
  [`PJDFS-sync-arm64`](../../docs/parity/evidence/PJDFS-sync-arm64-20261227-c.md),
  and
  [`PJDFS-async-arm64`](../../docs/parity/evidence/PJDFS-async-arm64-20261227-c.md);
  the later reruns are recorded in
  [`L-sync-x64-20261227-e`](../../docs/parity/evidence/L-sync-x64-20261227-e.md),
  [`L-sync-arm64-20261227-g`](../../docs/parity/evidence/L-sync-arm64-20261227-g.md),
  [`L-sync-x64-20261227-f`](../../docs/parity/evidence/L-sync-x64-20261227-f.md),
  and
  [`L-sync-arm64-20261227-h`](../../docs/parity/evidence/L-sync-arm64-20261227-h.md).
  The bounded arm64 xfstests baselines at `b461302` made heavy tests fast but
  still timed out in the main phase with `persistent simple store is already
  locked` remount races, `generic/125`/`126` permission mismatches, and repeated
  fuser OOM-kill/`_check_dmesg` cascades; those baselines rejected
  `--idmap`/`--posix-acl` and preserved partial results and terminated metadata
  on signal. At `bb59a18` the disk-backed content store removed the OOM/slowness
  and both full three-phase baselines completed within 1800 s with no timeout or
  OOM, but still failed (sync main 90 failures, async main 94; idmapped 6 of 8
  and ACL 1 of 15 both variants) on store-lock remount races, permission
  mismatches, and functional mismatches; see
  [`XFSTESTS-sync-arm64-20261227-c`](../../docs/parity/evidence/XFSTESTS-sync-arm64-20261227-c.md)
  and
  [`XFSTESTS-async-arm64-20261227-c`](../../docs/parity/evidence/XFSTESTS-async-arm64-20261227-c.md).
  At historical `e589b4d` fresh sync and async full three-phase baselines
  completed within 1800 s with no timeout/OOM/lock lines and still failed on
  environment-limited `generic/633`/`644`/`689` and then-current fixture
  failures `generic/696`/`697` (sync and async main 158 pass/2 fail, idmapped 2
  pass/5 fail, ACL 12 pass/0 fail); those historical fixture failures were fixed
  by `bd0eb9f`, see
  [`XFSTESTS-sync-arm64-20261227-d`](../../docs/parity/evidence/XFSTESTS-sync-arm64-20261227-d.md)
  and
  [`XFSTESTS-async-arm64-20261227-d`](../../docs/parity/evidence/XFSTESTS-async-arm64-20261227-d.md).
  Final arm64 sync and async full three-phase runs at `bd0eb9f`/`775654b` are
  recorded in
  [`XFSTESTS-sync-arm64-20261227-e`](../../docs/parity/evidence/XFSTESTS-sync-arm64-20261227-e.md)
  and
  [`XFSTESTS-async-arm64-20261227-e`](../../docs/parity/evidence/XFSTESTS-async-arm64-20261227-e.md)
  (main only env-limited `generic/633`, 563 not run with reasons, 58 expunged,
  `696`/`697` pass in main; ACL `Passed all 15 tests`; idmapped `656`/`698` pass,
  `633`/`644`/`689` env-limited, `696`/`697` upstream-kernel EOVERFLOW, `699`
  not run). The bounded extended-simple subset at `9478429` is recorded in
  [`XFSTESTS-subset-arm64-20261227-a`](../../docs/parity/evidence/XFSTESTS-subset-arm64-20261227-a.md).
  Run the full matrix on disposable Linux x86-64 environments; bind it only
  after its contract is met. It is not part of this lane today.
