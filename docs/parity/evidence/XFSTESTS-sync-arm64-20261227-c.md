# Run XFSTESTS-sync-arm64-20261227-c

- Run ID: XFSTESTS-sync-arm64-20261227-c
- Lane: XFSTESTS-sync (fuse-xfstests baseline)
- Scope: Pinned `fuse-xfstests` synchronous variant through the disk-backed `examples/simple --data-dir --auto-unmount` at `bb59a18` (includes `2a0d6fe` disk content, bounded write log `fc4d2b5`, and signal-preserving runner `15c74ca`), using the documented three-phase `run-xfstests.sh` contract. Actual baseline completed within the 1800 s bound with fixture lock/permission/functional failures; not a parity pass and no matrix cell marked pass.
- Outcome: fail (main 90 failures of 723, idmapped 6 of 8, ACL 1 of 15; not a parity pass)
- Started at (UTC): 2026-12-27T16:29:50Z

## Metadata

- bfuser revision: `bb59a18ee7edd76a6c0a6af027ee7f2b4e49580e` (`task/xfstests-baseline`; source imported into the disposable container with `git archive bb59a18`)
- Reference revision: `b5b0f1d681914755582087bfe8b86bf754ff6509`
- Blood version: `0.0.23 (#2104e071, store vintage #ce5d0f30)`
- Target: `linux-arm64`
- CPU mode: `default`
- libc: `Ubuntu GLIBC 2.39-0ubuntu8.14 (2.39)`
- Kernel: `Linux 7.0.14-linuxkit aarch64` (disposable privileged Docker Desktop container `c4842aecb673dd49926910bb165ccf7bb2f446113d5527618c1cff5b5af33547`, image `sha256:7f9a897fcf159cf7d58d1d9d83a72b524adb5083003cdd4ff314453fdb291a1c`, container mounts `[]`; removed after artifacts were copied)
- FUSE ABI ceiling: not captured in this run (package codec ceiling 7.47; prior arm64 container INIT probe recorded 7.45)
- Negotiated ABI: not captured in this run (`examples/simple` does not log INIT)
- Negotiated capabilities: not captured in this run
- Mount mode: `fusermount3` fixture mode (`--auto-unmount` root helper path; helper `fusermount3 3.14.0`)
- Helper version: `fusermount3 version: 3.14.0`
- Privilege: uid 0, euid 0; `CapEff`/`CapBnd` `000001ffffffffff`; uid_map/gid_map `0 0 4294967295` (initial user namespace)
- `/dev/fuse`: `crw-rw-rw- 1 root root 10, 229`; opened and mounted by the runner; `/proc/filesystems` lists `fuseblk`, `nodev fuse`, `nodev fusectl`
- `/etc/fuse.conf`: default (`user_allow_other` commented out); root `AutoUnmount` path sets the `All` ACL
- Workers: 1 (`examples/simple` default)
- Descriptor mode: shared (`clone_fd: false`)
- Connection kind: owned mount through `bfuser.linux.mount_and_serve`
- Backing mode: disk-backed Blood-native content store (`examples/simple --data-dir`; base snapshot `simple-state.json` plus mutation log; content files on disk, not in-memory state)
- Suite revisions: fuse-xfstests ref `fleetfs-xfs-v2026.03.20`, commit `2fde5edbff502197ec41d90c4b97dc0d961854f0`; reference runner `fuser:xfstests.sh@b5b0f1d681914755582087bfe8b86bf754ff6509`
- Filters and exclusions: main `./check -E /work/scripts/live/xfstests-exclusions.txt` (58 pinned upstream entries); idmapped `./check -g idmapped -e generic/645`; acl `./check -g acl`; no test edits, no added exclusions, Tokio excluded by contract. Observed selection: 723 included main tests (781 auto minus 58 pinned exclusions) plus 8 idmapped tests (9 group entries, `generic/645` excluded) plus 15 ACL tests = 746 tests (earlier baseline records labeled this 743 with 7 idmapped and 13 ACL; actual phase logs show 8 and 15).
- Command: fixture `/tmp/xfstests-sync-fixture.conf` (`DISPOSABLE_ROOT=/var/tmp/xfstests-sync-root`, `MOUNT_COMMAND=/tmp/bfuser-example-simple`, `MOUNT_MODE=fusermount3`); runner `docker exec bfuser-xfstests-bb59a18 bash -c 'timeout --signal=TERM --kill-after=180s 1800s bash /work/scripts/live/run-xfstests.sh --fixture /tmp/xfstests-sync-fixture.conf --suite-dir /code/live-suites/fuse-xfstests --results-dir /tmp/xfstests-sync-results --variant sync'`

