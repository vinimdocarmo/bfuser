# Run XFSTESTS-async-arm64-20261227-b

- Run ID: XFSTESTS-async-arm64-20261227-b
- Lane: XFSTESTS-async (fuse-xfstests baseline)
- Scope: Pinned `fuse-xfstests` session-thread `--async` variant through `examples/simple --async --data-dir --auto-unmount` at `b461302` with the bounded write log (`fc4d2b5`) and signal-preserving runner (`15c74ca`), using the documented three-phase `run-xfstests.sh` contract. Actual baseline, including timeout, fixture lock/permission failures, OOM-kill cascade, and unsupported idmapped/ACL mounts; not a parity pass and no matrix cell marked pass.
- Outcome: fail (main phase interrupted by bounded timeout; idmapped/ACL not reached)
- Started at (UTC): 2026-12-27T15:29:44Z (timeline `start` marker 15:29:43Z)

## Metadata

- bfuser revision: `b461302264850e5405898c2c1208730d2057ad6b` (`task/xfstests-baseline`; source imported into the disposable container with `git archive b461302`)
- Reference revision: `b5b0f1d681914755582087bfe8b86bf754ff6509`
- Blood version: `0.0.23 (#2104e071, store vintage #ce5d0f30)`
- Target: `linux-arm64`
- CPU mode: `default`
- libc: `Ubuntu GLIBC 2.39-0ubuntu8.14 (2.39)`
- Kernel: `Linux 7.0.14-linuxkit aarch64` (disposable privileged Docker Desktop container `e81b96a4238d3ff764efc9dd7a73ea9e9115fce8c3e51e2c0411c09ab246cf91`, image `sha256:7f9a897fcf159cf7d58d1d9d83a72b524adb5083003cdd4ff314453fdb291a1c`, container mounts `[]`; removed after artifacts were copied)
- FUSE ABI ceiling: not captured in this run (package codec ceiling 7.47; prior arm64 container INIT probe recorded 7.45)
- Negotiated ABI: not captured in this run (`examples/simple` does not log INIT)
- Negotiated capabilities: not captured in this run
- Mount mode: `fusermount3` fixture mode (`--auto-unmount` root helper path; helper `fusermount3 3.14.0`)
- Helper version: `fusermount3 version: 3.14.0`
- Privilege: uid 0, euid 0; `CapEff`/`CapBnd` `000001ffffffffff`; uid_map/gid_map `0 0 4294967295` (initial user namespace)
- `/dev/fuse`: `crw-rw-rw- 1 root root 10, 229`; opened and mounted by the runner; `/proc/filesystems` lists `fuseblk`, `nodev fuse`, `nodev fusectl`
- `/etc/fuse.conf`: default (`user_allow_other` commented out); root `AutoUnmount` path sets the `All` ACL
- Workers: 1 (`examples/simple --async` session-thread async with default single worker)
- Descriptor mode: shared (`clone_fd: false`)
- Connection kind: owned mount through `bfuser.linux.mount_and_serve`
- Backing mode: none (`examples/simple --data-dir` uses its Blood-native base snapshot plus append-only mutation log, not the upstream Rust store)
- Suite revisions: fuse-xfstests ref `fleetfs-xfs-v2026.03.20`, commit `2fde5edbff502197ec41d90c4b97dc0d961854f0`; reference runner `fuser:xfstests.sh@b5b0f1d681914755582087bfe8b86bf754ff6509`
- Filters and exclusions: main `./check -E /work/scripts/live/xfstests-exclusions.txt` (58 pinned upstream entries); idmapped `./check -g idmapped -e generic/645`; acl `./check -g acl`; no test edits, no added exclusions, Tokio excluded by contract
- Command: fixture `/tmp/xfstests-async-fixture.conf` (`DISPOSABLE_ROOT=/var/tmp/xfstests-async-root`, `MOUNT_COMMAND=/tmp/bfuser-example-simple`, `MOUNT_MODE=fusermount3`); runner `docker exec bfuser-xfstests-b461302 bash -c 'timeout --signal=TERM --kill-after=120s 1200s bash /work/scripts/live/run-xfstests.sh --fixture /tmp/xfstests-async-fixture.conf --suite-dir /code/live-suites/fuse-xfstests --results-dir /tmp/xfstests-async-results --variant async-session-thread'`

## Preparation and environment

- `prepare-suites.sh --cache /code/live-suites --suite xfstests` exited 0 inside the container with the pinned clean checkout `2fde5edbff502197ec41d90c4b97dc0d961854f0`; dependencies were installed inside the container only (no host mounts or host writes). Selected package versions are in `logs/env-host.log`; install transcript is in `logs/apt-install.log`.
- `fsgqa` and `fsgqa2` users were created inside the container; no X services were needed.
- `blood build bfuser_example_simple.main -o /tmp/bfuser-example-simple` exited 0 (binary sha256 `b8c37c57a8fef9f8a6c5f9f9c1a3ee4fac6ef96ffc3be1cae2611ac0ae6cb709`). Smoke checks passed for `--suid --dev` and `--async --suid --dev`.

