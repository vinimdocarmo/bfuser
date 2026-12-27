# Run XFSTESTS-async-arm64-20261227-a

- Run ID: XFSTESTS-async-arm64-20261227-a
- Lane: XFSTESTS-async (pinned fuse-xfstests baseline)
- Scope: Pinned `fuse-xfstests` session-thread `--async` variant through the current writable `examples/simple --async --data-dir --auto-unmount` fixture using the documented `run-xfstests.sh` three-phase contract. Actual bounded baseline, including timeout and fixture incompatibility; pending compatibility and not a parity pass. No matrix cell marked pass.
- Outcome: fail (incomplete within bounded timeout)
- Started at (UTC): 2026-12-27T14:12:39Z

## Metadata

- bfuser revision: `06551c1b56befe37539c1793c94ab9ff31475221` (`task/xfstests-baseline`; source imported into the disposable container with `git archive HEAD`)
- Reference revision: `b5b0f1d681914755582087bfe8b86bf754ff6509`
- Blood version: `0.0.23 (#2104e071, store vintage #ce5d0f30)`
- Target: `linux-arm64`
- CPU mode: `default`
- libc: `Ubuntu GLIBC 2.39-0ubuntu8.14 (2.39)`
- Kernel: `Linux 7.0.14-linuxkit aarch64` (disposable privileged Docker Desktop container `f4a736cf1f8af4e86720c72826636c5e64e9bbac007271cba136bcb2f1650bdb`, image `sha256:7f9a897fcf159cf7d58d1d9d83a72b524adb5083003cdd4ff314453fdb291a1c`, container mounts `[]`; removed after artifacts were copied)
- FUSE ABI ceiling: not captured in this run (package codec ceiling 7.47; prior arm64 container INIT probe recorded 7.45)
- Negotiated ABI: not captured in this run (`examples/simple` does not log INIT)
- Negotiated capabilities: not captured in this run
- Mount mode: `fusermount3` fixture mode (`--auto-unmount` root helper path; helper `fusermount3 3.14.0`; exact mount table was not captured in the xfstests phase artifacts)
- Helper version: `fusermount3 version: 3.14.0`
- Privilege: uid 0, euid 0; `CapEff`/`CapBnd` `000001ffffffffff`; uid_map/gid_map `0 0 4294967295` (initial user namespace)
- `/dev/fuse`: `crw-rw-rw- 1 root root 10, 229`; present, opened, and mounted by the suite; `/proc/filesystems` lists `fuseblk`, `nodev fuse`, `nodev fusectl`
- `/etc/fuse.conf`: default (`user_allow_other` commented out); root `AutoUnmount` path sets the `All` ACL
- Workers: 1 (`examples/simple --async` session-thread async with default single worker)
- Descriptor mode: shared (`clone_fd: false`)
- Connection kind: owned mount through `bfuser.linux.mount_and_serve`
- Backing mode: none (`examples/simple --data-dir` uses its Blood-native JSON snapshot, not the upstream Rust store)
- Suite revisions: fuse-xfstests ref `fleetfs-xfs-v2026.03.20`, commit `2fde5edbff502197ec41d90c4b97dc0d961854f0`; reference runner `fuser:xfstests.sh@b5b0f1d681914755582087bfe8b86bf754ff6509`; pjdfstest `d3beed6f5f15c204a8af3df2f518241931a42e94` also prepared
- Filters and exclusions: main `./check -E /work/scripts/live/xfstests-exclusions.txt` (58 pinned upstream entries); idmapped `./check -g idmapped -e generic/645`; acl `./check -g acl`; no test edits, no added exclusions, Tokio excluded by contract
- Command: fixture `/tmp/xfstests-async-fixture.conf` (`DISPOSABLE_ROOT=/var/tmp/xfstests-async-root`, `MOUNT_COMMAND=/tmp/bfuser-example-simple`, `MOUNT_MODE=fusermount3`); runner `docker exec bfuser-xfstests-06551c1 sh -c 'timeout --signal=TERM --kill-after=30s 900s bash /work/scripts/live/run-xfstests.sh --fixture /tmp/xfstests-async-fixture.conf --suite-dir /code/live-suites/fuse-xfstests --results-dir /tmp/xfstests-async-results --variant async-session-thread'`

## Preparation and prerequisite investigation

- The same disposable container preparation fixed the prior autoconf `AC_DEFINE`/`AC_DEFINE_UNQUOTED` failure: `pkg-config`/`pkg.m4` was missing, leaving `PKG_CHECK_MODULES` unexpanded in `m4/package_liburing.m4`; the stale configure tree from the failed autoconf run was cleaned with `make realclean`. Dependencies were installed only inside the container (no host mounts or host writes); `logs/packages.txt` lists selected package versions and `logs/apt-*.log` holds the install transcripts.
- Local prepare fix in `scripts/live/prepare-suites.sh` checks autotools, libtool/libtoolize, and `pkg-config`/`pkg.m4` before building fuse-xfstests and runs `make realclean && make`. Verified in the container after `make realclean`: the updated script exited 0.
- `blood build bfuser_example_simple.main -o /tmp/bfuser-example-simple` exited 0; `--suid --dev` and `--async --suid --dev` smoke checks passed.
- `fsgqa` and `fsgqa2` users were created inside the disposable container; `xfs_io`, `mkfs.ext4`, `dbench`, `fio`, `gawk`, `xfslibs-dev`, `liburing-dev`, and the other xfstests build dependencies were installed inside the container.

