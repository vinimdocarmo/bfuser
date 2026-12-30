# Run XFSTESTS-async-arm64-20261230-a

- Run ID: XFSTESTS-async-arm64-20261230-a
- Lane: XFSTESTS-async (local arm64 container validation of the bound CI runner)
- Scope: Pinned `fuse-xfstests` session-thread async full three-phase run through `examples/simple` using the new `scripts/live/run-live-xfstests.sh` runner at `b883ad7743aaa02a7b8f3a449f754b24d7ae276d` inside a privileged Ubuntu 24.04 arm64 Docker container on host linuxkit kernel `7.0.14-linuxkit`. All three phases completed; known limitations and `Not run` entries remain non-pass; no unexpected port/toolchain failure occurred. Local arm64 validation only; no hosted x86-64 or full-parity claim.
- Outcome: known-limitations (runner `gate_outcome=pass`, `outcome=known-limitations`; main 1 environment-limited failure, idmapped 3 environment-limited + 2 upstream-unsupported failures, ACL 0 failures with 3 `Not run`; `Not run` never counted as pass)
- Started at (UTC): 2026-12-30T22:52:16Z (runner start; async phase started 2026-12-30T23:03:36Z)

## Metadata

- bfuser revision: `b883ad7743aaa02a7b8f3a449f754b24d7ae276d` (container metadata `bfuser_revision=unknown` from read-only mount safe.directory)
- Reference revision: b5b0f1d681914755582087bfe8b86bf754ff6509
- Blood version: `blood 0.0.27 (#ec1d035d, store vintage #b6a0044a)`
- Target: `linux-arm64`
- CPU mode: default fixture build
- libc: `ldd (Ubuntu GLIBC 2.39-0ubuntu8.14) 2.39`
- OS release: `Ubuntu 24.04.5 LTS`
- Kernel: `Linux 7.0.14-linuxkit aarch64`
- FUSE ABI ceiling: `probe: init_offer major=7 minor=45 flags=0x73fffffb flags2=0x000005fd`
- Negotiated ABI: `probe: init_reply minor=45 flags=0x40000021 flags2=0x00000020 max_stack_depth=2` (probe, not per-test)
- Negotiated capabilities: passthrough probe `fuse_passthrough_offered=yes`; not per-xfstests-test
- Mount mode: `fusermount3` fixture mode (`examples/simple --async --auto-unmount`); helper `fusermount3 version: 3.14.0`
- Helper version: `fusermount3 version: 3.14.0`
- Privilege: uid/euid 0, `CapEff=000001ffffffffff`, `CapBnd=000001ffffffffff`, initial user namespace
- /dev/fuse: `crw-rw-rw- 1 root root 10, 229`; openable; `fuse` listed in `/proc/filesystems`
- /etc/fuse.conf: `user_allow_other-absent`
- Workers: 1 (examples/simple default single worker)
- Descriptor mode: shared (`clone_fd=false`)
- Connection kind: owned mount through `bfuser.linux.mount_and_serve`
- Backing mode: none (`examples/simple --data-dir` Blood-native store)
- Suite revisions: fuse-xfstests ref `fleetfs-xfs-v2026.03.20`, commit `2fde5edbff502197ec41d90c4b97dc0d961854f0`; reference `fuser:xfstests.sh@b5b0f1d681914755582087bfe8b86bf754ff6509`; no upstream suite edits
- Filters and exclusions: `main: pinned xfstests-exclusions.txt (58 upstream entries)`; `idmapped: -g idmapped -e generic/645`; `acl: -g acl`; variants sync and async-session-thread only; Tokio excluded. Exclusions recorded as `skipped` and never counted as passes.
- Command: `bash scripts/live/run-live-xfstests.sh --log-dir /out/xfstests --suite-dir /tmp/live-suites/fuse-xfstests --timeout 1500` (inner runner `run-xfstests.sh --fixture /out/xfstests/fixture-async-session-thread.conf --suite-dir /tmp/live-suites/fuse-xfstests --results-dir /out/xfstests/results-async-session-thread --variant async-session-thread`)