## Results

The documented selection is 743 generic tests: 723 main (`781 auto - 58 pinned exclusions`), 7 idmapped, and 13 acl. The runner ran `main` under an external 1200 s timeout with 120 s kill-after; the main phase was interrupted by `TERM` and cleaned up, and idmapped/acl were not reached.

| Phase | Outcome | Observed result | Notes |
| --- | --- | --- | --- |
| main | fail (interrupted by bounded timeout) | `Interrupted!`; `Ran: 326`, `Not run: 202`, `Failures: 80`, `Failed 80 of 326 tests`; partial log has 43 passed, 80 failed, 202 not run, 25 expunged, and `generic/355` started without result | The signal-preserving runner preserved the partial results tree (16 MB, 667 files, including `terminated.txt` and metadata), and cleaned the disposable run tree; outer `timeout` returned 124, runner recorded `exit_status=143` and `phase_completed=no` |
| idmapped | fail (fixture incompatible; not reached by runner) | 7 idmapped tests not executed; direct fixture probe `--idmap` exited 2 without mounting (async also exited 2) | `examples/simple`: `--idmap is not supported: the simple layer does not negotiate idmapped mounts` |
| acl | fail (fixture incompatible; not reached by runner) | 13 acl tests not executed; direct fixture probe `--posix-acl` exited 2 without mounting | `examples/simple`: `--posix-acl is not supported: the simple layer does not implement POSIX ACLs` |

Main-phase per-test summary (full logs and list in artifacts):

- Passed (43): `generic/001` (2 s), `002` (1 s), `005` (0 s), `010` (0 s), `013` (8 s), `023` (0 s), `024` (1 s), `028` (5 s), `029` (0 s), `035` (0 s), `036` (10 s), `075` (1 s), `080` (2 s), `084` (6 s), `087` (0 s), `088` (0 s), `091` (2 s), `095` (1 s), `098` (0 s), `100` (7 s), `112` (1 s), `113` (10 s), `123` (0 s), `124` (1 s), `128` (0 s), `131` (1 s), `132` (10 s), `133` (57 s), `141` (0 s), `169` (0 s), `198` (1 s), `207` (0 s), `209` (31 s), `210` (0 s), `212` (0 s), `215` (2 s), `221` (1 s), `236` (1 s), `241` (72 s), `245` (0 s), `246` (0 s), `247` (28 s), `257` (1 s). The bounded write log removed the previous full-snapshot slowness (`generic/001` 2 s, `generic/013` 8 s, `generic/075` 1 s).
- Failed (80):
  - Fixture store lock/mount race (17): `generic/030`, `135`, `192`, `193`, `248`, `249`, `250`, `251`, `258`, `259`, `260`, `261`, `262`, `263`, `264`, `265`, `266`. `xfstests_mount.log` contains 28 `persistent simple store is already locked` messages (2 scratchdev + 26 testdev); failures show cycle/remount `Mounting Fuser ... FAILED` and missing test files/permission errors. `generic/030` fails the same scratch cycle-mount path as sync.
  - Fixture permission semantics (2): `generic/125` (`src/ftrunc` as `fsgqa` got `open failed: Permission denied`; `trunc` itself printed `Passed`) and `generic/126` (`fs_perms` output mismatch with expected ALLOW/deny outcomes).
  - OOM/dmesg cascade after `generic/285` (61): `generic/285` through `generic/354` (all 61 failed tests) report `_check_dmesg: something found in dmesg`; their `*.dmesg` captures record repeated fuser OOM kills with `task_memcg` for this container (for example `generic/285`: PID 5626, total-vm 25,769,160 kB, anon-rss 5,107,860 kB; `generic/286`: PID 13225, anon-rss 5,326,088 kB). The first async OOM occurs at `generic/285`; after that, each test's mount/fixture process is killed and `_check_dmesg` fails the test.
- Expunged upstream exclusions logged (25): `generic/003`, `006`, `007`, `011`, `062`, `069`, `070`, `074`, `086`, `089`, `099`, `103`, `105`, `109`, `117`, `120`, `127`, `130`, `208`, `294`, `306`, `310`, `319`, `323`, `339`.
- Partial/incomplete test: `generic/355` was started when `TERM` arrived and has no result line.
- Not reached: 397 of the 723 included main tests were not started before the timeout; all 7 idmapped and 13 acl tests were not reached by the runner.
- Not-run reasons (202 tests; full `.notrun` files and result tree were preserved):