## Preparation and environment

- `prepare-suites.sh --cache /code/live-suites --suite xfstests` exited 0 inside the container with the pinned clean checkout `2fde5edbff502197ec41d90c4b97dc0d961854f0`; dependencies were installed inside the container only (no host mounts or host writes). Selected package versions are in `logs/env-host.log`; install transcript is in `logs/apt-install.log`.
- `fsgqa` and `fsgqa2` users were created inside the container; `xvfb`/X services were not needed.
- `blood build bfuser_example_simple.main -o /tmp/bfuser-example-simple` exited 0 (binary sha256 `32f607bbcdf1d8ebae7a6cdb3fcd6d0c292661e979f6cd18d6a4123e29d35dec`). Smoke checks passed for `--suid --dev` (sync), `--async --suid --dev`, and `--suid --dev --idmap --posix-acl`; all three printed `simple smoke passed`.

## Results

The documented three-phase runner completed normally within the 1800 s bound in 566 s (`timeout_rc=1`, runner `exit_status=1`, no timeout and no termination metadata). The disk-backed content store removed the prior OOM kills and slowness: no `*.dmesg` files were produced, no OOM was observed in the run window, and the main phase finished all 723 included tests.

| Phase | Outcome | Observed result | Notes |
| --- | --- | --- | --- |
| main | fail | `Ran: 723`, `Not run: 518`, `Failures: 90`, `Failed 90 of 723 tests`; 115 passed, 90 failed, 518 not run, 58 expunged (the 58 pinned exclusions) | Completed in the 566 s run; 77 failures are mount failures traced to `persistent simple store is already locked`, 9 are permission/ownership mismatches, and 4 are functional mismatches |
| idmapped | fail | `Ran: 8`, `Not run: 1`, `Failures: 6`, `Failed 6 of 8 tests`; 1 passed (`generic/656`), 6 failed, 1 not run (`generic/699`), 1 expunged (`generic/645` by `-e`) | Failures: `generic/633`, `644`, `689`, `696`, `697`, `698` |
| acl | fail | `Ran: 15`, `Not run: 3`, `Failures: 1`, `Failed 1 of 15 tests`; 11 passed, 1 failed, 3 not run, 0 expunged | Passed: `generic/053`, `099`, `105`, `237`, `307`, `319`, `375`, `389`, `444`, `529`, `697`; failed: `generic/318`; not run: `generic/026`, `077`, `449` |

Main-phase per-test summary (full logs and list in artifacts):

