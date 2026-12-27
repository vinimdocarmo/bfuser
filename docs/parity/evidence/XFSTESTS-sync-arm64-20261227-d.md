# Run XFSTESTS-sync-arm64-20261227-d

- Run ID: XFSTESTS-sync-arm64-20261227-d
- Lane: XFSTESTS-sync (fuse-xfstests final baseline)
- Scope: Pinned `fuse-xfstests` synchronous variant through the disk-backed `examples/simple --data-dir --auto-unmount` fixture at integration commit `e589b4d` (code fixes `8c11a5d`), using the documented three-phase `run-xfstests.sh` contract in a fresh disposable privileged Linux arm64 container with no host mounts and all dependencies inside the container. Actual full baseline, not a parity pass: environment-limited linuxkit failures remain (`generic/633`, `644`, `689`) and real fixture failures remain at this commit (`generic/697` main/idmapped, `generic/696` idmapped); all other executed tests pass. Not an all-746 pass and not Linux x86-64 xfstests evidence.
- Outcome: fail (environment-limited `generic/633`/`644`/`689` plus remaining fixture failures `generic/696`/`697`; not a parity pass)
- Started at (UTC): 2026-12-27T18:15:18Z
- Historical status: superseded by code commit `bd0eb9f` (integration `775654b`). The `generic/696`/`697` fixture failures recorded below for `e589b4d` were fixed/root-caused; see [XFSTESTS-sync-arm64-20261227-e](XFSTESTS-sync-arm64-20261227-e.md). This historical record is preserved unchanged apart from this note; linuxkit environment limitations `generic/633`/`644`/`689` remain.

## Metadata

- bfuser revision: `e589b4d337fcb5ad6ff20893266cac591d519b58` (`task/xfstests-baseline`; fixes in `8c11a5dbe35b46035e5177c4199eb036db09f193`; source imported into the fresh container with `git archive e589b4d`)
- Reference revision: `b5b0f1d681914755582087bfe8b86bf754ff6509`
- Blood version: `0.0.23 (#2104e071, store vintage #ce5d0f30)`
- Target: `linux-arm64`
- CPU mode: `default`
- libc: `Ubuntu GLIBC 2.39-0ubuntu8.14 (2.39)`
- Kernel: `Linux 7.0.14-linuxkit aarch64` (`PLATFORM` hostname `f3f1fd066c41`; disposable privileged Docker Desktop container `f3f1fd066c41bc61ff40c9bb3e15ab17eb8970a35d2298c133730a0ed025eb56`, image `sha256:7f9a897fcf159cf7d58d1d9d83a72b524adb5083003cdd4ff314453fdb291a1c`, container mounts `[]`; removed after artifacts were copied)
- FUSE ABI ceiling: not captured in this run (package codec ceiling 7.47; prior arm64 container INIT probe recorded 7.45)
- Negotiated ABI: not captured in this run (`examples/simple` does not log INIT)
- Negotiated capabilities: not captured in this run
- Mount mode: `fusermount3` fixture mode (`--auto-unmount` root helper path; helper `fusermount3 3.14.0`); `fuser_default_suid=omitted-linuxkit` because linuxkit's FUSE `security.capability` getxattr returns `EINVAL` (runner wrapper omits the upstream default `--suid` on linuxkit only)
- Helper version: `fusermount3 version: 3.14.0`
- Privilege: uid 0, euid 0; `CapEff`/`CapBnd` `000001ffffffffff`; uid_map/gid_map `0 0 4294967295` (initial user namespace)
- `/dev/fuse`: `crw-rw-rw- 1 root root 10, 229`; opened and mounted by the runner; `/proc/filesystems` lists `fuseblk`, `nodev fuse`, `nodev fusectl`
- `/etc/fuse.conf`: default (`user_allow_other` commented out); root `AutoUnmount` path sets the `All` ACL
- Workers: 1 (`examples/simple` default)
- Descriptor mode: shared (`clone_fd: false`)
- Connection kind: owned mount through `bfuser.linux.mount_and_serve`
- Backing mode: disk-backed Blood-native content store (`examples/simple --data-dir`; base snapshot `simple-state.json` plus mutation log; content files on disk)
- Suite revisions: fuse-xfstests ref `fleetfs-xfs-v2026.03.20`, commit `2fde5edbff502197ec41d90c4b97dc0d961854f0`; reference runner `fuser:xfstests.sh@b5b0f1d681914755582087bfe8b86bf754ff6509`
- Filters and exclusions: main `./check -E /work/scripts/live/xfstests-exclusions.txt` (58 pinned upstream entries); idmapped `./check -g idmapped -e generic/645`; acl `./check -g acl`; no test edits, no added exclusions, Tokio excluded by contract. Observed selection: 723 included main tests (781 auto minus 58 pinned exclusions) plus 8 idmapped tests (9 group entries, `generic/645` excluded) plus 15 ACL tests = 746 tests (earlier baseline records labeled this 743 with 7 idmapped and 13 ACL; actual phase logs show 8 and 15).
- Command: fixture `/tmp/xfstests-sync-fixture.conf` (`DISPOSABLE_ROOT=/var/tmp/xfstests-sync-root`, `MOUNT_COMMAND=/tmp/bfuser-example-simple`, `MOUNT_MODE=fusermount3`); runner `docker exec bfuser-xfstests-e589b4d bash -c 'timeout --signal=TERM --kill-after=180s 1800s bash /work/scripts/live/run-xfstests.sh --fixture /tmp/xfstests-sync-fixture.conf --suite-dir /code/live-suites/fuse-xfstests --results-dir /tmp/xfstests-sync-results --variant sync'`
- Provenance note: imported fix-agent sync logs in `/private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-xfstests-fixes-evidence/` showed only `generic/633` in main and `633`/`644`/`689` in idmapped (with `generic/696`/`697` passing) and lacked the full results tree and `bfuser_revision`; a fresh sync rerun on `e589b4d` in the same fresh container as async reproduced the `generic/696`/`697` failures, so this record uses the fresh rerun.

