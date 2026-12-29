---
name: verify-bfuser
description: Verify the bfuser Blood FUSE library and its runnable Filesystem example CLIs. Use for mount-free library checks and tests on any supported host, for real /dev/fuse mount smoke tests on GNU/Linux, and for the same live mounts through a disposable privileged Docker container on macOS; includes doctor preflight, evidence capture, cleanup, and feature recipes.
---

# Verify bfuser

`bfuser` is a Blood port of the Rust `fuser` userspace filesystem library for GNU/Linux. The primary surface is the Blood package API and its deterministic mount-free suite; the secondary surface is the set of runnable example filesystems (`examples/*`) that mount through Linux `/dev/fuse` and are exercised from the terminal. On GNU/Linux, live recipes run directly on the host. On macOS, the same live recipes run through a disposable privileged native-architecture Linux Docker container, so real `/dev/fuse` mounts and kernel effects are still observable. Read [`features/README.md`](features/README.md) for the maintained feature map and recipes.

## Launch

Run every command from the repository root (`pwd -P` must equal the checkout root). The package is pinned to Blood `0.0.26` by `workspace.blood`.

Set up an isolated verification run before driving:

```sh
RUN_ID="${BFUSER_VERIFY_RUN_ID:-$(date -u +%Y%m%dT%H%M%SZ)-$$}"
export BFUSER_VERIFY_RUN_ID="$RUN_ID"
export BFUSER_VERIFY_EVIDENCE="${BFUSER_VERIFY_EVIDENCE:-${TMPDIR:-/tmp}/bfuser-verify-evidence}"
SCRATCH_ROOT="${TMPDIR:-/tmp}/bfuser-verify-scratch-$RUN_ID"
```

Do not create `$SCRATCH_ROOT` unless a host-live recipe needs it; Docker-live runs use container-local `/tmp/bfuser-verify-scratch` and leave no host scratch directory. Evidence is written under `$BFUSER_VERIFY_EVIDENCE/$RUN_ID/` and kept by cleanup.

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

**GNU/Linux live teardown.** Detach by path with `fusermount3 -u -q -z -- "$MNT"`, falling back to `fusermount -u -q -z -- "$MNT"`, then `umount -l -- "$MNT"`. Wait for the recorded `$SERVER_PID`; a clean external unmount exits `0`. Confirm the mountpoint is gone from `/proc/self/mounts`. Only if it is still alive, kill that recorded PID and wait. Never kill by process name.

**Docker live launch (macOS and other non-Linux hosts).** The Docker lane needs a reachable Docker daemon whose server is native `linux/arm64` (or `linux/amd64` on an x86-64 host), plus one cached toolchain image. Prepare the image once per toolchain/architecture; later runs reuse it instead of rebuilding:

```sh
.agents/skills/verify-bfuser/scripts/control-bfuser prepare-docker
```

`prepare-docker` is idempotent: when `bfuser-verify-toolchain:0.0.26-<arch>` is present it prints `state=present (reused)` and does nothing. Use `--rebuild` only when the Dockerfile or pinned Blood asset changes. The image is built from [`docker/Dockerfile`](docker/Dockerfile) with the checksum-verified Blood `0.0.26` asset, `clang`, `fuse3`, and the host-suite test users. `doctor` must then report `mode=live-docker`.

Each live drive runs the normal repo command unchanged inside a disposable privileged container:

```sh
.agents/skills/verify-bfuser/scripts/control-bfuser capture --runner docker \
    --feature example-filesystems --label hello-docker -- bash examples/hello/smoke.sh
```

The runner uses `--rm --privileged --platform linux/<arch>` with unique container labels (`bfuser.verify=1`, `bfuser.verify.run=$BFUSER_VERIFY_RUN_ID`). The repository is bind-mounted at `/work`; the evidence root is bind-mounted at `/evidence`; `SCRATCH_ROOT=/tmp/bfuser-verify-scratch` and `TMPDIR=/tmp` are container-local. Mounts and scratch live inside the container and disappear with it; `capture` removes the container on exit and via its trap. Ready and teardown checks are the same as the host-live recipes because the smoke scripts run against a real `/dev/fuse` mount inside the container.

**Docker isolation and limits.** Each run gets its own container name, mount namespace, and container-local scratch. Never bind `--data-dir`, passthrough backing files, or smoke temp roots to a macOS host mount: use container-local `/tmp` (the wrapper already sets this). The Docker runner starts as root and covers the root live lane; run `live-unprivileged` and other non-root helper checks as an actual non-root Linux user on a host or CI, not through this default container. The Docker lane verifies the Docker daemon's LinuxKit kernel on the host architecture; record its kernel/ABI limitations as environment limits and do not claim x86-64 parity from an arm64 Mac. If Docker is unavailable or the image is missing, report the live path blocked; do not substitute mount-free tests.