- Passed (115): `generic/001` (2 s), `002` (0 s), `004` (0 s), `005` (0 s), `008` (0 s), `010` (0 s), `013` (3 s), `020` (0 s), `023` (0 s), `024` (0 s), `028` (5 s), `029` (0 s), `030` (0 s), `033` (0 s), `035` (0 s), `036` (10 s), `037` (2 s), `053` (0 s), `071` (0 s), `075` (4 s), `080` (2 s), `084` (5 s), `087` (0 s), `088` (0 s), `091` (4 s), `095` (1 s), `098` (0 s), `100` (8 s), `112` (4 s), `113` (4 s), `123` (0 s), `124` (1 s), `128` (0 s), `131` (1 s), `132` (9 s), `133` (12 s), `135` (0 s), `141` (0 s), `169` (0 s), `184` (0 s), `198` (1 s), `207` (1 s), `209` (31 s), `210` (0 s), `212` (0 s), `214` (0 s), `215` (2 s), `221` (1 s), `236` (1 s), `237` (0 s), `241` (72 s), `245` (0 s), `246` (0 s), `247` (7 s), `249` (0 s), `257` (1 s), `263` (3 s), `307` (2 s), `309` (1 s), `313` (4 s), `337` (1 s), `340` (2 s), `344` (13 s), `346` (11 s), `354` (2 s), `360` (0 s), `362` (0 s), `363` (12 s), `364` (10 s), `377` (0 s), `393` (1 s), `401` (0 s), `412` (0 s), `420` (0 s), `422` (0 s), `423` (0 s), `428` (1 s), `430` (0 s), `431` (0 s), `432` (0 s), `433` (0 s), `434` (0 s), `436` (1 s), `437` (1 s), `443` (0 s), `445` (0 s), `446` (3 s), `448` (0 s), `451` (30 s), `469` (0 s), `478` (14 s), `486` (0 s), `490` (0 s), `523` (0 s), `529` (0 s), `532` (0 s), `539` (0 s), `565` (0 s), `571` (6 s), `586` (3 s), `591` (0 s), `604` (1 s), `609` (0 s), `616` (14 s), `617` (3 s), `637` (0 s), `638` (0 s), `647` (1 s), `678` (0 s), `696` (0 s), `708` (0 s), `728` (4 s), `729` (0 s), `748` (15 s), `763` (0 s). Heavy tests stayed fast: `generic/001` 2 s, `generic/075` 4 s, `generic/241` 72 s.
- Failed (90):
  - Store lock race on rapid unmount/remount (77): `generic/097`, `192`, `248`, `258`, `286`, `308`, `318`, `345`, `355`, `366`, `368`, `378`, `402`, `403`, `404`, `413`, `439`, `440`, `447`, `464`, `465`, `487`, `493`, `494`, `496`, `505`, `506`, `515`, `516`, `524`, `530`, `533`, `536`, `541`, `542`, `544`, `562`, `563`, `567`, `568`, `588`, `589`, `605`, `610`, `611`, `614`, `615`, `618`, `619`, `622`, `630`, `632`, `634`, `639`, `640`, `641`, `646`, `651`, `652`, `654`, `657`, `659`, `662`, `664`, `666`, `669`, `671`, `673`, `705`, `706`, `737`, `749`, `754`, `755`, `758`, `761`, `762`. These show `Mounting Fuser ... FAILED` (113 failed mount attempts across the 77 tests) and/or cycle-mount failure; `xfstests_mount.log` records 118 `persistent simple store is already locked` lines (79 `testdev`, 39 `scratchdev`). The three phase mount-log copies are identical because they preserve the same cumulative upstream log; no lock messages name the idmapped or ACL phase roots.
  - Permission/ownership semantics mismatches (9): `generic/125` (`src/ftrunc` as `fsgqa`: `open failed: Permission denied`), `generic/126` (`fs_perms` output mismatch: expected PASS lines become FAIL), `generic/193` (`chown` as unprivileged user: `Permission denied` instead of `Operation not permitted`), `generic/314` (`mkdir` as user in setgid/ACL test: `Permission denied`), `generic/317` (`touch` as user in user namespace: `Permission denied`), `generic/680` (unprivileged open: `Permission denied`), `generic/683` (`falloc` as `qa_user`: `stat: Permission denied`), `generic/684` (`fpunch` as `qa_user`: `stat: Permission denied`), `generic/685` (`fzero` as `qa_user`: `stat: Permission denied`).
  - Functional mismatches (4): `generic/285` (`01.02 SEEK_HOLE expected -1 or -1, got 0. FAIL` on an empty file), `generic/528` (`stat.btime = Sun Jan 18 22:15:58 1970`; `btime has value of 1548960`, not in expected current-time range), `generic/633` (`vfstest.c: 307: fscaps - Invalid argument - failure: expected_dummy_vfs_caps_uid`; `fscaps on regular mounts`), `generic/697` (`vfstest.c: 2142: setgid_create_acl - Success - failure: is_ixgrp`; setgid directories under POSIX ACL).