## Preparation and environment

- `prepare-suites.sh --cache /code/live-suites --suite xfstests` exited 0 inside the container with the pinned clean checkout `2fde5edbff502197ec41d90c4b97dc0d961854f0`; dependencies were installed inside the container only (no host mounts or host writes). Selected package versions are in `logs/env-host.log`; install transcript is in `logs/apt-install.log`.
- `fsgqa` (uid 1002) and `fsgqa2` (uid 1003) users were created inside the container; no X services were needed.
- `blood build bfuser_example_simple.main -o /tmp/bfuser-example-simple` exited 0 (binary sha256 `c094ef48d174509848e852ded2481e2c1b21d8868976b38ec15cef14c9a58f42`). Smoke checks passed for `--suid --dev`, `--async --suid --dev`, and `--suid --dev --idmap --posix-acl`; all printed `simple smoke passed`.
- Container limits after this run: `memory.max` = `max` (host `MemTotal: 16353280 kB`), `memory.peak` = 2,110,758,912 bytes (~2.11 GB, container cumulative peak after both runs), `memory.events` `oom 0`, `oom_kill 0`; no OOM-kill or fuser-kill lines appeared in container dmesg during the 18:00:51Z-18:27:02Z run windows.

## Results

The documented three-phase runner completed normally within the 1800 s bound in 704 s (`timeout_rc=1`, runner `exit_status=1`, no timeout and no termination metadata). The lock-retry and disk-backed fixes removed the prior mount-lock and OOM failures: all three phase mount logs are empty (0 lines), no `*.dmesg` files were produced in the result tree, and no OOM was observed. The main phase finished at 18:26:56 UTC 2026, idmapped at 18:26:58 UTC 2026, and ACL at 18:27:02 UTC 2026.

