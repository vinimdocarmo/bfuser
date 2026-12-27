# Live POSIX suite preparation

Prepared runners, checks, and the native `/dev/fuse` live CI lane for issue
#14. No pinned pjdfstest or fuse-xfstests suite is bound into CI or has run
there. A local Linux arm64 pjdfstest baseline against the current writable
`examples/simple` fixture after persistent symlinks recorded real sync and
session-thread `--async` failures pending fixture compatibility (205 files, 2,732
assertions, 2,464 passed, 268 failed, 0 skipped, 0 not-run per variant); see
[`PJDFS-sync-arm64-20261227-a`](../../docs/parity/evidence/PJDFS-sync-arm64-20261227-a.md)
and
[`PJDFS-async-arm64-20261227-a`](../../docs/parity/evidence/PJDFS-async-arm64-20261227-a.md).
Those are not parity passes. The separate hosted live CI lane ran the root live tests and supported
hello/null/simple smoke commands; its per-target evidence is recorded in
[`L-sync-x64-20261227-a`](../../docs/parity/evidence/L-sync-x64-20261227-a.md)
and
[`L-sync-arm64-20261227-b`](../../docs/parity/evidence/L-sync-arm64-20261227-b.md),
with FUSE ABI/feature prerequisites unknown in the artifacts. Pinned POSIX
suites remain pending.

Blocked POSIX work remains until the bfuser examples and a mount fixture exist:
bind one of the compatible fixture commands to the bfuser example filesystem,
add Linux x86-64 and arm64 suite jobs for `/dev/fuse` with the required
privileges/helpers, run both variants plus the idmapped and ACL groups, and
feed the per-case results into the parity matrix owned by #13.

## Pinned upstream inputs

| Input | Revision | Used for |
| --- | --- | --- |
| Reference `cberner/fuser` | `b5b0f1d681914755582087bfe8b86bf754ff6509` | Upstream `pjdfs.sh`, `xfstests.sh`, and `tests/macos_pjdfs.sh` contracts |
| `fleetfs/pjdfstest` | `d3beed6f5f15c204a8af3df2f518241931a42e94` | POSIX suite |
| `fleetfs/fuse-xfstests` | ref `fleetfs-xfs-v2026.03.20`, commit `2fde5edbff502197ec41d90c4b97dc0d961854f0` | xfstests runner and filters |

`prepare-suites.sh` fetches those exact commits and builds them in an explicit
cache directory. It does not run suite cases.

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
  `findmnt -rncv -S fuser`. The upstream scripts write mount logs to
  `/code/logs`. `check` retains `Not run` entries and writes `.notrun` result
  files under its results directory.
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
  `--auto-unmount --dev [--idmap|--posix-acl] [--async]`.
  It must run in the foreground until unmounted, mount with a `findmnt` source
  matching `fuser`, and serve the requested synchronous or session-thread async
  variant. No future bfuser CLI names are assumed.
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

## Verification without live execution

`tests/live/run-tests.sh` runs syntax checks, pure guard tests, exclusion
provenance checks, mock-command orchestration tests, fresh-results isolation
regressions, tee/copy failure regressions, and cleanup mountinfo regressions.
Mock commands replace `prove`, `check`, `git`, `uname`, `id`, `mountpoint`,
`umount`, `tee`, and `cp`, so the tests never execute real suite cases or
touch a real mount.

## Remaining work

- Bind the fixture command to a bfuser example filesystem that can serve both
  variants and the upstream mount options (sync, idmap, ACL, auto-unmount).
  The runnable `examples/simple` accepts `--data-dir`, `--auto-unmount`, and
  session-thread `--async`, and persists its Blood-native runtime tree across
  mounts, but it uses its own snapshot format rather than the upstream Rust
  store and rejects `--suid`, `--dev`, `--idmap`, and `--posix-acl`. It also
  lacks the extended callbacks required by pjdfstest/xfstests. See
  `examples/simple/README.md`.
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
  fails. Its first hosted run
  [52107453646](https://github.com/vinimdocarmo/bfuser/actions/runs/52107453646)
  passed on both targets at `04a75d4`; the records are
  [`L-sync-x64-20261227-a`](../../docs/parity/evidence/L-sync-x64-20261227-a.md)
  and
  [`L-sync-arm64-20261227-b`](../../docs/parity/evidence/L-sync-arm64-20261227-b.md).
  That artifact does not record negotiated FUSE ABI, capability flags, or
  unprivileged helper evidence; the persistence smoke cases, `--show-output`
  live diagnostics, and the unprivileged case await the next hosted run.
- Re-run pjdfstest on both targets and run real xfstests suites on disposable
  Linux x86-64 and arm64 environments with `/dev/fuse` after `examples/simple`
  satisfies their fixture contract; record kernel, ABI, privilege, mount mode,
  suite revisions, exclusions, and per-case outcomes in #13's matrix, and update
  the arm64 pjdfstest baseline records once compatibility failures are fixed.
  Bind those suites into CI only after the fixture contract is met; they are not
  part of `run-live-ci.sh` today.