| Count | Reason (verbatim from `xfstests.log`/`.notrun`) |
| ---: | --- |
| 55 | `Reflink not supported by scratch filesystem type: fuse.fuser` |
| 31 | `Reflink not supported by test filesystem type: fuse.fuser` |
| 20 | `require /var/tmp/xfstests-async-root/run.3AEFVS/main/scratchdev to be valid block disk` |
| 13 | `fuse.fuser does not support shutdown` |
| 11 | `xfs_io fpunch  failed (old kernel/wrong fs?)` |
| 11 | `Filesystem fuse.fuser not supported in _scratch_mkfs_sized` |
| 11 | `disk quotas not supported by this filesystem type: fuse.fuser` |
| 7 | `xfs_io falloc  failed (old kernel/wrong fs?)` |
| 5 | `Sparse files are not supported or do not work as expected` |
| 5 | `Dedupe not supported by test filesystem type: fuse.fuser` |
| 4 | `xfs_io fzero  failed (old kernel/wrong fs?)` |
| 4 | `xfs_io fiemap  failed (old kernel/wrong fs?)` |
| 4 | `attr namespace user not supported by this filesystem type: fuse.fuser` |
| 3 | `ACLs not supported by this filesystem type: fuse.fuser` |
| 2 | `kernel doesn't support renameat2 syscall` |
| 2 | `xfs_io fcollapse  failed (old kernel/wrong fs?)` |
| 2 | `xfs_io falloc -k failed (old kernel/wrong fs?)` |
| 2 | `file system doesn't support chattr +i` |
| 2 | `Dedupe not supported by scratch filesystem type: fuse.fuser` |
| 1 | `O_TMPFILE is not supported` |
| 1 | `defragmentation not supported for fstype "fuse.fuser"` |
| 1 | `fuse.fuser does not support freezing` |
| 1 | `require /var/tmp/xfstests-async-root/run.3AEFVS/main/scratchdev to be local device` |
| 1 | `file system doesn't support chattr +ia` |
| 1 | `attr namespace security not supported by this filesystem type: fuse.fuser` |
| 1 | `fuse.fuser does not support mknod/mkfifo` |
| 1 | `file system doesn't support chattr +A` |

Terminated metadata written by the signal-preserving runner:

```text
phase=main
signal=TERM
exit_status=143
phase_completed=no
phase_status=terminated
phase_results_copied=yes
mount_log_copied=yes
phase_log=/tmp/xfstests-async-results/xfstests.log
```

`metadata.txt` appends `terminated=yes`, `terminated_phase=main`, `terminated_signal=TERM`, `terminated_exit_status=143`; `exit_status` is `143` (not a pass).

## Remaining blockers

- Persistent store lock race on rapid unmount/remount: 28 `persistent simple store is already locked` mount-log messages (2 scratchdev + 26 testdev) break cycle/remount paths such as `generic/030`, `135`, `192`/`193`, and `248`-`251`/`258`-`266`.
- Fixture permission mismatches: `generic/125` `ftrunc` EACCES and `generic/126` `fs_perms` output mismatch.
- OOM: from `generic/285` onward, the fixture process is OOM-killed repeatedly (61 captured fuser OOM kills, anon-rss typically ~4.5-5.3 GB with a minimum of ~3.7 GB at `generic/352`, `task_memcg` for this container on the shared host), triggering `_check_dmesg` failures and mount-retry lock failures.
- Fixture still rejects `--idmap` and `--posix-acl` (exit 2), so the idmapped and ACL phases cannot mount or execute.
- The main phase did not complete within 20 minutes; 397 included main tests were not reached and all idmapped/ACL tests were not executed. This is a baseline failure, not a parity pass.

## Artifacts

- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-xfstests-b461302-evidence/async/results-tree/xfstests.log
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-xfstests-b461302-evidence/async/results-tree/terminated.txt
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-xfstests-b461302-evidence/async/results-tree/metadata.txt
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-xfstests-b461302-evidence/async/results-tree/exit_status
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-xfstests-b461302-evidence/async/results-tree/results-main/check.time
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-xfstests-b461302-evidence/async/results-tree/results-main/check.log
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-xfstests-b461302-evidence/async/results-tree/results-main/generic/
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-xfstests-b461302-evidence/async/results-tree/xfstests_mount.log
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-xfstests-b461302-evidence/async/runner.log
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-xfstests-b461302-evidence/async/timeline.log
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-xfstests-b461302-evidence/logs/async-summary.txt
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-xfstests-b461302-evidence/logs/async-285-oom.dmesg
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-xfstests-b461302-evidence/logs/dmesg-async-full.log
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-xfstests-b461302-evidence/logs/prepare-suites.log
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-xfstests-b461302-evidence/logs/simple-build.log
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-xfstests-b461302-evidence/logs/smoke-sync.log
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-xfstests-b461302-evidence/logs/smoke-async.log
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-xfstests-b461302-evidence/logs/env-host.log
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-xfstests-b461302-evidence/logs/apt-install.log
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-xfstests-b461302-evidence/logs/probe-idmap.out
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-xfstests-b461302-evidence/logs/probe-posix-acl.out
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-xfstests-b461302-evidence/logs/probe-async-idmap.out