## Doctor

Run this read-only check first, and again whenever anything looks off:

```sh
.agents/skills/verify-bfuser/scripts/control-bfuser doctor
```

It verifies the invocation directory is the repository root, the Blood executable matches the `workspace.blood` toolchain pin (`0.0.26`), and reports host OS/architecture and git revision/dirty state. On GNU/Linux it checks `/dev/fuse`, `fuse` in `/proc/filesystems`, uid, discovered helper (`FUSERMOUNT_PATH`, `fusermount3`, `fusermount`, `mount_fusefs`), and `user_allow_other` in `/etc/fuse.conf`. On non-Linux hosts it checks the Docker daemon, server OS/architecture/kernel, the cached verification image, runs a `--rm` privileged probe container for `/dev/fuse`, `fuse` in `/proc/filesystems`, a mount helper, and the pinned Blood version, and reports leftover verification containers.

It prints key=value lines and finishes with `doctor: ok (mode=..., live=...)`; exit non-zero means the checkout/toolchain is not worth driving. `mode=live-linux` means host GNU/Linux live recipes are available; `mode=live-docker` means the Docker live lane is ready (mount-free recipes also work); `mode=mount-free` with `live=docker-image-missing` means run `prepare-docker`; `mode=mount-free` with `live=blocked` or `live=unavailable` names the missing live prerequisite. `doctor` itself builds nothing and leaves no container behind.

## Drive

Use the helper for every proof command so the action, stdout, stderr, exit code, and environment metadata are recorded:

```sh
.agents/skills/verify-bfuser/scripts/control-bfuser capture [--runner host|docker] \
    --feature <feature-id> --label <label> -- <command...>
```

The default runner is `host`. `--runner docker` runs the command inside the disposable Linux container described in **Launch**; on macOS use it for every live recipe, including smoke scripts, live tests, full live lanes, and the passthrough probe. Mount-free commands stay on the host runner. Inside the Docker runner the repo is `/work`, `$BFUSER_VERIFY_EVIDENCE` is `/evidence` (mapped to the host evidence root), and `$SCRATCH_ROOT` is `/tmp/bfuser-verify-scratch`. `capture` runs the command (not through a shell, so pipelines and redirections must use `-- bash -c '...'`), writes under `$BFUSER_VERIFY_EVIDENCE/$BFUSER_VERIFY_RUN_ID/<feature>/<label>.{meta,stdout,stderr,exit}` on the host, prints the output and an `evidence=...` line, and returns the command's exit status.

Mount-free entry points are `blood check`, `blood lint`, `blood test --skip-tag live`, targeted `blood test <test-file>` / `blood test -k <text>`, and the mechanical TigerStyle checker `python3 scripts/check-tigerstyle.py --self-test` plus `python3 scripts/check-tigerstyle.py`. Selection/unselection is literal: `--skip-tag live` excludes live-tagged tests; Linux-only tests selected on macOS skip with `target os mismatch (requires linux)`.

GNU/Linux live entry points are the repo smoke scripts (`bash examples/<name>/smoke.sh [flags]`), the root live test selection `blood test --no-color --show-output --engine native --tag live --skip-tag live-unprivileged`, the unprivileged selection `blood test --no-color --show-output --engine native --tag live-unprivileged`, the full lanes `scripts/live/run-live-ci.sh --log-dir <abs-dir>` and `scripts/live/run-live-ci-unprivileged.sh --log-dir <abs-dir>`, and the passthrough probe `scripts/live/probe-fuse-passthrough.sh`. The feature files give the exact feature-level commands, flags, and expected results; on a Docker lane insert `--runner docker` after `capture`.

## Evidence

- Exercise the real user path. Mount-free tests must call the real protocol/session/example code through the repo's public tests; live proof must use a real `/dev/fuse` mount through an example binary or smoke script, whether on host GNU/Linux or in the Docker lane's Linux container. Do not present a callback stub or a mount-free encoding test as proof of a live kernel effect.
- Capture the action and the resulting state, not only the final screen. Mount-free proof includes the command, output, exit code `0`, and summary with `failed=0` and `refused=0` (and on GNU/Linux `skipped=0` for the full suite). Live proof includes the mounted entry or smoke assertions for user-visible bytes/listings/stats, server exit status `0`, and absence of the mountpoint after teardown; include the smoke script's `passed:` line and any captured server logs.
- Verify side effects alongside what is visible. Persistence proof requires checking the disposable data directory (snapshot/lock/content files) and reading values back after unmount/remount, not only a successful write. Notifier/no-notify proof must check the mount-side cache/content behavior, not merely the server exit status. `--data-dir` is not a dry run.
- Dry-run/planning modes exist: `scripts/live/run-pjdfstest.sh --check`, `scripts/live/run-xfstests.sh --check`, and `scripts/live/run-host-suite.sh --list` validate inputs and print plans; they never count as a pass. `--tag live` on a host without `/dev/fuse` must be reported as blocked/skipped, never passed.
- Do not weaken a journey to make it pass. Report an unreachable entry point with the attempted command and unmet precondition (for example `mode=mount-free`, missing `/dev/fuse`, no helper, missing Docker image, or missing `user_allow_other`).
- Proof artifacts go to `$BFUSER_VERIFY_EVIDENCE/$BFUSER_VERIFY_RUN_ID/` (default `${TMPDIR:-/tmp}/bfuser-verify-evidence`), named after the feature and label. Record the feature ID, entry point, host mode, runner (`host` or `docker`), and run ID with every proof. Docker `.meta` files include the image, platform, and container name. Full live-lane logs under their `--log-dir` are evidence too; keep them.