- Expunged upstream exclusions logged (58): `generic/003`, `006`, `007`, `011`, `062`, `069`, `070`, `074`, `086`, `089`, `099`, `103`, `105`, `109`, `117`, `120`, `127`, `130`, `208`, `294`, `306`, `310`, `319`, `323`, `339`, `375`, `389`, `391`, `394`, `424`, `426`, `438`, `444`, `452`, `460`, `467`, `471`, `476`, `477`, `504`, `519`, `531`, `551`, `564`, `597`, `598`, `631`, `642`, `650`, `676`, `707`, `732`, `736`, `750`, `756`, `759`, `760`, `777`.
- Not-run reasons (518 tests; `.notrun` files and full result tree were preserved; per-test mapping is in `logs/sync-notrun-by-reason.txt`):

| Count | Reason (verbatim from `xfstests.log`/`.notrun`) |
| ---: | --- |
| 116 | `Reflink not supported by scratch filesystem type: fuse.fuser` |
| 88 | `require /var/tmp/xfstests-sync-root/run.pD7T4A/main/scratchdev to be valid block disk` |
| 37 | `Reflink not supported by test filesystem type: fuse.fuser` |
| 29 | `disk quotas not supported by this filesystem type: fuse.fuser` |
| 26 | `No encryption support for fuse.fuser` |
| 24 | `Filesystem fuse.fuser not supported in _scratch_mkfs_sized` |
| 22 | `xfs_io fiemap  failed (old kernel/wrong fs?)` |
| 21 | `fuse.fuser does not support shutdown` |
| 15 | `xfs_io exchangerange  support is missing` |
| 11 | `fsverity utility required, skipped this test` |
| 10 | `swapfiles are not supported` |
| 7 | `Dedupe not supported by test filesystem type: fuse.fuser` |
| 6 | `idmapped mounts not support by fuse.fuser` |
| 5 | `Dedupe not supported by scratch filesystem type: fuse.fuser` |
| 5 | `Sparse files are not supported or do not work as expected` |
| 5 | `kernel doesn't support renameat2 syscall` |
| 5 | `require /var/tmp/xfstests-sync-root/run.pD7T4A/main/scratchdev to be local device` |
| 5 | `xfs_io fcollapse  failed (old kernel/wrong fs?)` |
| 4 | `This test requires a valid $LOGWRITES_DEV` |
| 4 | `fuse.fuser does not support freezing` |
| 3 | `FITRIM not supported on /var/tmp/xfstests-sync-root/run.pD7T4A/main/scratchdir` |
| 3 | `Test device is too small (0 KiB)` |
| 3 | `duperemove utility required, skipped this test` |
| 3 | `file system doesn't support chattr +i` |
| 3 | `getcap utility required, skipped this test` |
| 3 | `require /var/tmp/xfstests-sync-root/run.pD7T4A/main/testdev to be valid block disk` |
| 3 | `write atomic not supported by this block device` |
| 3 | `xfs_io finsert  failed (old kernel/wrong fs?)` |
| 2 | `Require fcntl setdeleg support` |
| 2 | `defragmentation not supported for fstype "fuse.fuser"` |
| 2 | `fuse.fuser does not allow unrestricted byte streams for names` |
| 2 | `fuse.fuser does not support casefold feature` |
| 2 | `scsi_debug module not found` |
| 2 | `xfs_io exchangerange  -s 64k -l 64k support is missing` |
| 1 | `/var/tmp/xfstests-sync-root/run.pD7T4A/main/scratchdev fuse.fuser does not support -o dax` |
| 1 | `/var/tmp/xfstests-sync-root/run.pD7T4A/main/scratchdev fuse.fuser does not support -o dax=always` |
| 1 | `/var/tmp/xfstests-sync-root/run.pD7T4A/suite/src/file_attr not built` |
| 1 | `Cannot find debugfs on /sys/kernel/debug` |
| 1 | `FSTRIM not supported` |
| 1 | `Need device logical block size(4096) < fs block size(512)` |
| 1 | `Only test on sector size < half of block size` |
| 1 | `This test requires at least 0GB free on /var/tmp/xfstests-sync-root/run.pD7T4A/main/scratchdir to run` |
| 1 | `This test requires at least 10GB free on /var/tmp/xfstests-sync-root/run.pD7T4A/main/scratchdir to run` |
| 1 | `This test requires at least 4GB free on /var/tmp/xfstests-sync-root/run.pD7T4A/main/testdir to run` |
| 1 | `This test requires at least 5GB free on /var/tmp/xfstests-sync-root/run.pD7T4A/main/testdir to run` |
| 1 | `This test requires at least 8GB free on /var/tmp/xfstests-sync-root/run.pD7T4A/main/scratchdir to run` |
| 1 | `accton utility required, skipped this test` |
| 1 | `can't mkfs fuse.fuser with geometry` |
| 1 | `cannot mount scratch device for atomic write checks` |
| 1 | `file system doesn't support chattr +A` |
| 1 | `file system doesn't support chattr +ASai` |
| 1 | `file system doesn't support chattr +ia` |
| 1 | `filesystem does not support huge file size` |
| 1 | `fuse.fuser does not define maximum ACL count` |
| 1 | `fuse.fuser does not have a fixed number of inodes available` |
| 1 | `fuse.fuser does not support duplicate fsid` |
| 1 | `lsattr not supported by test filesystem type: fuse.fuser` |
| 1 | `mount /var/tmp/xfstests-sync-root/run.pD7T4A/main/scratchdev with dax=always failed` |
| 1 | `need fio >= 3.38 (found 3.36)` |
| 1 | `setcap utility required, skipped this test` |
| 1 | `xfs_io chattr +i failed (old kernel/wrong fs?)` |
| 1 | `xfs_io chattr +ia failed (old kernel/wrong fs?)` |
| 1 | `xfs_io chattr +x failed (old kernel/wrong fs?)` |
| 1 | `xfs_io fiemap -a failed (old kernel/wrong fs?)` |
| 1 | `xfs_io fsmap support is missing` |
| 1 | `xfs_io label  failed (old kernel/wrong fs?)` |
| 1 | `xfs_io madvise doesn't support -R` |
| 1 | `xfs_io pwrite doesn't support -A` |
| 1 | `xfs_io shutdown  failed (old kernel/wrong fs?)` |
| 1 | `xfs_io startupdate  support is missing` |
| 1 | `xfs_io swapext  not supported on fuse.fuser` |

