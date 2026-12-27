# Run PJDFS-async-arm64-20261227-a

- Run ID: PJDFS-async-arm64-20261227-a
- Lane: PJDFS-async (pinned pjdfstest baseline)
- Scope: Pinned pjdfstest session-thread `--async` variant through the current writable `examples/simple` fixture with `--data-dir` and `--auto-unmount`, after persistent `symlink`/`readlink`. Actual baseline including failures; pending fixture compatibility, not a parity pass. No xfstests run and no matrix cell marked pass.
- Outcome: fail
- Started at (UTC): 2026-12-27T12:42:46Z

## Metadata

- bfuser revision: `1658f6068bb579b731fa9e182352c9af4d382726` (`task/pjdfstest-observation`; source imported into the disposable container with `git archive HEAD`)
- Reference revision: `b5b0f1d681914755582087bfe8b86bf754ff6509`
- Blood version: `0.0.23 (#2104e071, store vintage #ce5d0f30)`
- Target: `linux-arm64`
- CPU mode: `default`
- libc: `Ubuntu GLIBC 2.39-0ubuntu8.14 (2.39)`
- Kernel: `Linux 7.0.14-linuxkit aarch64` (disposable privileged Docker Desktop container, image `sha256:7f9a897fcf159cf7d58d1d9d83a72b524adb5083003cdd4ff314453fdb291a1c`, container mounts `[]`)
- FUSE ABI ceiling: not captured in this run (package codec ceiling 7.47; prior arm64 container INIT probe recorded 7.45)
- Negotiated ABI: not captured in this run (`examples/simple` does not log INIT)
- Negotiated capabilities: not captured in this run
- Mount mode: `fusermount3` (`--auto-unmount` root helper path; mountinfo `- fuse fuser rw,user_id=0,group_id=0,allow_other`; findmnt `fuser fuse rw,nosuid,nodev,relatime,user_id=0,group_id=0,allow_other`)
- Helper version: `fusermount3 version: 3.14.0`
- Privilege: uid 0, euid 0; `CapEff`/`CapBnd` `000001ffffffffff`; uid_map/gid_map `0 0 4294967295` (initial user namespace)
- `/dev/fuse`: `crw-rw-rw- 1 root root 10, 229`; opened and mounted; `/proc/filesystems` lists `fuseblk`, `nodev fuse`, `nodev fusectl`
- `/etc/fuse.conf`: default (`user_allow_other` commented out); root `AutoUnmount` mount shows `allow_other` in mountinfo
- Workers: 1 (`examples/simple --async` uses session-thread async with default single worker)
- Descriptor mode: shared (`clone_fd: false`)
- Connection kind: owned mount through `bfuser.linux.mount_and_serve`
- Backing mode: none (`examples/simple --data-dir` uses its Blood-native JSON snapshot, not the upstream Rust store)
- Suite revisions: pjdfstest `d3beed6f5f15c204a8af3df2f518241931a42e94`; reference runner `fuser:pjdfs.sh@b5b0f1d681914755582087bfe8b86bf754ff6509`
- Filters and exclusions: none (upstream Linux `pjdfs.sh` runs `prove -rf /code/pjdfstest/tests`); no upstream test file edited or weakened; Tokio variant excluded by contract. Fixture deviation: upstream `pjdfs.sh` also passes `--suid`, which this `examples/simple` rejects; the mount used supported `--auto-unmount` only and therefore shows `nosuid,nodev`.
- Command: fixture `docker exec bfuser-pjdfstest-1658f60 /tmp/bfuser-example-simple --async --auto-unmount --data-dir /tmp/pjdfs-async/data --mount-point /tmp/pjdfs-async/mnt`; runner `docker exec bfuser-pjdfstest-1658f60 timeout --signal=TERM --kill-after=30s 900s bash /work/scripts/live/run-pjdfstest.sh --mount /tmp/pjdfs-async/mnt --suite-dir /code/live-suites/pjdfstest --results-dir /tmp/pjdfs-async/results --variant async --mount-mode fusermount3`

## Prerequisite checks