## Cleanup

- Mount-free runs start no server; remove only `$SCRATCH_ROOT` if this run created it and keep `$BFUSER_VERIFY_EVIDENCE`.
- Repo smoke scripts create their own temporary directory and clean it via an `EXIT` trap; `control-bfuser capture` records proof outside that directory.
- Docker captures use `--rm` and a trap that removes the container by name on exit. After any Docker run, run the cleanup helper to remove this run's labelled containers and host scratch and to report leftovers:

```sh
.agents/skills/verify-bfuser/scripts/control-bfuser cleanup
docker ps -a --filter label=bfuser.verify=1 --format '{{.Names}} {{.Status}}'
```

`cleanup` removes only containers labelled `bfuser.verify.run=$BFUSER_VERIFY_RUN_ID` (use `--run-id ID` for a crashed prior run) and the default host scratch directory `${TMPDIR:-/tmp}/bfuser-verify-scratch-$RUN_ID` if present and not a mountpoint. The `docker ps` check should report no containers; if a leftover is yours, remove that exact container/run, never broad daemon resources. Because the Docker daemon may be shared with unrelated work, **never** run `docker system prune`, `docker container prune`, `docker image prune -a`, `docker volume prune`, or kill/remove containers/images you did not create.
- The cached toolchain image `bfuser-verify-toolchain:0.0.26-<arch>` is intentionally reused across runs (no per-run image build). Keep it while verifying; remove only its exact tag with `.agents/skills/verify-bfuser/scripts/control-bfuser cleanup --remove-image`, or `docker image rm bfuser-verify-toolchain:0.0.26-<arch>`, when you are done and no other verification is using it. Do not prune the shared builder cache. If a pin changes, remove the old exact image tag rather than leaving obsolete tags behind.
- For host-live runs, unmount only the mountpoint this run created using the path-specific unmount fallback above, wait for the recorded server PID, kill only that PID if still alive, and confirm `/proc/self/mounts` no longer lists the mountpoint before deleting `$SCRATCH_ROOT`. If a mount remains, leave the scratch tree in place and report it; never recursively remove a mounted directory.
- Never run `umount -a`, `pkill`, or `killall`, and never tear down mounts, containers, or processes started by someone else. Evidence is kept by cleanup; delete older evidence run directories explicitly only after you no longer need the proof. Confirm current evidence survives:

```sh
ls -la "$BFUSER_VERIFY_EVIDENCE/$BFUSER_VERIFY_RUN_ID"
```

## Helpers

- `.agents/skills/verify-bfuser/scripts/control-bfuser doctor` — read-only preflight described above.
- `.agents/skills/verify-bfuser/scripts/control-bfuser prepare-docker [--rebuild]` — build or reuse the cached native-architecture verification image.
- `.agents/skills/verify-bfuser/scripts/control-bfuser capture [--runner host|docker] --feature ID --label NAME -- COMMAND [ARGS...]` — run and record evidence; invocation and environment setup are shown in **Launch** and **Drive**.
- `.agents/skills/verify-bfuser/scripts/control-bfuser cleanup [--run-id ID] [--remove-image]` — remove only this run's verification containers and host scratch; optionally remove the exact cached image tag.
- [`docker/Dockerfile`](docker/Dockerfile) — pinned Ubuntu 24.04 + checksum-verified Blood `0.0.26` + `fuse3`/`clang`/test-user image built by `prepare-docker`.
- Feature recipes live in [`features/README.md`](features/README.md), [`features/mount-free-suite.md`](features/mount-free-suite.md), [`features/example-filesystems.md`](features/example-filesystems.md), [`features/simple-persistence.md`](features/simple-persistence.md), [`features/kernel-effects.md`](features/kernel-effects.md), and [`features/passthrough-backing.md`](features/passthrough-backing.md).