Idmapped-phase details (8 tests, `-g idmapped -e generic/645`):

- Passed: `generic/656` (0 s).
- Not run: `generic/699` (`overlayfs doesn't support idmappped layers`).
- Expunged: `generic/645` (pinned phase exclusion).
- Failed (6): `generic/633` (`fscaps - Invalid argument - failure: expected_dummy_vfs_caps_uid`), `generic/644` (`fscaps_idmapped_mounts_in_userns_valid_in_ancestor_userns - Invalid argument - failure: errno`; environment-limited in the earlier subset record), `generic/689` (`setxattr_fix_705191b03d50 - Permission denied - failure: mount`; environment-limited in the earlier subset record), `generic/696` (`openat_tmpfile_supported - Value too large for defined data type - failure: create`), `generic/697` (`setgid_create_acl - Success - failure: is_ixgrp`), `generic/698` (permission/base ACL output mismatch: `Permission denied` where expected `fsgqa:fsgqa`).

ACL-phase details (15 tests, `-g acl`):

- Passed (11): `generic/053` (0 s), `099` (1 s), `105` (0 s), `237` (0 s), `307` (1 s), `319` (0 s), `375` (0 s), `389` (1 s), `444` (0 s), `529` (0 s), `697` (0 s).
- Failed (1): `generic/318` (`setfacl: .../acl/scratchdir/file1: Permission denied`; ACL ownership/user-namespace mismatch).
- Not run (3): `generic/026` (`fuse.fuser does not define maximum ACL count`), `generic/077` and `generic/449` (`Filesystem fuse.fuser not supported in _scratch_mkfs_sized`).

