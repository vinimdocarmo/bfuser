# Run XFSTESTS-subset-arm64-20261227-a

- Run ID: XFSTESTS-subset-arm64-20261227-a
- Lane: XFSTESTS-subset (bounded arm64 extended-simple subsets; also local PJDFS recheck)
- Scope: Bounded local arm64 fuse-xfstests subsets through the extended `examples/simple` fixture at bfuser `9478429a09c2e94b94b77d6e013321c16768028e` (docs follow in `0e97d80`): targeted main tests, ACL group, idmap group, plus local pjdfstest sync/async recheck. This is not the full 743-test fuse-xfstests matrix, not x86-64 suite evidence, not hosted CI evidence, and not a full #14 or row-outcome claim. `generic/644` and `generic/689` remain environment-limited failures, not passes.
- Outcome: pass (bounded subset only; not full 743-test xfstests matrix; idmap 644/689 environment-limited)
- Started at (UTC): n/a (not recorded in subset logs; log timestamps include `2026-12-27T15:33:54Z` in sync idmap and `2026-12-27T15:49:28Z` in async idmap)

## Metadata

- bfuser revision: `9478429a09c2e94b94b77d6e013321c16768028e`
- Reference revision: b5b0f1d681914755582087bfe8b86bf754ff6509
- Blood version: not captured in the subset logs (repository target toolchain Blood 0.0.23)
- Target: `linux-arm64`
- CPU mode: n/a (not recorded in subset logs; default fixture build)
- libc: n/a (not recorded in subset logs)
- Kernel: `Linux 7.0.14-linuxkit aarch64` from the checker `PLATFORM` line (`Linux/aarch64 3d43d079f378 7.0.14-linuxkit #1 SMP PREEMPT Mon Nov 16 18:31:34 UTC 2026`)
- FUSE ABI ceiling: not captured in subset logs
- Negotiated ABI: not captured in subset logs
- Negotiated capabilities: not captured in subset logs (commit `9478429` adds POSIX_ACL, DONT_MASK, ALLOW_IDMAP, and killpriv negotiation; these logs do not print INIT)
- Mount mode: n/a (not recorded in subset logs; fixture is `examples/simple`)
- Helper version: n/a (not recorded in subset logs)
- Privilege: n/a in checker logs beyond Linux/aarch64 execution; ACL/idmap test cases use xfstests users and chown/chmod paths recorded in logs
- /dev/fuse: n/a (not recorded in subset logs; `FSTYP -- fuse.fuser`)
- /etc/fuse.conf: n/a (not recorded in subset logs)
- Workers: n/a (not recorded in subset logs; sync and session-thread `--async` subsets are separate logs)
- Descriptor mode: n/a (not recorded in subset logs)
- Connection kind: n/a (not recorded in subset logs; fixture `examples/simple`)
- Backing mode: n/a (not recorded in subset logs; `examples/simple` Blood-native store)
- Suite revisions: fuse-xfstests pin `2fde5edbff502197ec41d90c4b97dc0d961854f0`; pjdfstest pin `d3beed6f5f15c204a8af3df2f518241931a42e94`; checker logs show `/code/live-suites/fuse-xfstests` and `/code/live-suites/pjdfstest` paths; no upstream tests were edited for this subset
- Filters and exclusions: targeted main, ACL, and idmap selections only, recorded by each log's `Ran:` line. Log `Not run:` lines record `generic/012` and `generic/032` (fiemap failed) in sync main, and `generic/699` (overlayfs does not support idmapped layers) in sync idmap. No additional exclusions were added. `generic/644` and `generic/689` failed in both idmap variants with environment-limit output noted below.
- Command: not recorded in subset `check.log` files; headers record `FSTYP -- fuse.fuser`, `PLATFORM`, `MKFS_OPTIONS`, and `MOUNT_OPTIONS` paths under `/tmp/xfs-*`. Exact `Ran:`/`Not run:`/summary lines are recorded below.

## Results

### Targeted main subset

`xfs-sync-target/check.log` lists nine tests in `Ran:`, two in `Not run:` (`generic/012`, `generic/032`), and the summary `Passed all 9 tests`. The seven executed passes are `generic/001`, `generic/004`, `generic/008`, `generic/013`, `generic/020`, `generic/037`, and `generic/075`; this record does not relabel the two `Not run` entries as passes.

