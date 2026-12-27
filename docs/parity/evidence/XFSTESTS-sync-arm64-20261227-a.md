# Run XFSTESTS-sync-arm64-20261227-a

- Run ID: XFSTESTS-sync-arm64-20261227-a
- Lane: XFSTESTS-sync (pinned fuse-xfstests baseline)
- Scope: Pinned `fuse-xfstests` synchronous variant through the current writable `examples/simple --data-dir --auto-unmount` fixture using the documented `run-xfstests.sh` three-phase contract. Actual baseline, including timeout, a failed test with separate OOM evidence, and fixture incompatibility; pending compatibility and not a parity pass. No matrix cell marked pass.
- Outcome: fail (incomplete within bounded timeout)
- Started at (UTC): 2026-12-27T13:41:49Z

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
- Workers: 1 (`examples/simple` default)
- Descriptor mode: shared (`clone_fd: false`)
- Connection kind: owned mount through `bfuser.linux.mount_and_serve`
- Backing mode: none (`examples/simple --data-dir` uses its Blood-native JSON snapshot, not the upstream Rust store)
- Suite revisions: fuse-xfstests ref `fleetfs-xfs-v2026.03.20`, commit `2fde5edbff502197ec41d90c4b97dc0d961854f0`; reference runner `fuser:xfstests.sh@b5b0f1d681914755582087bfe8b86bf754ff6509`; pjdfstest `d3beed6f5f15c204a8af3df2f518241931a42e94` also prepared
- Filters and exclusions: main `./check -E /work/scripts/live/xfstests-exclusions.txt` (58 pinned upstream entries); idmapped `./check -g idmapped -e generic/645`; acl `./check -g acl`; no test edits, no added exclusions, Tokio excluded by contract
- Command: fixture `/tmp/xfstests-sync-fixture.conf` (`DISPOSABLE_ROOT=/var/tmp/xfstests-sync-root`, `MOUNT_COMMAND=/tmp/bfuser-example-simple`, `MOUNT_MODE=fusermount3`); runner `docker exec bfuser-xfstests-06551c1 sh -c 'timeout --signal=TERM --kill-after=30s 1800s bash /work/scripts/live/run-xfstests.sh --fixture /tmp/xfstests-sync-fixture.conf --suite-dir /code/live-suites/fuse-xfstests --results-dir /tmp/xfstests-sync-results --variant sync'`

## Preparation and prerequisite investigation

- Prior `prepare-suites.sh` failure reproduced with minimal dependencies: `libtoolize` was initially missing; after installing libtool, autoconf 2.71 reported `possibly undefined macro: AC_DEFINE` / `AC_DEFINE_UNQUOTED`. The unexpanded construct was `PKG_CHECK_MODULES` in `m4/package_liburing.m4`: `pkg-config`/`pkg.m4` was absent, so `configure.ac` left the `AC_DEFINE` arguments literal. A stale `configure` from that failed autoconf run also had to be regenerated with `make realclean`.
- Build dependencies were installed inside the disposable container only (no host filesystem writes or host mounts). Required Ubuntu 24.04 packages included `build-essential autoconf automake bc libtool libtool-bin pkg-config xfslibs-dev uuid-dev libacl1-dev libaio-dev libgdbm-dev liburing-dev xfsprogs e2fsprogs quota attr dbench fio gawk keyutils libbtrfsutil-dev libbtrfs-dev` (selected package versions in `logs/packages.txt`; full install transcripts in `logs/apt-*.log`). `fsgqa` and `fsgqa2` users were created inside the container for xfstests.
- Local prepare fix in `scripts/live/prepare-suites.sh`: checks required autotools, libtool/libtoolize, and `pkg-config` plus `pkg.m4` before building fuse-xfstests, and runs `make realclean && make` so a stale incomplete configure tree is regenerated. Verified in the container: after `make realclean` with all dependencies installed, the updated script exited 0 (`prepare_updated2_status=0`).
- `blood build bfuser_example_simple.main -o /tmp/bfuser-example-simple` exited 0. Smoke checks passed for `--suid --dev` and `--async --suid --dev`.
- The large `libbtrfsutil-dev`-enabled xfstests build also requires `libbtrfs-dev` (`/usr/include/btrfs/ioctl.h`) for its generated btrfs test; this was diagnosed after installing the optional btrfs util headers.