## Results

Exact runner rows for the async-session-thread variant:

```text
case	command	outcome	exit_status	notes
fuse-xfstests-async-session-thread-main-generic/633	upstream xfstests case generic/633	environment-limited	-	kernel FUSE security.capability/fscaps limitation (vfstest Invalid argument)
fuse-xfstests-async-session-thread-main	./check phase main (variant async-session-thread)	environment-limited	1	ran=723 passed=159 not_run=563 failures=1 failure_categories=environment-limited ...
fuse-xfstests-async-session-thread-main-exclusions	./check -E /work/scripts/live/xfstests-exclusions.txt	skipped	0	pinned upstream exclusions (58 entries) preserved verbatim; not counted as passes
fuse-xfstests-async-session-thread-idmapped-generic/633	upstream xfstests case generic/633	environment-limited	-	kernel FUSE security.capability/fscaps limitation (vfstest Invalid argument)
fuse-xfstests-async-session-thread-idmapped-generic/644	upstream xfstests case generic/644	environment-limited	-	idmapped FUSE fscaps/security.capability limitation
fuse-xfstests-async-session-thread-idmapped-generic/689	upstream xfstests case generic/689	environment-limited	-	idmapped FUSE setfacl/EOPNOTSUPP limitation
fuse-xfstests-async-session-thread-idmapped-generic/696	upstream xfstests case generic/696	upstream-unsupported	-	upstream kernel commit 539dce114465 rejects idmapped O_TMPFILE with EOVERFLOW
fuse-xfstests-async-session-thread-idmapped-generic/697	upstream xfstests case generic/697	upstream-unsupported	-	upstream kernel commit 539dce114465 rejects idmapped O_TMPFILE with EOVERFLOW
fuse-xfstests-async-session-thread-idmapped	./check phase idmapped (variant async-session-thread)	known-limitations	1	ran=8 passed=2 not_run=1 failures=5 ...
fuse-xfstests-async-session-thread-idmapped-exclusions	./check -g idmapped -e generic/645	skipped	0	upstream generic/645 exclusion applied by pinned runner; not counted as passes
fuse-xfstests-async-session-thread-acl	./check phase acl (variant async-session-thread)	pass	0	ran=15 passed=12 not_run=3 failures=0 ...
fuse-xfstests-async-session-thread	run-xfstests.sh --variant async-session-thread	known-limitations	1	known limitation outcomes recorded separately; not counted as passes; runtime=674s
```

| Phase | Outcome | Ran | Passed | Not run | Failures | Notes |
| --- | --- | ---: | ---: | ---: | ---: | --- |
| main | environment-limited | 723 | 159 | 563 | 1 | `generic/633` linuxkit fscaps EINVAL; 563 `Not run` recorded with reasons; 58 upstream exclusions expunged |
| idmapped | known-limitations | 8 | 2 | 1 | 5 | `generic/633`/`644`/`689` environment-limited; `generic/696`/`697` upstream kernel `539dce114465` EOVERFLOW; `generic/699` not run; `generic/645` excluded |
| acl | pass | 15 | 12 | 3 | 0 | `generic/026`/`077`/`449` not run; `generic/697` passed; no failures |

`xfstests-not-run.tsv` outcome counts for async-session-thread match sync: main `environment-limited=76`, `upstream-unsupported=333`, `expected-difference=124`, `unavailable=30`; idmapped `unavailable=1`; acl `expected-difference=2`, `unavailable=1`. Full per-case outcomes and reasons are preserved separately and none is counted as pass.

## Artifacts

- Local logs: `/private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/xfs-container-logs/xfstests/` (`xfstests-results.tsv`, `xfstests-not-run.tsv`, `xfstests-metadata.txt`, `async-session-thread-runner.log`, `results-async-session-thread/`, `abi-probe.log`, `build.log`)