```text
FSTYP         -- fuse.fuser
PLATFORM      -- Linux/aarch64 3d43d079f378 7.0.14-linuxkit #1 SMP PREEMPT Mon Nov 16 18:31:34 UTC 2026
MKFS_OPTIONS  -- /tmp/xfs-target-sync/scratchdev
MOUNT_OPTIONS -- /tmp/xfs-target-sync/scratchdev /tmp/xfs-target-sync/scratchdir

generic/001         2s
generic/004         0s
generic/008         0s
generic/012        [not run] xfs_io fiemap  failed (old kernel/wrong fs?)
generic/013         5s
generic/020         0s
generic/032        [not run] xfs_io fiemap  failed (old kernel/wrong fs?)
generic/037         4s
generic/075         2s
Ran: generic/001 generic/004 generic/008 generic/012 generic/013 generic/020 generic/032 generic/037 generic/075
Not run: generic/012 generic/032
Passed all 9 tests
```

`xfs-async-target/check.log` lists seven `Ran:` tests and `Passed all 7 tests`: `generic/001`, `generic/004`, `generic/008`, `generic/013`, `generic/020`, `generic/037`, and `generic/075`.

```text
FSTYP         -- fuse.fuser
PLATFORM      -- Linux/aarch64 3d43d079f378 7.0.14-linuxkit #1 SMP PREEMPT Mon Nov 16 18:31:34 UTC 2026
MKFS_OPTIONS  -- /tmp/xfs-target-async2/scratchdev
MOUNT_OPTIONS -- /tmp/xfs-target-async2/scratchdev /tmp/xfs-target-async2/scratchdir

generic/001         3s
generic/004         0s
generic/008         1s
generic/013         5s
generic/020         0s
generic/037         2s
generic/075         2s
Ran: generic/001 generic/004 generic/008 generic/013 generic/020 generic/037 generic/075
Passed all 7 tests
```

### ACL subset

`xfs-sync-acl/check.log` and `xfs-async-acl/check.log` each list the same nine `Ran:` tests (`generic/099`, `generic/105`, `generic/237`, `generic/307`, `generic/319`, `generic/375`, `generic/389`, `generic/444`, `generic/697`) and report `Passed all 9 tests`.

```text
FSTYP         -- fuse.fuser
PLATFORM      -- Linux/aarch64 3d43d079f378 7.0.14-linuxkit #1 SMP PREEMPT Mon Nov 16 18:31:34 UTC 2026
MKFS_OPTIONS  -- /tmp/xfs-acl-sync/scratchdev
MOUNT_OPTIONS -- /tmp/xfs-acl-sync/scratchdev /tmp/xfs-acl-sync/scratchdir

generic/099         1s
generic/105         0s
generic/237         0s
generic/307         1s
generic/319         0s
generic/375         0s
generic/389         0s
generic/444         0s
generic/697         0s
Ran: generic/099 generic/105 generic/237 generic/307 generic/319 generic/375 generic/389 generic/444 generic/697
Passed all 9 tests
```

```text
FSTYP         -- fuse.fuser
PLATFORM      -- Linux/aarch64 3d43d079f378 7.0.14-linuxkit #1 SMP PREEMPT Mon Nov 16 18:31:34 UTC 2026
MKFS_OPTIONS  -- /tmp/xfs-acl-async2/scratchdev
MOUNT_OPTIONS -- /tmp/xfs-acl-async2/scratchdev /tmp/xfs-acl-async2/scratchdir

generic/099         0s
generic/105         0s
generic/237         0s
generic/307         2s
generic/319         0s
generic/375         0s
generic/389         0s
generic/444         0s
generic/697         0s
Ran: generic/099 generic/105 generic/237 generic/307 generic/319 generic/375 generic/389 generic/444 generic/697
Passed all 9 tests
```

### Idmap subset

`xfs-sync-idmap/check.log` lists six `Ran:` tests, `Not run: generic/699`, `Failures: generic/644 generic/689`, and `Failed 2 of 6 tests`; `generic/696`, `generic/697`, and `generic/698` passed. `xfs-async-idmap/check.log` lists five `Ran:` tests, `Failures: generic/644 generic/689`, and `Failed 2 of 5 tests`; `generic/696`, `generic/697`, and `generic/698` passed. `generic/644` reports fscaps on idmapped mounts in a user namespace rejected with Invalid argument; `generic/689` reports `setfacl` Operation not supported / setxattr failure. Those two remain environment-limited failures, not parity passes.