## Results

Documented phase selection is 743 generic tests: 723 main (`781 auto - 58 pinned exclusions`), 7 idmapped (`-g idmapped -e generic/645`), and 13 acl. The runner ran the main phase under a 1800 s timeout and exited `124`; idmapped and acl were not reached.

| Phase | Outcome | Observed result | Notes |
| --- | --- | --- | --- |
| main | fail (timeout) | 66 included tests reached: 11 passed, 1 failed, 53 `[not run]`, 1 terminated (`generic/075`); 8 `[expunged]` pinned exclusions logged; 657 included tests not reached | Runner timeout after 1800 s in `generic/075` (`fsx`); no phase results tree or `.notrun` files were copied because the main phase did not finish and cleanup removed the run tree. Inline not-run reasons remain in `xfstests.log` |
| idmapped | fail (fixture incompatible) | Runner phase not reached. Supplemental direct fixture-contract phase probe exited 1 in 0 s before any test: initial test mount failed twice | Mount log shows `examples/simple` error `--idmap is not supported: the simple layer does not negotiate idmapped mounts`; direct probe records exit 2; 7 idmapped tests not executed; empty phase results directory |
| acl | fail (fixture incompatible) | Runner phase not reached. Supplemental direct fixture-contract phase probe exited 1 in 0 s before any test: initial test mount failed twice | Mount log shows `examples/simple` error `--posix-acl is not supported: the simple layer does not implement POSIX ACLs`; direct probe records exit 2; 13 acl tests not executed; empty phase results directory |
| direct fixture probes | fail (fixture incompatible) | `--idmap` and `--posix-acl` invocations both exited 2 without mounting | `logs/probe-idmap.out`, `logs/probe-posix-acl.out`, `logs/probe-async-idmap.out` |

Sync main-phase observed test outcomes:

- Passed (11): `generic/001` (317 s), `generic/002` (0 s), `generic/005` (1 s), `generic/010` (14 s), `generic/023` (120 s), `generic/024` (100 s), `generic/028` (5 s), `generic/029` (1 s), `generic/030` (50 s), `generic/035` (4 s), `generic/036` (20 s).
- Failed (1): `generic/013` with exit status 137 and output mismatch (`fsstress.3` section missing), logged at 13:53:49 UTC. Separately, container dmesg records a global OOM kill of the `fuser` process (PID 27447, `task_memcg` for this container, total-vm 17,431,516 kB, anon-rss 528,256 kB) at dmesg timestamp 550699, about 3 s before the `generic/018` marker at 13:54:08 UTC. The saved excerpts do not establish that this OOM kill caused `generic/013`'s failure; both are recorded as environment-limited baseline events, not passes.
- Terminated by timeout (1): `generic/075` (`fsx`) started at 13:59:55 UTC and did not finish before 14:11:49 UTC; the suite had reached its bounded timeout while inside this test.
- Expunged by pinned upstream exclusions (8 logged before timeout): `generic/003`, `generic/006`, `generic/007`, `generic/011`, `generic/062`, `generic/069`, `generic/070`, `generic/074`.
- Not run inline (53): no per-phase `.notrun` files were retained because the timed-out run tree was cleaned; the partial log records these reasons and tests:

