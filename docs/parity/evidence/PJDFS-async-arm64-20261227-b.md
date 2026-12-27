# Run PJDFS-async-arm64-20261227-b

- Run ID: PJDFS-async-arm64-20261227-b
- Lane: PJDFS-async (pinned pjdfstest session-thread async improvement run)
- Scope: Pinned pjdfstest session-thread `--async` variant through `examples/simple` with a fresh `--data-dir`, using the accepted `--suid --dev --auto-unmount` launcher flags after directory search, sticky-directory, chown, and timestamp permission fixes. No xfstests run, no x86-64 run, no hosted-CI run, and no full #14 parity claim.
- Outcome: pass (2732/2732 assertions)
- Started at (UTC): 2026-12-27T13:57:41Z

## Metadata

- bfuser revision: `c9cb2160c8ce85acd23849425713acaa0b6ee7bb` (`task/simple-posix-permissions`, based on `06551c1`)
- Reference revision: `b5b0f1d681914755582087bfe8b86bf754ff6509`
- Blood version: `0.0.23 (#2104e071, store vintage #ce5d0f30)`
- Target: `linux-arm64`
- CPU mode: `default`
- libc: `Ubuntu GLIBC 2.39-0ubuntu8.14 (2.39)`
- Kernel: `Linux 7.0.14-linuxkit aarch64` (disposable privileged Docker container, image `7f9a897fcf159cf7d58d1d9d83a72b524adb5083003cdd4ff314453fdb291a1c`, no host mounts)
- FUSE ABI ceiling: not captured in this run (package codec ceiling 7.47; prior arm64 container INIT probe recorded 7.45)
- Negotiated ABI: not captured in this run (`examples/simple` does not log INIT)
- Negotiated capabilities: not captured in this run
- Mount mode: `fusermount3` root helper (`--auto-unmount --suid --dev`); helper version 3.14.0
- Privilege: uid 0, euid 0; `CapEff`/`CapBnd` `000001ffffffffff`; uid_map/gid_map `0 0 4294967295` (initial user namespace)
- `/dev/fuse`: `crw-rw-rw- 1 root root 10, 229`; opened and mounted
- `/etc/fuse.conf`: default; root `AutoUnmount` mount used `allow_other`
- Workers: 1 (`examples/simple --async` uses session-thread async with default single worker)
- Descriptor mode: shared (`clone_fd: false`)
- Connection kind: owned mount through `bfuser.linux.mount_and_serve`
- Backing mode: none (`examples/simple --data-dir` uses its Blood-native JSON snapshot, not the upstream Rust store)
- Suite revisions: pjdfstest `d3beed6f5f15c204a8af3df2f518241931a42e94`; no upstream suite edits
- Filters and exclusions: none (`prove -rf /code/live-suites/pjdfstest/tests`); no excluded or skipped cases
- Fresh per-run state: `/tmp/pjdfs-after-async/{data,mnt,results}` created inside the disposable container for this run only
- Command: fixture `--async --data-dir /tmp/pjdfs-after-async/data --mount-point /tmp/pjdfs-after-async/mnt --suid --dev --auto-unmount`; suite `cd /tmp/pjdfs-after-async/mnt && prove -rf /code/live-suites/pjdfstest/tests`

## Results

| Case | Before (06551c1 async baseline) | After (c9cb216 async) |
| --- | ---: | ---: |
| Assertions passed | 2521 | 2732 |
| Assertions failed | 211 | 0 |
| Assertions skipped / not run | 0 / 0 | 0 / 0 |
| Test files failed | 16 | 0 |
| Result | FAIL, prove exit 1 | PASS, prove exit 0 |

| Baseline failure category | Failed files | Failed assertions | Remaining after |
| --- | ---: | ---: | ---: |
| Path search/traverse permission checks | 7 | 15 | 0 |
| Sticky-directory protections for unlink/rmdir/rename | 4 | 122 | 0 |
| Ownership/chown rules | 3 | 67 | 0 |
| Timestamp permission rules | 2 | 7 | 0 |

Baseline source revision for the before column is `06551c1` (already includes hard links, which removed the earlier 57 hard-link failures recorded in `PJDFS-async-arm64-20261227-a.md`). Server exited 0 after external unmount in both runs.

## Artifacts

- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-simple-posix-evidence/baseline-async/pjdfs.log
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-simple-posix-evidence/baseline-async/metadata.txt
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-simple-posix-evidence/after-async/pjdfs.log
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-simple-posix-evidence/after-async/metadata.txt
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-simple-posix-evidence/after-async/server.out
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-simple-posix-evidence/after-async/server.err
