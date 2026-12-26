# Upstream parity evidence: Linux and macOS

Research for [#2](https://github.com/vinimdocarmo/bfuser-sha256-archive/issues/2), an input to [#7](https://github.com/vinimdocarmo/bfuser-sha256-archive/issues/7). Scope: Rust `fuser` at [b5b0f1d681914755582087bfe8b86bf754ff6509][pin], as the reference for a port using [Blood v0.0.23][blood]. This audit reads pinned source and the [CI run for that exact SHA][run]; it did not rerun the Rust suites or exercise a Blood mount.

**Bottom line:** Linux has the broadest kernel-facing evidence: native mount and callback tests, both mount helpers, three filesystem execution modes in POSIX suites, and real backing-FD passthrough. macOS has separate real mounts for FSKit and NFS, shared lifecycle and ACL checks, and filtered POSIX suites. NFS has extensive simulated-client tests and a live interrupted-read test. The passing macOS job includes two *informational* root-only POSIX runs that reported failures. The suites establish behavior for the cases that actually ran on those hosts; they do not establish completeness across the public API, examples, ABI levels or feature combinations.

## What CI built and ran

The [feature list][features] defaults to empty. On macOS, `experimental-macos-nfs` selects NFS *instead of* FSKit at build time; on Linux it does nothing ([backend selection][backends]). `tokio` adds async runtime constructors; async on session threads is available without it. `serializable` enables Serde derives (e.g. [`FileAttr` and `FileType`][serializable]).

| Lane | Build and analysis evidence | Runtime evidence at the pinned SHA |
| --- | --- | --- |
| Linux, Ubuntu 26.04 | Native workspace/all-target build (including examples), x86-64 musl library build and all-target check, docs. Separate `ci` job runs format, license and Clippy checks for default, no-default and all features. There is no musl mount run. [Workflow][ci-linux], [lint recipe][lint]. | [`compile`][run-linux] is a mixed job: `cargo test --all` (443 library tests, including mounts), 77 filtered Tokio async tests, and live passthrough. [`mount_tests`][run-mount], [`pjdfs_tests`][run-pj-linux], and xfstests in [sync][run-xfs], [async/session-thread][run-xfs-async] and [async/Tokio][run-xfs-tokio] modes passed as separate matrix jobs. |
| macOS FSKit, `xcode-27` (arm64 in the run) | Default all-target build selects FSKit; all-features build/docs/lint selects NFS plus the other features. An all-features success therefore cannot stand for FSKit with every feature enabled. [Workflow][ci-mac]. | [Job log][run-mac]: 402 default library tests, 73 Tokio async tests, `macos-mount`, eight lifecycle tests, one mount-ready test, and the ordinary pjdfstest subset (429 assertions reported, none failed). The library tests include NFS bridge tests, because the NFS module is also built under `cfg(test)` ([module guard][nfs-test-cfg]). |
| macOS NFS, same runner | NFS-only all-target build and Clippy, alongside the all-features build above. NFS steps use `!cancelled()`, so an earlier FSKit failure does not itself prevent them from running. [Workflow][ci-nfs]. | [Job log][run-mac]: 386 library tests, six filtered with `--skip mnt::test` (the top-level mount module's tests, not `mnt::nfs` tests), `macos-mount`, eleven lifecycle entries (one is also the child-process fixture), one mount-ready test, one interrupted-read test, and ordinary pjdfstest (476 assertions reported, none failed). |

The ordinary macOS pjdfstest runs gate CI. The extra root runs select the excluded set, still apply the name/path-limit and OS filters, and publish per-file results. Their reports show **855 failed of 2,108** on FSKit and **56 failed of 2,108** on NFS; both printed `Result: FAIL` despite the successful job. The script resets the result for these informational runs and CI marks the steps `continue-on-error`. The NFS root run also sets `vfs.generic.nfs.client.idmap_ctrl=0`: with the default identity service the client's `chown` to UID 0 fails before the filesystem sees it. Treat these runs as separate baselines with separate prerequisites. [Script][mac-pj-root], [workflow][ci-root], [NFS owner/group 0 documentation][nfs-idmap], [job log][run-mac].

## Real mounts: what was exercised and what the runner needs

### Linux

- **Mount and session behavior.** The host tests exercise source-name escaping and filesystem subtype, external unmount, helper teardown/reaping, replacement and concurrent mounts. Mounted syscall tests cover cases such as `statx` birth time, `O_TMPFILE` then linking, caller IDs, and a blocked request interrupted with `EINTR` after an `EAGAIN` retry. Some return successfully without exercising the target assertion on older ABIs or without the necessary environment (e.g. idmap requires ABI 7.41 and `allow_other`; `statx` needs 7.39; tmpfile needs 7.37; the abort case needs fusectl). A test displayed as `ok` can include one of these early returns. [Mount tests][linux-mnt], [session tests][linux-session].
- **Helpers and credentials.** `fuser-tests` uses separate FUSE 2 and FUSE 3 images. It tests root `mount(2)` with the helper deliberately disabled, manual and helper-driven auto-unmount, failure with missing `user_allow_other`, multiple workers with shared/cloned FUSE FDs, and a FUSE 3 owner/root/other-user read check. The `simple` smoke creates files on the mount. The async `hello` runner builds with and without `tokio`, but `async_hello` explicitly uses `on_session_threads()` in both builds. Actual mounted Tokio filesystem execution is covered by `simple --async` in the POSIX suites. [Make targets][make-mount], [sync tests][linux-helper], [async runner][linux-async-helper], [simple smoke][simple-smoke], [async hello][async-hello], [simple dispatch][simple-dispatch].
- **POSIX suites.** The mount is backed by `simple`, with pjdfstest pinned to `d3beed6f5f15c204a8af3df2f518241931a42e94` and fuse-xfstests checked out at `fleetfs-xfs-v2026.03.20`. Both suites run the synchronous, session-thread async and owned-Tokio variants; pjdfstest reports 205 files with 2,732 assertions per variant. xfstests has separate idmapped-mount and POSIX ACL groups; retain both explicit exclusions and the runner's `Not run` records. Exclusions have different causes: runtime/resource budget, runner or kernel capability, test adapter behavior (mount options dropped), and functionality that the example or upstream does not supply. [Matrix][ci-matrix], [Make targets][make-posix], [pjdfstest image][pj-image] and [driver][pj-sh], [xfstests image][xfs-image] and [driver][xfs-sh], [pjdfstest job][run-pj-linux].
- **Host prerequisites.** Kernel FUSE and access to `/dev/fuse`; authorized direct mounting or the applicable `fusermount3`/legacy `fusermount` helper (also required for auto-unmount), and controlled users and `/etc/fuse.conf` for permission cases. Upstream Docker mount tests supply `/dev/fuse`, `SYS_ADMIN` and an unconfined AppArmor setting; the runner unloads the host's helper profile for its mount-table checks. xfstests grants additional capabilities for specific filesystem cases. The native backing-FD passthrough check expects FUSE ABI 7.40+, root in the initial user namespace and `CAP_SYS_ADMIN`; it checks backing bytes, concurrent reuse of the backing ID and filesystem-supplied stat size. [Linux requirements][linux-readme], [runner setup][ci-matrix], [container flags][make-posix], [passthrough requirements and assertions][passthrough-test], [example ABI][passthrough].

### macOS (FSKit and NFS)

- **Shared checks.** `macos-mount` starts `hello`, reads it with one and four workers, checks that the workers handle requests and that external unmount ends the process. It also checks `All`, `RootAndOwner` and `Owner` with owner, `nobody` and root reads, testing the other user first on a cold mount. `Owner` lets root through on FSKit because macFUSE's own requests appear as root; the NFS test expects refusal if the mount owner is non-root. The ACL harness requires passwordless `sudo -n -u` for test readers. Integration tests assert immediate usable `spawn_mount`, invalid and relative mountpoints, busy unmount and retry, forced cleanup on drop, external unmount, replacement-mount preservation and callback-panic cleanup. [Hello harness][mac-harness], [reader assertions][mac-readers], [ready][mac-ready], [lifecycle][mac-life].
- **FSKit prerequisites and limits.** macOS 27+, macFUSE 5.5.0+ (5.5.0 in the run), and enabled file-system extensions for the logged-in user. MFMount is loaded at mount time; no kernel extension is supported or required. CI uses a per-user extension setup script that explicitly relies on an unsupported settings interface. The README documents non-lazy explicit unmount, ignored `AutoUnmount`, limits of user ACL enforcement after caching, `noowners` hiding `chown` from callbacks and no notification support on FSKit's FUSE 7.19 path. The POSIX script excludes the cases probing FSKit's mismatched `NAME_MAX` and lack of `PATH_MAX`, plus `rmdir/12.t` (macOS 27 rejects `rmdir("..")` before either backend sees it). The cold ACL smoke does not establish warm-cache access behavior. [FSKit contract][mac-readme], [CI setup][fskit-enable], [pjdfstest filters][mac-pj-filters], [job log][run-mac].
- **NFS prerequisites and limits.** macOS 27+ and its `/sbin/mount_nfs`/NFSv4.1 kernel client; no macFUSE dependency. The server listens on a per-mount Unix socket in a directory restricted to the mounting user. The same POSIX suite runs through the NFS build of `simple`; the OS and `PATH_MAX` exclusions apply, but the FSKit-specific `NAME_MAX` exclusions do not. Additional live tests cover cancellation while mounting, the auto-unmount watcher after a killed process with a held file, and `SIGHUP` causing a held read to return `EINTR` while other calls and subsequent reads still work. That read test verifies the syscall result and mount usability; it does not assert delivery to `Filesystem::interrupt`. The server-side cancellation/dispatch checks use the simulated client. [NFS design][nfs-doc], [mount implementation][nfs-mount], [lifecycle][mac-life], [watcher test][mac-watcher], [read test][mac-intr], [simulated cancellation][nfs-abandon].

## Protocol and author workflow evidence

The common async tests send synthesized FUSE frames through a socket pair and a session, exercising negotiation, dispatch, reply encoding, handle/lifecycle and interrupt behavior. That includes direct poll/ioctl/bmap dispatch and feature-specific tests of supplied versus owned runtimes. NFS bridge tests use an in-memory filesystem and in-process FUSE transport; the NFSv4.1 tests send RPC messages directly or over a test socket. These assert what the server does with directory cookies, replay, cancellation, handles, and cache-change attributes; they cannot show how Apple's client reopens, caches or retries on a live mount. [FUSE harness][async-wire], [dispatch][async-ops], [runtime tests][async-runtime], [NFS bridge][nfs-bridge], [RPC harness][nfs-rpc], [cache-change test][nfs-notify].

| Example(s) | Author workflow and coverage |
| --- | --- |
| [`hello`][hello], [`async_hello`][async-hello], [`null`][null] | Implement a read-only `hello.txt` mount (sync or async), or mount a minimal implementation using default callbacks. CI runs `hello` on all three lanes and `async_hello` in Linux helper cases; `null` is a build/example baseline. |
| [`simple`][simple], [configuration and executor selection][simple-dispatch] | Serve a writable filesystem with separate backing and mount directories; select options including direct I/O, mount options and sync/async service. Live smoke and suite coverage uses specific flags, not every CLI option. |
| [`passthrough`][passthrough], [`passthrough_fork`][passthrough-fork] | Register backing FDs and retain backing IDs for open handles; the fork variant creates its helper before mounting and passes the session FD over a Unix socket. Linux CI exercises both. |
| [`ioctl`][ioctl], [`poll`][poll], [`poll_client`][poll-client] | Get/set the size of `fioc` via a custom `ioctl` (documented FUSE 7.11+); or mount the producer and run the nonblocking poll client from the mount directory. These standalone workflows have build and related protocol coverage; the workflow does not launch them as examples. |
| [`notify_inval_inode`][notify-inode], [`notify_inval_entry`][notify-entry] | Spawn a background clock filesystem and update contents (inode invalidation or store) or the changing filename (entry invalidation), optionally disabling notifications for comparison. `--only-expire` in the entry example is a stub. Build and notification encoding tests are distinct from visible cache effects; FSKit lacks these notifications and NFS maps supported notifications to cache invalidation rather than Linux-style data store. [Wire tests][notify-wire], [NFS cache semantics][nfs-cache]. |

## Candidate evidence for #7

1. **Track build/API and runtime separately.** Enumerate native release targets and meaningful backend × feature combinations. Include build/import checks for the Blood author API and serialization round trips for the mapped `serializable` surface; the upstream CI feature builds do not supply a dedicated serialization run. Use the actual Blood v0.0.23 toolchain and record its target and mode. Its built-in testing guide has platform targets, timeouts and tags; [the release][blood] lists Linux x86-64/arm64 and macOS arm64 archives. Archive availability alone establishes no mount compatibility.
2. **Use a mount-free protocol lane plus three live lanes.** Use representative FUSE bytes/replies, bridge RPC cases and callback traces for deterministic tests. On Linux, compare direct/legacy/FUSE 3 mount paths, permission modes, interrupts and lifecycle, and run POSIX and backing-FD checks on a kernel that advertises the required features. On supported macOS hosts, run FSKit and NFS as separate results, with explicit prerequisites, and check readiness with a real lookup, ACLs with multiple users, and teardown by mount identity. Exercise mapped async modes on both macOS backends: the current macOS mounted `hello`, lifecycle and pjdfstest jobs use synchronous filesystems; Tokio compilation and simulated requests do not substitute for those runs. [Workflow][ci-mac], [NFS steps][ci-nfs], [mounted `simple` invocation][mac-pj-filters].
3. **Fill gaps with observable comparisons.** Run the example poll, ioctl and notification workflows where supported, including appropriate unsupported outcomes. For FSKit, compare ownership/notification differences and cold versus cached ACL behavior. For NFS, compare observed callback and syscall results for delayed invalidation, read-after-unlink and last close, byte-range locks, directory cookies across reopened listings, and timeout/exit-watcher behavior. The [NFS contract][nfs-doc] documents client caching, coalesced opens, deferred unlink across users and the limitations of auto-unmount; the in-process fixtures are useful expected traces, while live coverage of these client-specific cases should be tracked individually.
4. **Report why a case did not establish parity.** Record the reference SHA, suite revision, backend, OS/kernel, negotiated ABI/capabilities, helper/privilege mode, and per-case outcome. Separate actual pass, unsupported upstream, missing environment, skipped/excluded, expected backend difference, informational failure and port/toolchain gap. Use the upstream filtered POSIX lists as a starting point, keeping the root-only failures visible. Check both syscall-visible results and filesystem-author callbacks where either alone could conceal a difference.

[pin]: https://github.com/cberner/fuser/commit/b5b0f1d681914755582087bfe8b86bf754ff6509
[blood]: https://github.com/anomalyco/blood/releases/tag/v0.0.23
[run]: https://github.com/cberner/fuser/actions/runs/51854712408
[run-linux]: https://github.com/cberner/fuser/actions/runs/51854712408/job/160315516253
[run-mount]: https://github.com/cberner/fuser/actions/runs/51854712408/job/160315516043
[run-pj-linux]: https://github.com/cberner/fuser/actions/runs/51854712408/job/160315516229
[run-xfs]: https://github.com/cberner/fuser/actions/runs/51854712408/job/160315516141
[run-xfs-async]: https://github.com/cberner/fuser/actions/runs/51854712408/job/160315516163
[run-xfs-tokio]: https://github.com/cberner/fuser/actions/runs/51854712408/job/160315516177
[run-mac]: https://github.com/cberner/fuser/actions/runs/51854712408/job/160315516082
[features]: https://github.com/cberner/fuser/blob/b5b0f1d681914755582087bfe8b86bf754ff6509/Cargo.toml#L52-L60
[serializable]: https://github.com/cberner/fuser/blob/b5b0f1d681914755582087bfe8b86bf754ff6509/src/lib.rs#L239-L287
[backends]: https://github.com/cberner/fuser/blob/b5b0f1d681914755582087bfe8b86bf754ff6509/build.rs#L10-L25
[ci-linux]: https://github.com/cberner/fuser/blob/b5b0f1d681914755582087bfe8b86bf754ff6509/.github/workflows/ci.yml#L10-L102
[ci-mac]: https://github.com/cberner/fuser/blob/b5b0f1d681914755582087bfe8b86bf754ff6509/.github/workflows/ci.yml#L104-L169
[ci-nfs]: https://github.com/cberner/fuser/blob/b5b0f1d681914755582087bfe8b86bf754ff6509/.github/workflows/ci.yml#L171-L190
[ci-root]: https://github.com/cberner/fuser/blob/b5b0f1d681914755582087bfe8b86bf754ff6509/.github/workflows/ci.yml#L192-L207
[ci-matrix]: https://github.com/cberner/fuser/blob/b5b0f1d681914755582087bfe8b86bf754ff6509/.github/workflows/ci.yml#L296-L326
[lint]: https://github.com/cberner/fuser/blob/b5b0f1d681914755582087bfe8b86bf754ff6509/Makefile#L11-L16
[make-posix]: https://github.com/cberner/fuser/blob/b5b0f1d681914755582087bfe8b86bf754ff6509/Makefile#L18-L74
[make-mount]: https://github.com/cberner/fuser/blob/b5b0f1d681914755582087bfe8b86bf754ff6509/Makefile#L76-L100
[linux-readme]: https://github.com/cberner/fuser/blob/b5b0f1d681914755582087bfe8b86bf754ff6509/README.md#L42-L58
[linux-mnt]: https://github.com/cberner/fuser/blob/b5b0f1d681914755582087bfe8b86bf754ff6509/src/mnt/mod.rs#L581-L866
[linux-session]: https://github.com/cberner/fuser/blob/b5b0f1d681914755582087bfe8b86bf754ff6509/src/session.rs#L972-L2092
[linux-helper]: https://github.com/cberner/fuser/blob/b5b0f1d681914755582087bfe8b86bf754ff6509/fuser-tests/src/commands/mount.rs#L35-L255
[linux-async-helper]: https://github.com/cberner/fuser/blob/b5b0f1d681914755582087bfe8b86bf754ff6509/fuser-tests/src/asynchronous.rs#L24-L112
[simple-smoke]: https://github.com/cberner/fuser/blob/b5b0f1d681914755582087bfe8b86bf754ff6509/fuser-tests/src/commands/simple.rs#L18-L75
[simple-dispatch]: https://github.com/cberner/fuser/blob/b5b0f1d681914755582087bfe8b86bf754ff6509/examples/simple.rs#L4249-L4313
[pj-image]: https://github.com/cberner/fuser/blob/b5b0f1d681914755582087bfe8b86bf754ff6509/pjdfs.Dockerfile#L5-L24
[pj-sh]: https://github.com/cberner/fuser/blob/b5b0f1d681914755582087bfe8b86bf754ff6509/pjdfs.sh#L13-L29
[xfs-image]: https://github.com/cberner/fuser/blob/b5b0f1d681914755582087bfe8b86bf754ff6509/xfstests.Dockerfile#L5-L37
[xfs-sh]: https://github.com/cberner/fuser/blob/b5b0f1d681914755582087bfe8b86bf754ff6509/xfstests.sh#L25-L212
[passthrough-test]: https://github.com/cberner/fuser/blob/b5b0f1d681914755582087bfe8b86bf754ff6509/tests/test_passthrough.sh#L12-L49
[mac-readme]: https://github.com/cberner/fuser/blob/b5b0f1d681914755582087bfe8b86bf754ff6509/README.md#L60-L115
[fskit-enable]: https://github.com/cberner/fuser/blob/b5b0f1d681914755582087bfe8b86bf754ff6509/tests/macos_enable_fskit.sh#L1-L37
[mac-pj-filters]: https://github.com/cberner/fuser/blob/b5b0f1d681914755582087bfe8b86bf754ff6509/tests/macos_pjdfs.sh#L37-L68
[mac-pj-root]: https://github.com/cberner/fuser/blob/b5b0f1d681914755582087bfe8b86bf754ff6509/tests/macos_pjdfs.sh#L70-L159
[mac-harness]: https://github.com/cberner/fuser/blob/b5b0f1d681914755582087bfe8b86bf754ff6509/fuser-tests/src/commands/macos_mount.rs#L22-L54
[mac-readers]: https://github.com/cberner/fuser/blob/b5b0f1d681914755582087bfe8b86bf754ff6509/fuser-tests/src/commands/macos_mount.rs#L113-L251
[mac-ready]: https://github.com/cberner/fuser/blob/b5b0f1d681914755582087bfe8b86bf754ff6509/tests/macos_mount_ready.rs#L90-L119
[mac-life]: https://github.com/cberner/fuser/blob/b5b0f1d681914755582087bfe8b86bf754ff6509/tests/macos_mount_lifecycle.rs#L163-L391
[mac-watcher]: https://github.com/cberner/fuser/blob/b5b0f1d681914755582087bfe8b86bf754ff6509/tests/macos_mount_lifecycle.rs#L394-L490
[mac-intr]: https://github.com/cberner/fuser/blob/b5b0f1d681914755582087bfe8b86bf754ff6509/tests/macos_nfs_interrupt.rs#L117-L170
[nfs-doc]: https://github.com/cberner/fuser/blob/b5b0f1d681914755582087bfe8b86bf754ff6509/docs/macos-nfs.md
[nfs-mount]: https://github.com/cberner/fuser/blob/b5b0f1d681914755582087bfe8b86bf754ff6509/src/mnt/nfs/mount.rs#L113-L175
[nfs-idmap]: https://github.com/cberner/fuser/blob/b5b0f1d681914755582087bfe8b86bf754ff6509/docs/macos-nfs.md#L332-L338
[nfs-cache]: https://github.com/cberner/fuser/blob/b5b0f1d681914755582087bfe8b86bf754ff6509/docs/macos-nfs.md#L176-L198
[nfs-test-cfg]: https://github.com/cberner/fuser/blob/b5b0f1d681914755582087bfe8b86bf754ff6509/src/mnt/mod.rs#L5-L15
[nfs-bridge]: https://github.com/cberner/fuser/blob/b5b0f1d681914755582087bfe8b86bf754ff6509/src/mnt/nfs/test.rs
[nfs-rpc]: https://github.com/cberner/fuser/blob/b5b0f1d681914755582087bfe8b86bf754ff6509/src/mnt/nfs/nfs4/test.rs
[nfs-abandon]: https://github.com/cberner/fuser/blob/b5b0f1d681914755582087bfe8b86bf754ff6509/src/mnt/nfs/nfs4/test.rs#L2690-L2800
[nfs-notify]: https://github.com/cberner/fuser/blob/b5b0f1d681914755582087bfe8b86bf754ff6509/src/mnt/nfs/nfs4/test.rs#L2840-L2874
[async-wire]: https://github.com/cberner/fuser/blob/b5b0f1d681914755582087bfe8b86bf754ff6509/src/asynchronous.rs#L4783-L4996
[async-ops]: https://github.com/cberner/fuser/blob/b5b0f1d681914755582087bfe8b86bf754ff6509/src/asynchronous.rs#L6305-L6425
[async-runtime]: https://github.com/cberner/fuser/blob/b5b0f1d681914755582087bfe8b86bf754ff6509/src/asynchronous.rs#L7007-L7129
[notify-wire]: https://github.com/cberner/fuser/blob/b5b0f1d681914755582087bfe8b86bf754ff6509/src/ll/notify.rs#L163-L303
[hello]: https://github.com/cberner/fuser/blob/b5b0f1d681914755582087bfe8b86bf754ff6509/examples/hello.rs#L245-L259
[async-hello]: https://github.com/cberner/fuser/blob/b5b0f1d681914755582087bfe8b86bf754ff6509/examples/async_hello.rs#L160-L173
[null]: https://github.com/cberner/fuser/blob/b5b0f1d681914755582087bfe8b86bf754ff6509/examples/null.rs#L15-L24
[simple]: https://github.com/cberner/fuser/blob/b5b0f1d681914755582087bfe8b86bf754ff6509/examples/simple.rs#L82-L137
[passthrough]: https://github.com/cberner/fuser/blob/b5b0f1d681914755582087bfe8b86bf754ff6509/examples/passthrough.rs
[passthrough-fork]: https://github.com/cberner/fuser/blob/b5b0f1d681914755582087bfe8b86bf754ff6509/examples/passthrough_fork.rs#L304-L382
[ioctl]: https://github.com/cberner/fuser/blob/b5b0f1d681914755582087bfe8b86bf754ff6509/examples/ioctl.rs
[poll]: https://github.com/cberner/fuser/blob/b5b0f1d681914755582087bfe8b86bf754ff6509/examples/poll.rs#L288-L384
[poll-client]: https://github.com/cberner/fuser/blob/b5b0f1d681914755582087bfe8b86bf754ff6509/examples/poll_client.rs#L20-L60
[notify-inode]: https://github.com/cberner/fuser/blob/b5b0f1d681914755582087bfe8b86bf754ff6509/examples/notify_inval_inode.rs#L213-L250
[notify-entry]: https://github.com/cberner/fuser/blob/b5b0f1d681914755582087bfe8b86bf754ff6509/examples/notify_inval_entry.rs#L166-L196
