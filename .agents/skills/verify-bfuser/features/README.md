# bfuser verification map

This directory is the maintained source for verifying the user-facing behavior of `bfuser` and its runnable example filesystems. Read the index before driving the checkout, then use the matching feature file as the recipe.

## Baseline preconditions

- Run from the repository root of a `bfuser` checkout.
- Blood `0.0.29` is on `PATH`; `workspace.blood` pins the same toolchain.
- Run `.agents/skills/verify-bfuser/scripts/control-bfuser doctor` and require exit `0`. `mode=mount-free` permits only mount-free recipes; `mode=live-linux` permits direct GNU/Linux live mounts; `mode=live-docker` permits live mounts through the Docker lane. `live=docker-image-missing` means run `.agents/skills/verify-bfuser/scripts/control-bfuser prepare-docker` once; `live=blocked`/`live=unavailable` names the missing prerequisite.
- Set `BFUSER_VERIFY_RUN_ID` and `BFUSER_VERIFY_EVIDENCE` for the run as shown in `.agents/skills/verify-bfuser/SKILL.md` (default evidence root is `${TMPDIR:-/tmp}/bfuser-verify-evidence`). `SCRATCH_ROOT="${TMPDIR:-/tmp}/bfuser-verify-scratch-$BFUSER_VERIFY_RUN_ID"` is for host-live recipes only; create it lazily and remove it with `cleanup`. Docker-live runs use container-local `/tmp/bfuser-verify-scratch` and `/tmp` and leave no host scratch.
- Never drive a mountpoint, data directory, or server that was not started by this verification run. Use a fresh mountpoint and a fresh `--data-dir` per run; `examples/simple --data-dir` takes an exclusive lock on one store and refuses a second server on it.
- Mount-free recipes work on hosts where Blood runs (including macOS arm64). Live recipes run directly on GNU/Linux with `/dev/fuse` and either direct mount privilege or a usable `fusermount3`/`fusermount` helper, or on macOS through the prepared Docker lane (`mode=live-docker`, `--runner docker`). Never report a live entry point as verified via a mount-free test.

## Driving conventions

- Start every recipe from the baseline state unless its preconditions say otherwise.
- Treat every command as literal and run it from the repository root. Keep quoted paths, flags, and arguments unchanged.
- Capture proof through `.agents/skills/verify-bfuser/scripts/control-bfuser capture --feature <id> --label <name> -- <command...>`. Use `-- bash -c '...'` for pipelines, redirections, or multi-command scenarios.
- On a Docker lane (`mode=live-docker`), insert `--runner docker` immediately after `capture` for every live recipe; mount-free recipes stay on the host runner. `prepare-docker` builds/reuses the cached image once, never per run.
- Prefer the repo's maintained harnesses first: `blood` commands for mount-free tests, `bash examples/<name>/smoke.sh` for live example mounts, and `scripts/live/*.sh` for live lanes and probes.
- Use `--tag live` only on GNU/Linux (host or Docker Linux container); use `--tag live-unprivileged` only as a non-root user with a helper on a host or CI (the default Docker runner is root). On other hosts report the live path as blocked with the attempted command and precondition.
- Keep evidence under `$BFUSER_VERIFY_EVIDENCE/$BFUSER_VERIFY_RUN_ID/`; it survives cleanup and is never deleted by teardown. In the Docker runner this path is mounted at `/evidence` and exported as `$BFUSER_VERIFY_EVIDENCE`.
- After driving (and after failed/interrupted attempts), run `.agents/skills/verify-bfuser/scripts/control-bfuser cleanup` and confirm `docker ps -a --filter label=bfuser.verify=1 --format '{{.Names}} {{.Status}}'` shows no verification containers. The cached image is the only persistent Docker artifact; remove its exact tag with `cleanup --remove-image` when done if desired. Never use broad Docker prune commands on a shared daemon.

## Proof and skip reporting

- Mount-free proof includes the command, stdout/stderr, exit code `0`, and summary showing `failed=0` and `refused=0`. On GNU/Linux the full mount-free suite must also show `skipped=0`; on macOS Linux-only tests may appear as `skipped ... target os mismatch (requires linux)` and are reported as skipped, not passed.
- Live proof includes the user action and resulting state (mounted entry, file bytes, listing, stats, ioctl/poll/notify effect), the smoke script's `passed:` line or live test result, clean server exit, and absence of the mount from the mount table after teardown.
- Mutation/persistence proof includes a second read-only view of the stored value or a remount readback, not only a success status.
- Planner/dry-run modes (`--check`, `--list`) never count as a pass. Missing prerequisites (`/dev/fuse`, helper, privilege, `user_allow_other`, Docker daemon/image, passthrough support) are recorded as blocked/not-applicable, never as a pass.
- Record the feature ID, entry point, host mode, runner (`host` or `docker`), and run ID with every artifact. Report an unreachable bullet with its attempted command and unmet precondition.

## Feature entry contract

Each feature file starts with an H1 title and one paragraph describing the user-visible behavior. It then uses exactly four H2 sections in this order.

1. `Sub-features` lists short IDs with one line for each behavior.
2. `How to get to it (user POV)` lists every user entry point.
3. `Driving it with control-bfuser` starts with `Preconditions:` and pairs each user action with an exact command and observable result.
4. `Gotchas` lists traps that can waste or invalidate a verification run.

## Features

- [Mount-free library suite](./mount-free-suite.md) covers typecheck, lint, protocol/session/callback/simulation tests, zero-allocation budget proofs, the mechanical TigerStyle checker, and example CLI parsing on any host.
- [Runnable example filesystems](./example-filesystems.md) covers hello, async_hello, and null mounts, worker flags, AutoUnmount, and external teardown on GNU/Linux or the Docker lane.
- [Simple filesystem persistence](./simple-persistence.md) covers simple mount operations, durable `--data-dir` snapshots and locking, symlinks, and hard links.
- [Kernel effects](./kernel-effects.md) covers restricted ioctl, poll wakeup/client, and inode/entry notification examples and live tests.
- [Passthrough backing](./passthrough-backing.md) covers managed and broker-owned FUSE backing passthrough, including the kernel/device prerequisite probe.