| Phase | Outcome | Observed result | Notes |
| --- | --- | --- | --- |
| main | fail | `Ran: 723`, `Not run: 563`, `Failures: 2`, `Failed 2 of 723 tests`; 158 passed, 2 failed, 563 not run, 58 expunged (the 58 pinned exclusions) | `generic/633` environment-limited linuxkit fscaps; `generic/697` real fixture ACL/setgid failure |
| idmapped | fail | `Ran: 8`, `Not run: 1`, `Failures: 5`, `Failed 5 of 8 tests`; 2 passed (`generic/656`, `generic/698`), 5 failed, 1 not run (`generic/699`), 1 expunged (`generic/645` by `-e`) | Failures: `generic/633`, `644`, `689` (environment-limited) and `generic/696`, `697` (real fixture failures) |
| acl | pass (12 executed pass, 0 fail, 3 not run; xfstests reports `Passed all 15 tests`) | `Ran: 15`, `Not run: 3`, `Failures: 0`, `Passed all 15 tests`; 12 passed, 0 failed, 3 not run, 0 expunged | Passed: `generic/053`, `099`, `105`, `237`, `307`, `318`, `319`, `375`, `389`, `444`, `529`, `697`; not run: `generic/026`, `077`, `449` |

Main-phase per-test summary (full logs and list in artifacts):

- Passed (158; durations in `logs/sync-passed.txt`): `generic/001` (3 s), `generic/002` (0 s), `generic/004` (0 s), `generic/005` (0 s), `generic/008` (0 s), `generic/010` (0 s), `generic/013` (5 s), `generic/020` (0 s), `generic/023` (1 s), `generic/024` (0 s), `generic/028` (5 s), `generic/029` (1 s), `generic/030` (0 s), `generic/033` (0 s), `generic/035` (0 s), `generic/036` (10 s), `generic/037` (2 s), `generic/053` (0 s), `generic/071` (0 s), `generic/075` (5 s), `generic/080` (2 s), `generic/084` (5 s), `generic/087` (0 s), `generic/088` (0 s), `generic/091` (6 s), `generic/095` (0 s), `generic/097` (0 s), `generic/098` (0 s), `generic/100` (10 s), `generic/112` (6 s), `generic/113` (3 s), `generic/123` (0 s), `generic/124` (1 s), `generic/125` (61 s), `generic/126` (0 s), `generic/128` (0 s), `generic/131` (1 s), `generic/132` (10 s), `generic/133` (11 s), `generic/135` (0 s), `generic/141` (1 s), `generic/169` (1 s), `generic/184` (0 s), `generic/192` (5 s), `generic/193` (0 s), `generic/198` (0 s), `generic/207` (1 s), `generic/209` (31 s), `generic/210` (0 s), `generic/212` (0 s), `generic/214` (0 s), `generic/215` (3 s), `generic/221` (1 s), `generic/236` (1 s), `generic/237` (0 s), `generic/241` (72 s), `generic/245` (0 s), `generic/246` (0 s), `generic/247` (5 s), `generic/248` (0 s), `generic/249` (0 s), `generic/257` (0 s), `generic/258` (0 s), `generic/263` (4 s), `generic/285` (0 s), `generic/286` (4 s), `generic/307` (2 s), `generic/308` (0 s), `generic/309` (1 s), `generic/313` (4 s), `generic/314` (0 s), `generic/317` (0 s), `generic/318` (0 s), `generic/337` (0 s), `generic/340` (3 s), `generic/344` (12 s), `generic/345` (4 s), `generic/346` (12 s), `generic/354` (3 s), `generic/355` (0 s), `generic/360` (0 s), `generic/362` (0 s), `generic/363` (18 s), `generic/364` (10 s), `generic/366` (13 s), `generic/377` (0 s), `generic/378` (1 s), `generic/393` (0 s), `generic/401` (0 s), `generic/403` (0 s), `generic/412` (0 s), `generic/420` (0 s), `generic/422` (0 s), `generic/423` (1 s), `generic/428` (0 s), `generic/430` (0 s), `generic/431` (0 s), `generic/432` (0 s), `generic/433` (0 s), `generic/434` (1 s), `generic/436` (0 s), `generic/437` (1 s), `generic/439` (0 s), `generic/443` (0 s), `generic/445` (0 s), `generic/446` (4 s), `generic/448` (0 s), `generic/451` (30 s), `generic/464` (52 s), `generic/465` (1 s), `generic/469` (0 s), `generic/478` (13 s), `generic/486` (0 s), `generic/490` (0 s), `generic/523` (0 s), `generic/524` (8 s), `generic/528` (0 s), `generic/529` (0 s), `generic/532` (0 s), `generic/533` (0 s), `generic/539` (0 s), `generic/565` (0 s), `generic/567` (0 s), `generic/568` (0 s), `generic/571` (7 s), `generic/586` (3 s), `generic/591` (0 s), `generic/604` (1 s), `generic/609` (0 s), `generic/610` (5 s), `generic/611` (0 s), `generic/615` (9 s), `generic/616` (19 s), `generic/617` (4 s), `generic/618` (1 s), `generic/632` (2 s), `generic/634` (1 s), `generic/637` (0 s), `generic/638` (0 s), `generic/639` (0 s), `generic/647` (0 s), `generic/678` (0 s), `generic/680` (0 s), `generic/683` (1 s), `generic/684` (0 s), `generic/685` (0 s), `generic/696` (1 s), `generic/706` (1 s), `generic/708` (0 s), `generic/728` (4 s), `generic/729` (0 s), `generic/748` (19 s), `generic/749` (1 s), `generic/754` (0 s), `generic/755` (2 s), `generic/758` (0 s), `generic/761` (16 s), `generic/763` (0 s).
- Failed (2):
  - `generic/633` (environment-limited): main and idmapped fscaps test; see exact output below. linuxkit's FUSE getxattr of `security.capability` returns `EINVAL`; this is the same kernel limitation that makes the runner omit default `--suid` on linuxkit. Not a fixture regression.
  - `generic/697` (real fixture failure): main and idmapped `setgid_create_acl` test leaves `S_IXGRP` set on a file created in a setgid directory with a default POSIX ACL (`is_ixgrp` failure). The same test passes in the ACL phase where the mount negotiates `--posix-acl`; on the main/idmapped mounts without `--posix-acl` the fixture accepts ACL xattrs but does not apply ACL inheritance/masking during create. Recorded as a real fixture failure at `e589b4d`, not environment-limited.