## Results

Documented phase selection is 743 generic tests: 723 main (`781 auto - 58 pinned exclusions`), 7 idmapped, and 13 acl. The runner ran the main phase under a 900 s timeout and exited `124`; idmapped and acl were not reached.

| Phase | Outcome | Observed result | Notes |
| --- | --- | --- | --- |
| main | fail (timeout) | 9 included tests reached: 4 passed, 0 failed, 4 `[not run]`, 1 terminated (`generic/013`); 4 `[expunged]` pinned exclusions logged; 714 included tests not reached | Runner timeout after 900 s while inside `generic/013`; no phase results tree or `.notrun` files were copied because the main phase did not finish and cleanup removed the run tree. Inline not-run reasons remain in `xfstests.log` |
| idmapped | fail (fixture incompatible) | Runner phase not reached. Supplemental direct fixture-contract probe in the same container exited 1 in 0 s before any test: initial test mount failed twice | `examples/simple` exits 2 with `--idmap is not supported: the simple layer does not negotiate idmapped mounts`; 7 idmapped tests not executed; empty phase results directory |
| acl | fail (fixture incompatible) | Runner phase not reached. Supplemental direct fixture-contract probe in the same container exited 1 in 0 s before any test: initial test mount failed twice | `examples/simple` exits 2 with `--posix-acl is not supported: the simple layer does not implement POSIX ACLs`; 13 acl tests not executed; empty phase results directory |
| direct fixture probes | fail (fixture incompatible) | `--idmap` sync and async probes exited 2 without mounting; `--posix-acl` exited 2 without mounting | `logs/probe-idmap.out`, `logs/probe-posix-acl.out`, `logs/probe-async-idmap.out` |

Async main-phase observed test outcomes:

- Passed (4): `generic/001` (244 s), `generic/002` (0 s), `generic/005` (0 s), `generic/010` (15 s).
- Failed (0): none recorded before timeout; `generic/013` was terminated while running at 14:17:01-14:27:39 UTC.
- Terminated by timeout (1): `generic/013`.
- Expunged by pinned upstream exclusions (4 logged before timeout): `generic/003`, `generic/006`, `generic/007`, `generic/011`.
- Not run inline (4): no per-phase `.notrun` files were retained because the timed-out run tree was cleaned; the partial log records:

| Count | Reason (verbatim from partial `xfstests.log`) | Tests |
| ---: | --- | --- |
| 2 | `xfs_io fzero  failed (old kernel/wrong fs?)` | `generic/008`, `009` |
| 1 | `O_TMPFILE is not supported` | `generic/004` |
| 1 | `xfs_io fpunch  failed (old kernel/wrong fs?)` | `generic/012` |

Summary of documented-phase outcomes in this bounded run: 4 passed, 0 failed, 1 terminated by timeout, 4 inline not-run with reasons, and 734 not reached/not executed (714 main after timeout, 7 idmapped, 13 acl). Not-run/unexecuted cases are not passes.

## Remaining blocker

- The current `examples/simple --data-dir` full-snapshot-per-mutation persistence makes the sync/async main phase too slow for a 15-minute bounded async run: `generic/001` took 244 s and `generic/013` did not finish before timeout; only 9 of 723 included main tests were reached. No phase completed and no `.notrun`/`.out.bad` result tree was preserved.
- The sync baseline in the companion record failed `generic/013` with exit status 137/output mismatch, logged a separate global OOM kill of the `fuser` process around 13:54:05 UTC (after the failure line and before the `generic/018` marker; causality not established by the excerpts), and spent more than 11 minutes in `generic/075` (`fsx`) before its 30-minute timeout.
- `--idmap` and `--posix-acl` are rejected by the current fixture (exit 2), so the documented idmapped and ACL phases cannot mount or execute (7 and 13 tests respectively).
- Remaining fixture gaps (missing extended callbacks and permission/shutdown/freeze/sparse/tmpfile/attr/ACL behavior) keep many main tests in `[not run]`. A complete sync/async xfstests baseline remains pending fixture fixes; neither variant is a parity pass.

## Artifacts

- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-xfstests-evidence/async/results/xfstests.log
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-xfstests-evidence/async/results/metadata.txt
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-xfstests-evidence/async/results/xfstests-exclusions.txt
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-xfstests-evidence/async/runner.log
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-xfstests-evidence/async/timeline.log
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-xfstests-evidence/async/xfstests_mount.log
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-xfstests-evidence/logs/fixture-async.conf
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-xfstests-evidence/logs/prepare-updated-final.log
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-xfstests-evidence/logs/packages.txt
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-xfstests-evidence/logs/env-host.log
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-xfstests-evidence/logs/dmesg-oom-context.log
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-xfstests-evidence/logs/xfstests-idmapped-probe.log
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-xfstests-evidence/logs/xfstests_mount-idmapped-probe.log
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-xfstests-evidence/logs/xfstests-acl-probe.log
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-xfstests-evidence/logs/xfstests_mount-acl-probe.log
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-xfstests-evidence/logs/probe-idmap.out
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-xfstests-evidence/logs/probe-posix-acl.out
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-xfstests-evidence/logs/probe-async-idmap.out