| Count | Reason (verbatim from partial `xfstests.log`) | Tests |
| ---: | --- | --- |
| 13 | `fuse.fuser does not support shutdown` | `generic/042`, `043`, `044`, `045`, `046`, `047`, `048`, `049`, `050`, `051`, `052`, `054`, `055` |
| 11 | `require /var/tmp/xfstests-sync-root/run.4yb1px/main/scratchdev to be valid block disk` | `generic/034`, `039`, `040`, `041`, `056`, `057`, `059`, `065`, `066`, `067`, `073` |
| 8 | `xfs_io fpunch  failed (old kernel/wrong fs?)` | `generic/012`, `016`, `021`, `022`, `058`, `060`, `061`, `063` |
| 3 | `xfs_io fzero  failed (old kernel/wrong fs?)` | `generic/008`, `009`, `033` |
| 2 | `ACLs not supported by this filesystem type: fuse.fuser` | `generic/026`, `053` |
| 2 | `Filesystem fuse.fuser not supported in _scratch_mkfs_sized` | `generic/015`, `027` |
| 2 | `attr namespace user not supported by this filesystem type: fuse.fuser` | `generic/020`, `037` |
| 2 | `xfs_io falloc  failed (old kernel/wrong fs?)` | `generic/032`, `038` |
| 2 | `xfs_io fcollapse  failed (old kernel/wrong fs?)` | `generic/031`, `072` |
| 2 | `xfs_io fiemap  failed (old kernel/wrong fs?)` | `generic/017`, `064` |
| 1 | `O_TMPFILE is not supported` | `generic/004` |
| 1 | `Sparse files are not supported or do not work as expected` | `generic/014` |
| 1 | `defragmentation not supported for fstype "fuse.fuser"` | `generic/018` |
| 1 | `fuse.fuser does not support freezing` | `generic/068` |
| 1 | `kernel doesn't support renameat2 syscall` | `generic/025` |
| 1 | `xfs_io falloc -k failed (old kernel/wrong fs?)` | `generic/071` |

Summary of documented-phase outcomes in this bounded run: 11 passed, 1 failed (`generic/013` exit 137/output mismatch, with a separate later OOM kill logged), 1 terminated by timeout, 53 inline not-run with reasons, and 677 not reached/not executed (657 main after timeout, 7 idmapped, 13 acl). Not-run/unexecuted cases are not passes.

## Remaining blocker

- The current `examples/simple --data-dir` fixture persists a full JSON snapshot per mutation, causing extreme slowness on heavier generic tests (`generic/001` 317 s, `generic/075` > 11 min without completing). The 30-minute bounded main run reached only 66 of 723 included tests; no phase completed and no `.notrun`/`.out.bad` result tree was preserved by the timed-out runner.
- `generic/013` failed with exit status 137 and output mismatch; container dmesg additionally records a global OOM kill of the `fuser` process around 13:54:05 UTC (after the `generic/013` failure line and before the `generic/018` marker). Whether that OOM caused the test failure is not established by the saved excerpts; both are baseline environment events.
- `--idmap` and `--posix-acl` are explicitly rejected by `examples/simple` (exit 2), so the documented idmapped and ACL phases cannot mount or execute (7 and 13 tests respectively).
- Many main tests report fixture-side gaps (no shutdown/freeze, no block-disk tests, missing xfs_io falloc/fpunch/fcollapse/fiemap/fzero commands, no attr namespace, no ACLs, no sparse/tmpfile/renameat2 support). A full sync baseline and the async variant remain pending fixture compatibility and runtime fixes; neither is a parity pass.

## Artifacts

- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-xfstests-evidence/sync/results/xfstests.log
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-xfstests-evidence/sync/results/metadata.txt
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-xfstests-evidence/sync/results/xfstests-exclusions.txt
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-xfstests-evidence/sync/runner.log
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-xfstests-evidence/sync/timeline.log
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-xfstests-evidence/sync/xfstests_mount.log
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-xfstests-evidence/logs/fixture-sync.conf
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-xfstests-evidence/logs/prepare-min-repro.log
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-xfstests-evidence/logs/prepare-full.log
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