- Expunged upstream exclusions logged (58): `generic/003`, `generic/006`, `generic/007`, `generic/011`, `generic/062`, `generic/069`, `generic/070`, `generic/074`, `generic/086`, `generic/089`, `generic/099`, `generic/103`, `generic/105`, `generic/109`, `generic/117`, `generic/120`, `generic/127`, `generic/130`, `generic/208`, `generic/294`, `generic/306`, `generic/310`, `generic/319`, `generic/323`, `generic/339`, `generic/375`, `generic/389`, `generic/391`, `generic/394`, `generic/424`, `generic/426`, `generic/438`, `generic/444`, `generic/452`, `generic/460`, `generic/467`, `generic/471`, `generic/476`, `generic/477`, `generic/504`, `generic/519`, `generic/531`, `generic/551`, `generic/564`, `generic/597`, `generic/598`, `generic/631`, `generic/642`, `generic/650`, `generic/676`, `generic/707`, `generic/732`, `generic/736`, `generic/750`, `generic/756`, `generic/759`, `generic/760`, `generic/777`.
- Not-run reasons (563 tests; `.notrun` files and full result tree preserved; per-test mapping in `logs/sync-notrun-by-reason.txt`):

| Count | Reason (verbatim from `xfstests.log`/`.notrun`) |
| ---: | --- |
| 134 | `Reflink not supported by scratch filesystem type: fuse.fuser` |
| 90 | `require /var/tmp/xfstests-sync-root/run.80M3An/main/scratchdev to be valid block disk` |
| 37 | `Reflink not supported by test filesystem type: fuse.fuser` |
| 31 | `disk quotas not supported by this filesystem type: fuse.fuser` |
| 28 | `No encryption support for fuse.fuser` |
| 28 | `fuse.fuser does not support shutdown` |
| 25 | `Filesystem fuse.fuser not supported in _scratch_mkfs_sized` |
| 22 | `xfs_io fiemap  failed (old kernel/wrong fs?)` |
| 15 | `xfs_io exchangerange  support is missing` |
| 14 | `swapfiles are not supported` |
| 11 | `fsverity utility required, skipped this test` |
| 8 | `Dedupe not supported by test filesystem type: fuse.fuser` |
| 6 | `Dedupe not supported by scratch filesystem type: fuse.fuser` |
| 6 | `idmapped mounts not support by fuse.fuser` |
| 6 | `require /var/tmp/xfstests-sync-root/run.80M3An/main/scratchdev to be local device` |
| 5 | `Sparse files are not supported or do not work as expected` |
| 5 | `kernel doesn't support renameat2 syscall` |
| 5 | `xfs_io fcollapse  failed (old kernel/wrong fs?)` |
| 4 | `This test requires a valid $LOGWRITES_DEV` |
| 4 | `fuse.fuser does not support freezing` |
| 4 | `xfs_io finsert  failed (old kernel/wrong fs?)` |
| 3 | `/var/tmp/xfstests-sync-root/run.80M3An/main/scratchdev fuse.fuser does not support -o dax=always` |
| 3 | `FITRIM not supported on /var/tmp/xfstests-sync-root/run.80M3An/main/scratchdir` |
| 3 | `Test device is too small (0 KiB)` |
| 3 | `duperemove utility required, skipped this test` |
| 3 | `file system doesn't support chattr +i` |
| 3 | `getcap utility required, skipped this test` |
| 3 | `require /var/tmp/xfstests-sync-root/run.80M3An/main/testdev to be valid block disk` |
| 3 | `write atomic not supported by this block device` |
| 2 | `/var/tmp/xfstests-sync-root/run.80M3An/main/scratchdev fuse.fuser does not support -o dax` |
| 2 | `Require fcntl setdeleg support` |
| 2 | `defragmentation not supported for fstype "fuse.fuser"` |
| 2 | `fuse.fuser does not allow unrestricted byte streams for names` |
| 2 | `fuse.fuser does not support casefold feature` |
| 2 | `scsi_debug module not found` |
| 2 | `xfs_io exchangerange  -s 64k -l 64k support is missing` |
| 2 | `xfs_io pwrite doesn't support -A` |
| 1 | `/var/tmp/xfstests-sync-root/run.80M3An/suite/src/file_attr not built` |
| 1 | `Cannot find debugfs on /sys/kernel/debug` |
| 1 | `FSTRIM not supported` |
| 1 | `Need device logical block size(4096) < fs block size(512)` |
| 1 | `Only test on sector size < half of block size` |
| 1 | `This test requires a valid $SCRATCH_LOGDEV` |
| 1 | `This test requires at least 0GB free on /var/tmp/xfstests-sync-root/run.80M3An/main/scratchdir to run` |
| 1 | `This test requires at least 10GB free on /var/tmp/xfstests-sync-root/run.80M3An/main/scratchdir to run` |
| 1 | `This test requires at least 4GB free on /var/tmp/xfstests-sync-root/run.80M3An/main/testdir to run` |
| 1 | `This test requires at least 5GB free on /var/tmp/xfstests-sync-root/run.80M3An/main/testdir to run` |
| 1 | `This test requires at least 8GB free on /var/tmp/xfstests-sync-root/run.80M3An/main/scratchdir to run` |
| 1 | `accton utility required, skipped this test` |
| 1 | `can't mkfs fuse.fuser with geometry` |
| 1 | `file system doesn't support chattr +A` |
| 1 | `file system doesn't support chattr +ASai` |
| 1 | `file system doesn't support chattr +ia` |
| 1 | `filesystem does not support huge file size` |
| 1 | `filesystem fuse.fuser timestamp bounds are unknown` |
| 1 | `fuse.fuser does not define maximum ACL count` |
| 1 | `fuse.fuser does not have a fixed number of inodes available` |
| 1 | `fuse.fuser does not support duplicate fsid` |
| 1 | `lsattr not supported by test filesystem type: fuse.fuser` |
| 1 | `need fio >= 3.38 (found 3.36)` |
| 1 | `setcap utility required, skipped this test` |
| 1 | `test requires delayed allocation buffered writes` |
| 1 | `xfs_io chattr +i failed (old kernel/wrong fs?)` |
| 1 | `xfs_io chattr +ia failed (old kernel/wrong fs?)` |
| 1 | `xfs_io chattr +x failed (old kernel/wrong fs?)` |
| 1 | `xfs_io fiemap -a failed (old kernel/wrong fs?)` |
| 1 | `xfs_io fsmap support is missing` |
| 1 | `xfs_io label  failed (old kernel/wrong fs?)` |
| 1 | `xfs_io madvise doesn't support -R` |
| 1 | `xfs_io shutdown  failed (old kernel/wrong fs?)` |
| 1 | `xfs_io startupdate  support is missing` |
| 1 | `xfs_io swapext  not supported on fuse.fuser` |