```text
FSTYP         -- fuse.fuser
PLATFORM      -- Linux/aarch64 3d43d079f378 7.0.14-linuxkit #1 SMP PREEMPT Mon Nov 16 18:31:34 UTC 2026
MKFS_OPTIONS  -- /tmp/xfs-idmap-sync/scratchdev
MOUNT_OPTIONS -- /tmp/xfs-idmap-sync/scratchdev /tmp/xfs-idmap-sync/scratchdir

generic/644        [failed, exit status 1]- output mismatch (see /tmp/xfs-idmap-sync/results/generic/644.out.bad)
    --- tests/generic/644.out	2026-12-27 07:25:04.009826108 +0000
    +++ /tmp/xfs-idmap-sync/results/generic/644.out.bad	2026-12-27 15:33:54.880613416 +0000
    @@ -1,2 +1,4 @@
     QA output created by 644
     Silence is golden
    +idmapped-mounts.c: 1728: fscaps_idmapped_mounts_in_userns_valid_in_ancestor_userns - Invalid argument - failure: errno
    +vfstest.c: 2418: run_test - Invalid argument - failure: fscaps on idmapped mounts in user namespace writing fscap valid in ancestor userns
    ...
    (Run 'diff -u /code/live-suites/fuse-xfstests/tests/generic/644.out /tmp/xfs-idmap-sync/results/generic/644.out.bad'  to see the entire diff)
generic/689        [failed, exit status 1]- output mismatch (see /tmp/xfs-idmap-sync/results/generic/689.out.bad)
    --- tests/generic/689.out	2026-12-27 07:25:04.016751495 +0000
    +++ /tmp/xfs-idmap-sync/results/generic/689.out.bad	2026-12-27 15:33:54.984001541 +0000
    @@ -1,2 +1,5 @@
     QA output created by 689
     Silence is golden
    +setfacl: /tmp/xfs-idmap-sync/testdir/idmapped_mounts_1/dir1/dir3: Operation not supported
    +idmapped-mounts.c: 7637: setxattr_fix_705191b03d50 - Success - failure: system
    +vfstest.c: 2418: run_test - Success - failure: test that setxattr works correctly for userns mountable filesystems
    ...
    (Run 'diff -u /code/live-suites/fuse-xfstests/tests/generic/689.out /tmp/xfs-idmap-sync/results/generic/689.out.bad'  to see the entire diff)
generic/696         1s
generic/697         0s
generic/698         0s
generic/699        [not run] overlayfs doesn't support idmappped layers
Ran: generic/644 generic/689 generic/696 generic/697 generic/698 generic/699
Not run: generic/699
Failures: generic/644 generic/689
Failed 2 of 6 tests
```

```text
FSTYP         -- fuse.fuser
PLATFORM      -- Linux/aarch64 3d43d079f378 7.0.14-linuxkit #1 SMP PREEMPT Mon Nov 16 18:31:34 UTC 2026
MKFS_OPTIONS  -- /tmp/xfs-idmap-async/scratchdev
MOUNT_OPTIONS -- /tmp/xfs-idmap-async/scratchdev /tmp/xfs-idmap-async/scratchdir

generic/644        [failed, exit status 1]- output mismatch (see /tmp/xfs-idmap-async/results/generic/644.out.bad)
    --- tests/generic/644.out	2026-12-27 07:25:04.009826108 +0000
    +++ /tmp/xfs-idmap-async/results/generic/644.out.bad	2026-12-27 15:49:28.532172421 +0000
    @@ -1,2 +1,4 @@
     QA output created by 644
     Silence is golden
    +idmapped-mounts.c: 1728: fscaps_idmapped_mounts_in_userns_valid_in_ancestor_userns - Invalid argument - failure: errno
    +vfstest.c: 2418: run_test - Invalid argument - failure: fscaps on idmapped mounts in user namespace writing fscap valid in ancestor userns
    ...
    (Run 'diff -u /code/live-suites/fuse-xfstests/tests/generic/644.out /tmp/xfs-idmap-async/results/generic/644.out.bad'  to see the entire diff)
generic/689        [failed, exit status 1]- output mismatch (see /tmp/xfs-idmap-async/results/generic/689.out.bad)
    --- tests/generic/689.out	2026-12-27 07:25:04.016751495 +0000
    +++ /tmp/xfs-idmap-async/results/generic/689.out.bad	2026-12-27 15:49:28.742571754 +0000
    @@ -1,2 +1,5 @@
     QA output created by 689
     Silence is golden
    +setfacl: /tmp/xfs-idmap-async/testdir/idmapped_mounts_1/dir1/dir3: Operation not supported
    +idmapped-mounts.c: 7637: setxattr_fix_705191b03d50 - Success - failure: system
    +vfstest.c: 2418: run_test - Success - failure: test that setxattr works correctly for userns mountable filesystems
    ...
    (Run 'diff -u /code/live-suites/fuse-xfstests/tests/generic/689.out /tmp/xfs-idmap-async/results/generic/689.out.bad'  to see the entire diff)
generic/696         0s
generic/697         1s
generic/698         0s
Ran: generic/644 generic/689 generic/696 generic/697 generic/698
Failures: generic/644 generic/689
Failed 2 of 5 tests
```

