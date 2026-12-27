---
name: verify-bfuser
description: Verify the bfuser Blood FUSE library and its runnable Filesystem example CLIs. Use for mount-free library checks and tests on any supported host, and for real /dev/fuse mount smoke tests on GNU/Linux; includes doctor preflight, evidence capture, cleanup, and feature recipes.
---

# Verify bfuser

`bfuser` is a Blood port of the Rust `fuser` userspace filesystem library for GNU/Linux. The primary surface is the Blood package API and its deterministic mount-free suite; the secondary surface is the set of runnable example filesystems (`examples/*`) that mount through Linux `/dev/fuse` and are exercised from the terminal. Read [`features/README.md`](features/README.md) for the maintained feature map and recipes.

## Launch

Run every command from the repository root (`pwd -P` must equal the checkout root). The package is pinned to Blood `0.0.25` by `workspace.blood`.

Set up an isolated verification run before driving:

```sh
RUN_ID="${BFUSER_VERIFY_RUN_ID:-$(date -u +%Y%m%dT%H%M%SZ)-$$}"
export BFUSER_VERIFY_RUN_ID="$RUN_ID"
export BFUSER_VERIFY_EVIDENCE="${BFUSER_VERIFY_EVIDENCE:-${TMPDIR:-/tmp}/bfuser-verify-evidence}"
SCRATCH_ROOT="${TMPDIR:-/tmp}/bfuser-verify-scratch-$RUN_ID"
mkdir -p "$SCRATCH_ROOT"
```

**Mount-free launch (any host, including macOS).** There is no long-lived server; launch means typecheck the workspace once and then let each drive compile and run its selected tests:

```sh
blood check
```

Ready when it prints `ok: check` with exit code `0`. `blood check` writes only the ignored `.blood/` cache. Use `BLOOD_NO_VERDICT_CACHE=1` when proof must come from fresh execution rather than cached test verdicts.

**Mount-free teardown.** No process to stop. Remove `$SCRATCH_ROOT` if this run created it and leave `$BFUSER_VERIFY_EVIDENCE` intact.

**GNU/Linux live launch.** Build the example binary once, then start one server per fresh mountpoint:

```sh
blood build bfuser_example_hello.main -o "$SCRATCH_ROOT/bfuser-example-hello"
mkdir -p "$SCRATCH_ROOT/mnt"
"$SCRATCH_ROOT/bfuser-example-hello" --mount-point "$SCRATCH_ROOT/mnt" \
    >"$SCRATCH_ROOT/server.out" 2>"$SCRATCH_ROOT/server.err" &
SERVER_PID=$!
```

Ready means the mountpoint appears in `/proc/self/mounts` with fstype `fuse`/`fuse.*` while the server process is still alive. The repo smoke scripts poll for up to 5 seconds (100 × 0.05 s); reuse that bound rather than a fixed sleep. Use a fresh mountpoint and `--data-dir` under `$SCRATCH_ROOT` for every run. Two instances are isolated when they use different mountpoints and different `--data-dir` directories; `examples/simple --data-dir` takes an exclusive lock on `DIR/.simple-state.json.lock` and refuses a second server on the same store.

**GNU/Linux live teardown.** Detach by path with `fusermount3 -u -q -z -- "$MNT"`, falling back to `fusermount -u -q -z -- "$MNT"`, then `umount -l -- "$MNT"`. Wait for the recorded `$SERVER_PID`; a clean external unmount exits `0`. Confirm the mountpoint is gone from `/proc/self/mounts`. Only if it is still alive, kill that recorded PID and wait. Never kill by process name. Live paths are unavailable on macOS/other non-Linux hosts: the smoke scripts exit `1` with `smoke: requires Linux`. Record the blocked path; do not substitute a mount-free test for it.

## Doctor

Run this read-only check first, and again whenever anything looks off:

```sh
.agents/skills/verify-bfuser/scripts/control-bfuser doctor
```

It verifies the invocation directory is the repository root, the Blood executable matches the `workspace.blood` toolchain pin (`0.0.25`), reports host OS/architecture, git revision/dirty state, and on GNU/Linux checks `/dev/fuse`, `fuse` in `/proc/filesystems`, uid, discovered helper (`FUSERMOUNT_PATH`, `fusermount3`, `fusermount`, `mount_fusefs`), and `user_allow_other` in `/etc/fuse.conf`. It prints key=value lines and finishes with `doctor: ok (mode=..., live=...)`; exit non-zero means the checkout/toolchain is not worth driving. `mode=mount-free` means only mount-free recipes are runnable; `mode=live-linux` means Linux live recipes are also available; `mode=mount-free` with `live=blocked` names the missing Linux prerequisite.

## Drive

Use the helper for every proof command so the action, stdout, stderr, exit code, and environment metadata are recorded:

```sh
.agents/skills/verify-bfuser/scripts/control-bfuser capture \
    --feature <feature-id> --label <label> -- <command...>
```

`capture` runs the command (not through a shell, so pipelines and redirections must use `-- bash -c '...'`), writes under `$BFUSER_VERIFY_EVIDENCE/$BFUSER_VERIFY_RUN_ID/<feature>/<label>.{meta,stdout,stderr,exit}`, prints the output and an `evidence=...` line, and returns the command's exit status.

Mount-free entry points are `blood check`, `blood lint`, `blood test --skip-tag live`, and targeted `blood test <test-file>` / `blood test -k <text>`. Selection/unselection is literal: `--skip-tag live` excludes live-tagged tests; Linux-only tests selected on macOS skip with `target os mismatch (requires linux)`.

GNU/Linux live entry points are the repo smoke scripts (`bash examples/<name>/smoke.sh [flags]`), the root live test selection `blood test --no-color --show-output --engine native --tag live --skip-tag live-unprivileged`, the unprivileged selection `blood test --no-color --show-output --engine native --tag live-unprivileged`, the full lanes `scripts/live/run-live-ci.sh --log-dir <abs-dir>` and `scripts/live/run-live-ci-unprivileged.sh --log-dir <abs-dir>`, and the passthrough probe `scripts/live/probe-fuse-passthrough.sh`. The feature files give the exact feature-level commands, flags, and expected results.

## Evidence

- Exercise the real user path. Mount-free tests must call the real protocol/session/example code through the repo's public tests; live proof must use a real `/dev/fuse` mount through an example binary or smoke script. Do not present a callback stub or a mount-free encoding test as proof of a live kernel effect.
- Capture the action and the resulting state, not only the final screen. Mount-free proof includes the command, output, exit code `0`, and summary with `failed=0` and `refused=0` (and on GNU/Linux `skipped=0` for the full suite). Live proof includes the mounted entry or smoke assertions for user-visible bytes/listings/stats, server exit status `0`, and absence of the mountpoint after teardown; include the smoke script's `passed:` line and any captured server logs.
- Verify side effects alongside what is visible. Persistence proof requires checking the disposable data directory (snapshot/lock/content files) and reading values back after unmount/remount, not only a successful write. Notifier/no-notify proof must check the mount-side cache/content behavior, not merely the server exit status. `--data-dir` is not a dry run.
- Dry-run/planning modes exist: `scripts/live/run-pjdfstest.sh --check`, `scripts/live/run-xfstests.sh --check`, and `scripts/live/run-host-suite.sh --list` validate inputs and print plans; they never count as a pass. `--tag live` on a host without `/dev/fuse` must be reported as blocked/skipped, never passed.
- Do not weaken a journey to make it pass. Report an unreachable entry point with the attempted command and unmet precondition (for example `mode=mount-free`, missing `/dev/fuse`, no helper, or missing `user_allow_other`).
- Proof artifacts go to `$BFUSER_VERIFY_EVIDENCE/$BFUSER_VERIFY_RUN_ID/` (default `${TMPDIR:-/tmp}/bfuser-verify-evidence`), named after the feature and label. Record the feature ID, entry point, host mode, and run ID with every proof. Full live-lane logs under their `--log-dir` are evidence too; keep them.

## Cleanup

- Mount-free runs start no server; remove only `$SCRATCH_ROOT` and keep `$BFUSER_VERIFY_EVIDENCE`.
- For live runs, unmount only the mountpoint this run created using the path-specific unmount fallback above, wait for the recorded server PID, kill only that PID if still alive, and confirm `/proc/self/mounts` no longer lists the mountpoint before deleting `$SCRATCH_ROOT`. If a mount remains, leave the scratch tree in place and report it; never recursively remove a mounted directory.
- Repo smoke scripts create their own temporary directory and clean it with an `EXIT` trap; their output captured by `control-bfuser capture` survives that cleanup. Do not run repo-wide `umount -a`, `pkill`, or `killall`, and never tear down mounts or processes started by someone else.
- After cleanup confirm evidence survives:

```sh
ls -la "$BFUSER_VERIFY_EVIDENCE/$BFUSER_VERIFY_RUN_ID"
```

## Helpers

- `.agents/skills/verify-bfuser/scripts/control-bfuser doctor` — read-only preflight described above.
- `.agents/skills/verify-bfuser/scripts/control-bfuser capture --feature ID --label NAME -- COMMAND [ARGS...]` — run and record evidence; invocation and environment setup are shown in **Launch** and **Drive**.
- Feature recipes live in [`features/README.md`](features/README.md), [`features/mount-free-suite.md`](features/mount-free-suite.md), [`features/example-filesystems.md`](features/example-filesystems.md), [`features/simple-persistence.md`](features/simple-persistence.md), [`features/kernel-effects.md`](features/kernel-effects.md), and [`features/passthrough-backing.md`](features/passthrough-backing.md).