Idmapped-phase details (8 tests, `-g idmapped -e generic/645`):

- Passed: `generic/656` (0 s), `generic/698` (1 s).
- Not run: `generic/699` (`overlayfs doesn't support idmappped layers`).
- Expunged: `generic/645` (pinned phase exclusion).
- Failed (5):
  - Environment-limited (`generic/633`, `644`, `689`):
    - `generic/633`: same linuxkit FUSE `security.capability` getxattr `EINVAL` fscaps failure as main.
    - `generic/644`: `fscaps_idmapped_mounts_in_userns_valid_in_ancestor_userns - Invalid argument - failure: errno`; after `fremovexattr`, the test expects `ENODATA` from `security.capability` getxattr but linuxkit FUSE returns `EINVAL`.
    - `generic/689`: `setfacl: .../idmapped/testdir/idmapped_mounts_1/dir1/dir3: Operation not supported`; `setxattr_fix_705191b03d50 - Success - failure: system`. The test mounts tmpfs inside a user namespace and runs `setfacl`; linuxkit tmpfs/userns ACL support returns `EOPNOTSUPP`; not a FUSE fixture failure.
  - Real fixture failures (`generic/696`, `697`):
    - `generic/696`: `utils.c: 928: openat_tmpfile_supported - Value too large for defined data type - failure: create` (four subcases); `O_TMPFILE` create on the idmapped mount returns `EOVERFLOW`. Passes in the main phase; recorded as a real fixture/idmapped-tmpfile failure at `e589b4d`.
    - `generic/697`: same `setgid_create_acl ... is_ixgrp` failure as main; recorded as a real fixture ACL/setgid failure at `e589b4d`.