### pjdfstest recheck after extended callbacks

Both local arm64 logs report `Files=205, Tests=2732` and `Result: PASS` with no excluded or skipped cases:

```text
/code/live-suites/pjdfstest/tests/utimensat/09.t ........ ok
All tests successful.
Files=205, Tests=2732, 66 wallclock secs ( 0.27 usr  0.18 sys +  7.63 cusr  5.19 csys = 13.27 CPU)
Result: PASS
```

```text
/code/live-suites/pjdfstest/tests/utimensat/09.t ........ ok
All tests successful.
Files=205, Tests=2732, 72 wallclock secs ( 0.34 usr  0.23 sys +  8.10 cusr  6.60 csys = 15.27 CPU)
Result: PASS
```

### Capability mapping

These are scoped observations through the extended simple fixture. The suite
logs do not instrument individual callbacks; mappings below come from the
selected test descriptions and log outcomes.

| Capability ID | Case | Outcome | Kernel-visible result | Callback or reply result | Notes |
| --- | --- | --- | --- | --- | --- |
| CB-19 | `generic/004` (O_TMPFILE open/link), `generic/389` (O_TMPFILE default ACL inheritance) | pass | Both tests passed in sync and async bounded subsets | Simple `tmpfile` and link/ACL paths exercised; callbacks not individually logged | Bounded subset only |
| CB-33, CB-34, CB-35, CB-36; PR-16 | `generic/020` (extended attributes), `generic/037` (atomic xattr replace), ACL getfacl/setfacl cases | pass | `generic/020` and `generic/037` passed in both target subsets; ACL cases `generic/099`/`105`/`237`/`307`/`319`/`389`/`444`/`697` passed in sync and async | Simple user.* and POSIX ACL xattr storage/inheritance exercised; callbacks not individually logged | 9/9 selected ACL cases each variant; full 13-case ACL group not run |
| CB-43 | `generic/008` (fallocate zero range) | pass | Passed in sync and async targeted main subsets | Simple fallocate zero-range path exercised; collapse/insert ranges remain unimplemented | Scoped to zero range only |
| CB-08 | ACL `chmod`/`chown`/SGID cases (`generic/375`, `444`, `697`, and idmap `696`, `697`, `698`) | pass | Selected ACL and idmap cases passed in sync and async except environment-limited `644`/`689` | Simple setattr/chown/kill-sgid paths exercised; callbacks not individually logged | Existing setattr cells remain scoped; locks/other extended callbacks pending |
| CB-06, CB-07, CB-08, CB-12, CB-13, CB-14, CB-15, CB-16, CB-17, CB-18, CB-20, CB-22; PR-06, PR-08, PR-09, PR-10, PR-11, PR-24; SM-02 | pjdfstest sync/async recheck | pass | Both logs: `Files=205, Tests=2732`, `Result: PASS`, no skips | Same simple fixture after extended callbacks; callbacks not individually logged | Local arm64 evidence only; hosted CI separately at `0e97d80` |

The bounded subset does not individually exercise or verify every extended
callback added by `9478429` (for example mknod, statx, lseek, copy_file_range,
syncfs, readdirplus, and sync callbacks are not separately mapped here). Full
fuse-xfstests, the full 743-test matrix, x86-64 suite evidence, and the
canonical fetched consumer remain pending.

## Artifacts

- Targeted main sync log: /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-simple-ext-evidence/xfs-sync-target/check.log
- Targeted main async log: /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-simple-ext-evidence/xfs-async-target/check.log
- ACL sync log: /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-simple-ext-evidence/xfs-sync-acl/check.log
- ACL async log: /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-simple-ext-evidence/xfs-async-acl/check.log
- Idmap sync log: /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-simple-ext-evidence/xfs-sync-idmap/check.log
- Idmap async log: /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-simple-ext-evidence/xfs-async-idmap/check.log
- pjdfstest sync log: /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-simple-ext-evidence/pjdfs-sync/pjdfs.log
- pjdfstest async log: /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-simple-ext-evidence/pjdfs-async/pjdfs.log
- Hosted CI records at the later docs revision: [L-sync-x64-20261227-e](L-sync-x64-20261227-e.md) and [L-sync-arm64-20261227-g](L-sync-arm64-20261227-g.md)
