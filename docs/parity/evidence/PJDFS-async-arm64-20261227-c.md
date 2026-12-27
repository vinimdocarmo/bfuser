# Run PJDFS-async-arm64-20261227-c

- Run ID: PJDFS-async-arm64-20261227-c
- Lane: PJDFS-async (hosted pinned pjdfstest session-thread `--async` variant)
- Scope: Hosted `Live Linux CI` run [52123959641](https://github.com/vinimdocarmo/bfuser/actions/runs/52123959641) `pjdfstest` step on `linux-arm64` at bfuser `41a3baf56368a22f2c4760cf37abc7c368e1b2dd`: pinned pjdfstest session-thread `--async` variant through `examples/simple` with a fresh disposable `--data-dir` and `--suid --dev --auto-unmount` launcher flags. No fuse-xfstests run, canonical consumer, or full-parity claim.
- Outcome: pass (2732/2732 assertions)
- Started at (UTC): 2026-12-27T14:41:59Z

## Metadata

- bfuser revision: `41a3baf56368a22f2c4760cf37abc7c368e1b2dd`
- Reference revision: `b5b0f1d681914755582087bfe8b86bf754ff6509`
- Blood version: `blood 0.0.23 (#2104e071, store vintage #ce5d0f30)`
- Target: `linux-arm64`
- CPU mode: default
- libc: `Ubuntu GLIBC 2.39-0ubuntu8.13 (2.39)`
- Kernel: `Linux 7.0.0-1020-azure aarch64` (hosted `ubuntu-24.04-arm runner image 20261213.212.1`)
- FUSE ABI ceiling: not captured in this pjdfstest artifact; not generalized
- Negotiated ABI: not captured in this run (`examples/simple` does not log INIT)
- Negotiated capabilities: not captured in this run
- Mount mode: `fusermount3` root helper (`--auto-unmount --suid --dev`); helper version `fusermount3 version: 3.14.0`
- Helper version: `/usr/bin/fusermount3`, `fusermount3 version: 3.14.0`
- Privilege: uid 0, euid 0; `CapEff`/`CapBnd` `000001ffffffffff`; uid_map/gid_map `0 0 4294967295` (initial user namespace)
- /dev/fuse: `crw-rw-rw- 1 root root 10, 229`; opened and mounted
- /etc/fuse.conf: `user_allow_other-commented`
- Workers: 1 (`examples/simple` default)
- Descriptor mode: shared (`clone_fd: false`)
- Connection kind: owned mount through `bfuser.linux.mount_and_serve`
- Backing mode: none (`examples/simple --data-dir` uses its Blood-native JSON snapshot, not the upstream Rust store)
- Suite revisions: pjdfstest `d3beed6f5f15c204a8af3df2f518241931a42e94`; reference `b5b0f1d681914755582087bfe8b86bf754ff6509`; no upstream suite edits
- Filters and exclusions: none (`prove -rf` over all tests); no excluded or skipped cases
- Command: `scripts/live/run-live-pjdfstest.sh --log-dir /home/runner/work/_temp/bfuser-live-ci/pjdfstest --suite-dir /home/runner/work/_temp/bfuser-live-suites/pjdfstest`; variant command recorded in metadata: `cd /tmp/bfuser-pjdfs-async-session-thread.YGypzd/mnt && prove -rf /home/runner/work/_temp/bfuser-live-suites/pjdfstest/tests`
- Fresh per-run state: disposable `/tmp/bfuser-pjdfs-async-session-thread.XXXXXX/{data,mnt,results}` created and cleaned up inside the hosted job

## Results

Exact `pjdfstest-results.tsv` row for this variant (exit status 0):

```text
case	command	outcome	exit_status	notes
pjdfstest-async-session-thread	run-pjdfstest.sh --variant async-session-thread (examples/simple --data-dir DATA --mount-point MNT --suid --dev --auto-unmount --async)	pass	0	pinned pjdfstest passed: files=205 assertions=2732 ok_files=205 runtime=76s server_exit=0
```

Exact variant `results-async-session-thread/metadata.txt`:

```text
suite=pjdfstest
suite_revision=d3beed6f5f15c204a8af3df2f518241931a42e94
reference_revision=b5b0f1d681914755582087bfe8b86bf754ff6509
upstream_script=fuser:pjdfs.sh@b5b0f1d681914755582087bfe8b86bf754ff6509
variant=async-session-thread
api_option=--async
target=linux-arm64
kernel=7.0.0-1020-azure
uid=0
mount=/tmp/bfuser-pjdfs-async-session-thread.YGypzd/mnt
mount_fstype=fuse
mount_mode=fusermount3
filters_and_exclusions=none (upstream Linux pjdfs.sh runs prove -rf over all tests)
command=cd /tmp/bfuser-pjdfs-async-session-thread.YGypzd/mnt && prove -rf /home/runner/work/_temp/bfuser-live-suites/pjdfstest/tests
started_at=2026-12-27T14:43:25Z
```

Variant runtime was 76 seconds; variant started at `2026-12-27T14:43:25Z`. The suite log ended with `All tests successful.` and:

```text
/home/runner/work/_temp/bfuser-live-suites/pjdfstest/tests/utimensat/09.t ........ ok
All tests successful.
Files=205, Tests=2732, 75 wallclock secs ( 0.42 usr  0.23 sys +  9.57 cusr 13.21 csys = 23.43 CPU)
Result: PASS
```

The pjdfstest record's build command was `blood build bfuser_example_simple.main -o /tmp/bfuser-pjdfs-build.5v3oRJ/bfuser-example-simple` and cleanup recorded `pjdfstest_async_cleanup_ok=yes` with suite/server exit status 0. No case was skipped or not run.

| Capability ID | Case | Outcome | Kernel-visible result | Callback or reply result | Notes |
| --- | --- | --- | --- | --- | --- |
| CB-06, CB-07, CB-08, CB-12, CB-13, CB-14, CB-15, CB-16, CB-17, CB-18, CB-20, CB-22; PR-06, PR-08, PR-09, PR-10, PR-11, PR-24; SM-02, SM-24, SM-26, SM-27 | `pjdfstest-async-session-thread` | pass | Pinned suite reported `Files=205, Tests=2732` and `Result: PASS`; `ok_files=205`, all 2,732 assertions passed with exit status 0 | Simple fixture exercised lookup/getattr/setattr/mkdir/symlink/link/unlink/rmdir/rename/create/open/write and owned-helper mount/connection paths; callbacks not individually instrumented | Local arm64 and hosted x64/arm64 evidence; scoped to simple-supported POSIX operations, not xfstests or a full row outcome |

## Artifacts

- Run: <https://github.com/vinimdocarmo/bfuser/actions/runs/52123959641>
- Job: <https://github.com/vinimdocarmo/bfuser/actions/runs/52123959641/job/161175039912>
- Artifact `pjdfstest-linux-arm64-52123959641-1` (id `17981764899`): /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-live-ci-52123959641/17981764899/pjdfstest-metadata.txt
- Results: /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-live-ci-52123959641/17981764899/pjdfstest-results.tsv
- Variant metadata: /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-live-ci-52123959641/17981764899/results-async-session-thread/metadata.txt
- Variant result log: /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-live-ci-52123959641/17981764899/results-async-session-thread/pjdfs.log (`Files=205, Tests=2732`, `Result: PASS`)
- Variant exit status: /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-live-ci-52123959641/17981764899/results-async-session-thread/exit_status (`0`)
- Runner and server logs: /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-live-ci-52123959641/17981764899/async-session-thread-runner.log, /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-live-ci-52123959641/17981764899/async-session-thread-server.err, /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-live-ci-52123959641/17981764899/async-session-thread-server.out
- Preparation and build logs: /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-live-ci-52123959641/17981764899/prepare.log, /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-live-ci-52123959641/17981764899/build.log, /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-live-ci-52123959641/17981764899/helper.log
- Live run record for root/unprivileged/host-suite lanes: [L-sync-arm64-20261227-f](L-sync-arm64-20261227-f.md)