ACL-phase details (15 tests, `-g acl`):

- Passed (12): `generic/053` (0 s), `generic/099` (0 s), `generic/105` (0 s), `generic/237` (1 s), `generic/307` (1 s), `generic/318` (0 s), `generic/319` (0 s), `generic/375` (1 s), `generic/389` (0 s), `generic/444` (0 s), `generic/529` (0 s), `generic/697` (0 s).
- Failed: none (`Passed all 15 tests`; xfstests counts the 3 not-run entries in the phase total).
- Not run (3): `generic/026` (`fuse.fuser does not define maximum ACL count`), `generic/077` and `generic/449` (`Filesystem fuse.fuser not supported in _scratch_mkfs_sized`).

Exact failure outputs:

`generic/633` (main; identical text in idmapped):

```text
QA output created by 633
Silence is golden
vfstest.c: 307: fscaps - Invalid argument - failure: expected_dummy_vfs_caps_uid
vfstest.c: 2418: run_test - Invalid argument - failure: fscaps on regular mounts
```

`generic/697` (main; identical text in idmapped):

```text
QA output created by 697
vfstest.c: 2142: setgid_create_acl - Success - failure: is_ixgrp
vfstest.c: 2418: run_test - Success - failure: create operations in directories with setgid bit set under posix acl
Silence is golden
```

`generic/644` (idmapped):

```text
QA output created by 644
Silence is golden
idmapped-mounts.c: 1728: fscaps_idmapped_mounts_in_userns_valid_in_ancestor_userns - Invalid argument - failure: errno
vfstest.c: 2418: run_test - Invalid argument - failure: fscaps on idmapped mounts in user namespace writing fscap valid in ancestor userns
```

`generic/689` (idmapped):

```text
QA output created by 689
Silence is golden
setfacl: /var/tmp/xfstests-sync-root/run.80M3An/idmapped/testdir/idmapped_mounts_1/dir1/dir3: Operation not supported
idmapped-mounts.c: 7637: setxattr_fix_705191b03d50 - Success - failure: system
vfstest.c: 2418: run_test - Success - failure: test that setxattr works correctly for userns mountable filesystems
```

