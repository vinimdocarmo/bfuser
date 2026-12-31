# Host-suite parity runner

`run-host-suite.sh` adapts the pinned upstream Linux host/mount/simple cases
that are not already covered by the existing live tests. The privileged live
workflow binds it in two root phases: config-absent on the unmodified runner,
and config-active after backing up `/etc/fuse.conf`, appending
`user_allow_other`, and restoring the backup with an `EXIT` trap. The script
itself never edits `/etc/fuse.conf` and never updates the parity matrix.

Reference inputs: `cberner/fuser`
`b5b0f1d681914755582087bfe8b86bf754ff6509`,
`fuser-tests/src/commands/mount.rs`,
`fuser-tests/src/commands/simple.rs`,
`fuser-tests/src/unmount.rs`, `fuser-tests/src/users.rs`,
`fuser-tests/src/fuse_conf.rs`, and `fuser-tests/src/asynchronous.rs`.

## Audit of existing coverage

| Pinned upstream case | Existing bfuser coverage | New host-suite coverage |
| --- | --- | --- |
| `mount.rs` direct `run_test(Manual, Fusermount::False)` | `linux_smoke_tests.blood` direct mount and `examples/hello/smoke.sh` direct socket/options/unmount | `direct-no-helper`: forces `FUSERMOUNT_PATH=/bin/false`, reads `hello.txt`, kills the server, and manually unmounts |
| `mount.rs`/`asynchronous.rs` helper `AutoUnmount` | `linux_helper_smoke_tests.blood` helper and AutoUnmount mounts, helper reaping, and `examples/hello/smoke.sh --auto-unmount --allow-root` | `helper-auto-exit`: kills the server and waits for helper AutoUnmount; parameterized by `--helper` so both `fusermount3` and legacy `fusermount` can run |
| Legacy helper fallback (`fusermount`) | `linux_helper_tests.blood` deterministic legacy helper parsing and discovery | `legacy-helper-sync`, `legacy-helper-async`: non-root owner helper mount through legacy `fusermount` (forced with `FUSERMOUNT_PATH`), owner read, other-user denial, and external unmount through the selected legacy helper; recorded `not-verified` when the selected helper is not legacy `fusermount` |
| `mount.rs`/`asynchronous.rs` `test_no_user_allow_other` | deterministic `linux_helper_tests.blood` EACCES mapping | `no-user-allow-other-sync`, `no-user-allow-other-async`: real non-root simple helper rejection with exit code 2 and no remaining mount. Requires `user_allow_other` absent; use a disposable container only |
| `mount.rs`/`asynchronous.rs` `run_allow_root_test` | root-only `hello --auto-unmount --allow-root` smoke and deterministic caller ACL tests | `allow-root-sync`, `allow-root-async`: non-root owner helper mount; root and owner read, another user is denied; mount options carry `allow_other` |
| `mount.rs` multi-worker/cloned-FD cases | `linux_background_live_tests.blood` and example `--n-threads`/`--clone-fd` smoke | not duplicated |
| `simple.rs` touch/files smoke | `examples/simple/smoke.sh` touches `a`/`b`, exercises create/write/read/rename/unlink, and unmounts externally | not duplicated |
| `fuser` session external-fd, replacement, mount independence/recovery | `linux_entrypoint_tests.blood`, `linux_background_live_tests.blood`, `linux_adapter_tests.blood` | not duplicated |
| ACL `All` multi-user access (`SM-17`) | none live | `acl-all-helper`: non-root owner `--auto-unmount` with `user_allow_other` active; root, owner, and another user all read |

## Cases

Run `scripts/live/run-host-suite.sh --list` for the case names. The default
selection is all cases; use `--case` to bind a phase.

- `direct-no-helper`: root direct mount with the helper disabled by
  `FUSERMOUNT_PATH=/bin/false`.
- `helper-auto-exit`: root helper AutoUnmount mount; `SIGKILL` the server and
  verify the helper removes the mount.
- `legacy-helper-sync`, `legacy-helper-async`: non-root owner helper mount
  through legacy `fusermount`; owner reads `hello.txt`, another user is denied,
  and the selected helper unmounts the mount. Requires `--helper` to resolve to
  legacy `fusermount`; other helpers record `not-verified`.
- `allow-root-sync`, `allow-root-async`: non-root owner helper mount with
  `--allow-root` (RootAndOwner); root and owner read, other user is denied.
  Requires an active `user_allow_other` line in `/etc/fuse.conf` and an
  upstream-selected `fusermount3` helper.
- `acl-all-helper`: non-root owner helper mount with `--auto-unmount` (All ACL);
  root, owner, and other user all read. Requires an active `user_allow_other`.
- `no-user-allow-other-sync`, `no-user-allow-other-async`: non-root simple
  `--auto-unmount` with `user_allow_other` absent; expects exit 2 and no mount.

Missing prerequisites and `/etc/fuse.conf` mismatches are recorded as
`not-verified`, never `pass`, and make the script exit non-zero. Results and
metadata are written to `host-metadata.txt` and `host-results.tsv` under
`--log-dir`; per-case logs include mountpoint fstype, options, and reader
outcomes.

## Prerequisites and disposable container

The runner requires Linux, root, openable `/dev/fuse`, `fuse` in
`/proc/filesystems`, Blood v0.0.29, `setpriv`, `timeout`, and the three test
users `fusertest1`, `fusertest2`, and `fusertestnoallow` (overridable with
`--owner-user`, `--other-user`, and `--noallow-user`). It never edits
`/etc/fuse.conf`:

- With `user_allow_other` absent (default Ubuntu image), run the failure cases
  and the configuration-independent cases:
  `--case direct-no-helper --case helper-auto-exit --case no-user-allow-other-sync --case no-user-allow-other-async`.
- In a disposable container, add an active `user_allow_other` line to the
  container's `/etc/fuse.conf` outside this script, then run
  `--case allow-root-sync --case allow-root-async --case acl-all-helper`.
- For legacy `fusermount`, pass `--helper /path/to/fusermount`; run
  `legacy-helper-sync` and `legacy-helper-async` directly. Upstream restricts
  `allow_root_test` to `fusermount3`, so those cases record `not-verified` for a
  legacy path. The hosted live workflow extracts only the legacy `fusermount`
  binary from the Ubuntu `fuse` package into a setuid helper path without
  replacing `fusermount3`, then runs the legacy cases in a separate
  `host-legacy` step and artifact.

Container setup used for local arm64 verification mirrors the pinned upstream
Dockerfiles: privileged Ubuntu 24.04 arm64 with `/dev/fuse`, `fuse3` (and
legacy `fuse` for the legacy-helper cases), Blood v0.0.29, and users created
with `useradd -m fusertest1 fusertest2 fusertestnoallow`.