## Remaining blockers

- Store lock race on rapid unmount/remount: `examples/simple` reports `persistent simple store is already locked` 118 times in `xfstests_mount.log` (79 `testdev`, 39 `scratchdev`), causing 77 of the 90 main-phase failures via failed remount/cycle-mount attempts.
- Permission/ownership semantics remain mismatched: 9 main-phase failures (`generic/125`, `126`, `193`, `314`, `317`, `680`, `683`, `684`, `685`) plus ACL `generic/318`; idmapped `generic/689` and `generic/698` also show permission mismatches.
- Functional mismatches remain: SEEK_DATA/SEEK_HOLE (`generic/285`), statx btime (`generic/528`), fscaps (`generic/633` in main and idmapped), and POSIX ACL/setgid creation (`generic/697` in main and idmapped, `generic/698`).
- idmapped-phase failures: `generic/633`, `644`, `689`, `696`, `697`, `698` (the phase mounts and runs now, but 6 of 8 fail).
- No OOM or timeout occurred in this run; the main phase finished 561 s after start (`check.log` 16:39:11Z), and the full three-phase run took 566 s against the 1800 s bound. These failures are real fixture/behavior failures, not a parity pass.

## Artifacts

- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-xfstests-bb59a18-evidence/sync/results-tree/xfstests.log
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-xfstests-bb59a18-evidence/sync/results-tree/xfstests_idmap.log
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-xfstests-bb59a18-evidence/sync/results-tree/xfstests_acl.log
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-xfstests-bb59a18-evidence/sync/results-tree/metadata.txt
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-xfstests-bb59a18-evidence/sync/results-tree/exit_status
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-xfstests-bb59a18-evidence/sync/results-tree/results-main/check.log
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-xfstests-bb59a18-evidence/sync/results-tree/results-main/check.time
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-xfstests-bb59a18-evidence/sync/results-tree/results-main/generic/
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-xfstests-bb59a18-evidence/sync/results-tree/results-idmapped/check.log
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-xfstests-bb59a18-evidence/sync/results-tree/results-idmapped/generic/
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-xfstests-bb59a18-evidence/sync/results-tree/results-acl/check.log
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-xfstests-bb59a18-evidence/sync/results-tree/results-acl/generic/
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-xfstests-bb59a18-evidence/sync/results-tree/xfstests_mount.log
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-xfstests-bb59a18-evidence/sync/results-tree/xfstests_mount_idmap.log
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-xfstests-bb59a18-evidence/sync/results-tree/xfstests_mount_acl.log
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-xfstests-bb59a18-evidence/sync/runner.log
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-xfstests-bb59a18-evidence/sync/timeline.log
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-xfstests-bb59a18-evidence/logs/sync-summary.txt
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-xfstests-bb59a18-evidence/logs/sync-notrun-by-reason.txt
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-xfstests-bb59a18-evidence/logs/sync-passed.txt
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-xfstests-bb59a18-evidence/logs/prepare-suites.log
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-xfstests-bb59a18-evidence/logs/simple-build.log
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-xfstests-bb59a18-evidence/logs/smoke-sync.log
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-xfstests-bb59a18-evidence/logs/smoke-async.log
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-xfstests-bb59a18-evidence/logs/smoke-idmap-acl.log
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-xfstests-bb59a18-evidence/logs/env-host.log
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-xfstests-bb59a18-evidence/logs/apt-install.log
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-xfstests-bb59a18-evidence/logs/fixture-sync.conf
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-xfstests-bb59a18-evidence/logs/dmesg-run-window.log
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-xfstests-bb59a18-evidence/logs/cgroup-memory.txt