`generic/696` (idmapped):

```text
QA output created by 696
utils.c: 928: openat_tmpfile_supported - Value too large for defined data type - failure: create
utils.c: 928: openat_tmpfile_supported - Value too large for defined data type - failure: create
utils.c: 928: openat_tmpfile_supported - Value too large for defined data type - failure: create
utils.c: 928: openat_tmpfile_supported - Value too large for defined data type - failure: create
Silence is golden
```

## Remaining blockers

- Environment-limited failures: `generic/633` (main and idmapped) and `generic/644` (idmapped) from linuxkit FUSE `security.capability` getxattr returning `EINVAL`; `generic/689` (idmapped) from linuxkit tmpfs/userns ACL returning `EOPNOTSUPP`. These are recorded failures, not passes.
- Real fixture failures at `e589b4d`: `generic/697` in main and idmapped (ACL/setgid create `is_ixgrp`; passes only in ACL phase with `--posix-acl`) and `generic/696` in idmapped (`O_TMPFILE` create returns `EOVERFLOW`; passes in main). Both reproduce in fresh sync and async runs and in targeted `./check` probes.
- No OOM, no timeout, no mount-lock failures: phase mount logs are 0 lines; disk-backed content and lock retry removed the `bb59a18` blockers. Main executed tests other than `generic/633` and `generic/697` pass in both variants; ACL phase has 12 executed passes and 0 failures.
- This is not all-746 pass evidence and not Linux x86-64 xfstests evidence; no parity cell is marked pass.

## Artifacts

- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-xfstests-e589b4d-evidence/sync/results-tree/xfstests.log
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-xfstests-e589b4d-evidence/sync/results-tree/xfstests_idmap.log
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-xfstests-e589b4d-evidence/sync/results-tree/xfstests_acl.log
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-xfstests-e589b4d-evidence/sync/results-tree/metadata.txt
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-xfstests-e589b4d-evidence/sync/results-tree/exit_status
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-xfstests-e589b4d-evidence/sync/results-tree/results-main/check.log
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-xfstests-e589b4d-evidence/sync/results-tree/results-main/check.time
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-xfstests-e589b4d-evidence/sync/results-tree/results-main/generic/
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-xfstests-e589b4d-evidence/sync/results-tree/results-idmapped/check.log
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-xfstests-e589b4d-evidence/sync/results-tree/results-idmapped/generic/
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-xfstests-e589b4d-evidence/sync/results-tree/results-acl/check.log
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-xfstests-e589b4d-evidence/sync/results-tree/results-acl/generic/
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-xfstests-e589b4d-evidence/sync/results-tree/xfstests_mount.log
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-xfstests-e589b4d-evidence/sync/results-tree/xfstests_mount_idmap.log
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-xfstests-e589b4d-evidence/sync/results-tree/xfstests_mount_acl.log
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-xfstests-e589b4d-evidence/sync/runner.log
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-xfstests-e589b4d-evidence/sync/timeline.log
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-xfstests-e589b4d-evidence/logs/sync-summary.txt
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-xfstests-e589b4d-evidence/logs/sync-notrun-by-reason.txt
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-xfstests-e589b4d-evidence/logs/sync-passed.txt
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-xfstests-e589b4d-evidence/logs/sync-check.log
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-xfstests-e589b4d-evidence/logs/fixture-sync.conf
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-xfstests-e589b4d-evidence/logs/prepare-suites.log
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-xfstests-e589b4d-evidence/logs/simple-build.log
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-xfstests-e589b4d-evidence/logs/smoke-sync.log
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-xfstests-e589b4d-evidence/logs/smoke-async.log
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-xfstests-e589b4d-evidence/logs/smoke-idmap-acl.log
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-xfstests-e589b4d-evidence/logs/env-host.log
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-xfstests-e589b4d-evidence/logs/apt-install.log
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-xfstests-e589b4d-evidence/logs/dmesg-run-window.log
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-xfstests-e589b4d-evidence/logs/dmesg-full.log
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-xfstests-e589b4d-evidence/logs/cgroup-memory-sync.txt