- Network reached GitHub over HTTP(S); apt installed `build-essential`, `autoconf`, `automake`, and `bc`; `prove`, `openssl`, `dd`, `git`, `make`, `clang`, and Blood 0.0.23 were present.
- `scripts/live/prepare-suites.sh --cache /code/live-suites` fetched and built the exact pinned pjdfstest checkout (`HEAD=d3beed6f5f15c204a8af3df2f518241931a42e94`, clean tracked files, built binary) and verified it. It then attempted the unrelated pinned fuse-xfstests build and exited 1 (`libtoolize: No such file or directory`; after installing libtool, `make` stopped at `configure: error: possibly undefined macro: AC_DEFINE` / `AC_DEFINE_UNQUOTED`). xfstests is out of scope for this pass and was not run; this did not affect pjdfstest preparation.
- `blood build bfuser_example_simple.main -o /tmp/bfuser-example-simple` succeeded.
- `examples/simple/symlink_smoke.sh` and `examples/simple/symlink_smoke.sh --async` both passed (symlink, readlink, rename, unlink, remount persistence).
- Mount was ready and readable as uid 65534 (`nobody`) before the suite (`nobody_access_rc=0`).

## Results

| Capability ID | Case | Outcome | Kernel-visible result | Callback or reply result | Notes |
| --- | --- | --- | --- | --- | --- |
| #14 baseline | Pinned pjdfstest, session-thread async variant, 205 test files | fail | `Files=205, Tests=2732, 72 wallclock secs; Result: FAIL`; runner `exit_status=1` | `prove -rf` completed all files; server exited 0 after external `fusermount3 -u` unmount | Baseline only, pending fixture compatibility; not a parity pass |
| #14 baseline | Assertion totals | 2464 passed / 268 failed / 0 skipped / 0 not-run | 2732 assertions reported; 181 test files `ok`, 24 test files failed | No TAP `# SKIP` or `# TODO` lines in `pjdfs.log`; no timeout; all 205 files executed | Upstream `quick_exit` platform guards emit `1..1 ok 1` and count as passed in upstream harness |

### Failure categories (fixture compatibility; counts identical in sync)

| Category | Failed files | Failed assertions | Failed test files |
| --- | ---: | ---: | --- |
| Hard-link callback absent/unimplemented (`link` returned EPERM) | 8 | 57 | `link/00.t`, `link/02.t`, `link/03.t`, `link/06.t`, `link/07.t`, `link/09.t`, `rename/00.t`, `unlink/00.t` |
| Path search-permission enforcement missing on directory prefix components | 7 | 15 | `chmod/05.t`, `ftruncate/05.t`, `open/05.t`, `rename/04.t`, `rmdir/07.t`, `truncate/05.t`, `unlink/05.t` |
| Sticky-directory ownership restrictions missing | 4 | 122 | `rmdir/11.t`, `unlink/11.t`, `rename/09.t`, `rename/10.t` |
| Ownership/chown semantics (supplementary/own-group changes and non-owner chown) | 3 | 67 | `chown/00.t`, `chown/05.t`, `chown/07.t` |
| `setattr` timestamp permission enforcement missing | 2 | 7 | `utimensat/06.t`, `utimensat/07.t` |

- Environment-limited/unavailable cases: 0. Missing prerequisites: none for pjdfstest execution. Unsafe prerequisite: none observed.
- Upstream-defined exclusions applied: 0 (upstream Linux command has no exclusions). Test cases edited or weakened: 0.
- Not run: 0 test files and 0 assertions (bounded timeout did not trigger; 72 s elapsed).

## Artifacts

- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-pjdfstest-evidence/async/results/pjdfs.log
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-pjdfstest-evidence/async/results/metadata.txt
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-pjdfstest-evidence/async/results/exit_status
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-pjdfstest-evidence/async/artifacts/runner.out
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-pjdfstest-evidence/async/artifacts/timeline.log
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-pjdfstest-evidence/async/artifacts/mountinfo.txt
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-pjdfstest-evidence/logs/prepare-suites.log
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-pjdfstest-evidence/logs/simple-build.log
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-pjdfstest-evidence/logs/symlink-smoke-sync.log
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-pjdfstest-evidence/logs/symlink-smoke-async.log
- /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-pjdfstest-evidence/logs/env-host.log
