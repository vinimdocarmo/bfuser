# Passthrough backing

A user can mount the `passthrough` example over a caller-supplied backing file and observe managed FUSE backing registration reuse and release-driven close through real mounted bytes, or mount `passthrough_fork` to exercise a separate broker process holding raw backing registrations and reusing them over the server connection channel.

## Sub-features

- `pt-managed` mounts one `passthrough` file, opens two concurrent handles that share one registered backing ID and bytes, closes on the last release, and registers a fresh ID after a later reopen.
- `pt-broker` runs a separate broker process, inherits the FUSE device descriptor, reuses one broker registration across concurrent handles, and requests a fresh broker registration after release while staying constrained to the configured backing file.
- `pt-gate` probes kernel INIT offer ABI >= 7.40 with `FUSE_PASSTHROUGH` and `FUSE_DEV_IOC_BACKING_OPEN`; absent optional support is recorded `not-applicable`, not passed.
- `pt-live-tests` runs live-tagged backing tests on Linux (`linux_backing_live_tests.blood`).

## How to get to it (user POV)

- Probe prerequisites: `scripts/live/probe-fuse-passthrough.sh [--device PATH]` (also honors `BFUSER_LIVE_DEV_FUSE`; exit `0` supported, `2` not-applicable, `1` error).
- Run `bash examples/passthrough/smoke.sh`, `bash examples/passthrough/smoke.sh --async`, or `bash examples/passthrough/smoke.sh --auto-unmount --allow-root`.
- Run `bash examples/passthrough_fork/smoke.sh`, with `--async` or `--auto-unmount --allow-root`.
- Build and run directly: `blood build bfuser_example_passthrough.main -o <path>` then `<path> --mount-point <dir> --backing-file <path>`; the backing file is required and must be caller-supplied (no `/etc/profile` fallback). See [`examples/passthrough/README.md`](../../../../examples/passthrough/README.md) and [`examples/passthrough_fork/README.md`](../../../../examples/passthrough_fork/README.md).
- Run live backing tests as root in the root live selection (`blood test --no-color --show-output --engine native --tag live --skip-tag live-unprivileged`) or the full lane `scripts/live/run-live-ci.sh --log-dir <abs-dir>`.

## Driving it with control-bfuser

Preconditions:

- `control-bfuser doctor` reports `mode=live-linux` (direct GNU/Linux host) or `mode=live-docker` (Docker lane with `prepare-docker` already run).
- GNU/Linux with `/dev/fuse` and direct mount privilege or a working fusermount helper, or the Docker lane's privileged native-architecture Linux container; `clang` or `cc` is available for the probe/smoke helper builds.
- On a Docker lane (`mode=live-docker`), insert `--runner docker` after `capture` in every live command below, for example:
  `.agents/skills/verify-bfuser/scripts/control-bfuser capture --runner docker --feature passthrough-backing --label managed -- bash examples/passthrough/smoke.sh`.
  Inside Docker the repo is `/work`, `$SCRATCH_ROOT` is `/tmp/bfuser-verify-scratch`, and `$BFUSER_VERIFY_EVIDENCE` is `/evidence`; keep backing files and scratch under container-local `/tmp`, never a macOS host bind mount.
- Probe passthrough support first: `.agents/skills/verify-bfuser/scripts/control-bfuser capture --feature passthrough-backing --label probe -- bash scripts/live/probe-fuse-passthrough.sh`.
  - Exit `0` with stdout `probe: result=supported`: proceed to smokes.
  - Exit `2` with `probe: result=unsupported` (with a `reason=...` suffix): record the passthrough paths `not-applicable` with the probe log; do not run or claim the smokes as passes.
  - Any other exit / `probe: result=error`: record `not-verified` and report the probe reason.
  - Evidence lines inspected by the hosted lane are `probe: fuse_passthrough_offered=`, `probe: backing_open=`, and `probe: result=` (the probe log also records `init_offer` and `backing_close` for diagnostics).
- Non-root `--auto-unmount`/`--allow-root` helper mounts on host GNU/Linux need active `user_allow_other` in `/etc/fuse.conf`. Use a fresh scratch root and backing file; stop and report blocked when neither host GNU/Linux nor the Docker lane is available.

- **Probe prerequisites.** Run the probe capture above. Exit `0`; output contains `probe: result=supported` (evidence includes the INIT offer/ABI and backing_open/close results).
- **Managed passthrough smoke.** Run `.agents/skills/verify-bfuser/scripts/control-bfuser capture --feature passthrough-backing --label managed -- bash examples/passthrough/smoke.sh`. Exit code `0`; output ends with `passthrough smoke passed: concurrent reuse, backing bytes, release-close reopen, external unmount`. The smoke creates a disposable non-newline backing file, checks both concurrent handles read the actual backing bytes, observes exactly one `MISS` plus one `HIT` in the server log, checks a fresh `MISS` after release, and verifies clean external unmount.
- **Managed async variant.** Run `... capture --feature passthrough-backing --label managed-async -- bash examples/passthrough/smoke.sh --async`. Exit code `0`; same `passthrough smoke passed:` line.
- **Managed AutoUnmount variant.** Run `... capture --feature passthrough-backing --label managed-auto -- bash examples/passthrough/smoke.sh --auto-unmount --allow-root`. Exit code `0`; same `passthrough smoke passed:` line through the helper `RootAndOwner` mount.
- **Broker passthrough smoke.** Run `.agents/skills/verify-bfuser/scripts/control-bfuser capture --feature passthrough-backing --label forked -- bash examples/passthrough_fork/smoke.sh`. Exit code `0`; output ends with `passthrough_fork smoke passed: separate broker process, inherited device fd, concurrent reuse, backing bytes, release-close reopen, external unmount`. The harness checks the broker is a live child process of the server, observes reuse/fresh-registration counters, verifies backing bytes, and checks the broker does not survive server exit.
- **Broker async/auto variants.** Run `... --label forked-async -- bash examples/passthrough_fork/smoke.sh --async` and `... --label forked-auto -- bash examples/passthrough_fork/smoke.sh --auto-unmount --allow-root`. Both exit `0` with the `passthrough_fork smoke passed:` line.
- **Live backing tests.** As root run `.agents/skills/verify-bfuser/scripts/control-bfuser capture --feature passthrough-backing --label live-tests -- blood test --no-color --show-output --engine native --tag live --skip-tag live-unprivileged linux_backing_live_tests.blood`. Exit code `0`; summary `failed=0` and both live backing tests pass (owned release/reuse and create-reply registration). These two tests run unconditionally in the root live selection before the probe; the probe gates only the six passthrough smoke rows.
- **Proof.** Keep the probe log, smoke `passed:` lines, server/broker logs if copied, live test summary, and mount-table absence after teardown. `not-applicable` probe evidence is a valid recorded outcome, not a pass.

## Gotchas

- Passthrough is feature-dependent: kernel ABI 7.40+, `CONFIG_FUSE_PASSTHROUGH`, `FUSE_PASSTHROUGH` offered, backing filesystem stack depth within `max_stack_depth = 2`, and working `FUSE_DEV_IOC_BACKING_OPEN`. Probe first; exit `2` is recorded `not-applicable`, never pass; exit `1` is `not-verified`/error.
- `--backing-file PATH` is required and must point to a disposable readable file; never rely on `/etc/profile` or an existing user file. The smoke and probe create disposable backing files under their temp roots.
- The broker variant uses safe descriptor inheritance rather than `SCM_RIGHTS`; do not replace it with a same-process stub when verifying the separate-broker claim.
- `--n-threads` other than `1` and `--clone-fd` are rejected for passthrough examples. `--auto-unmount`/`--allow-root` need helper `allow_other` (non-root requires `user_allow_other`).
- The six passthrough smokes are optional-not-applicable in the hosted lane and are gated separately; the rest of the lane still determines its outcome, but a skipped/absent effect is never reported as a pass.
- Do not run the examples or probe directly on macOS: they fail at link/with Linux prerequisite errors. Use `--runner docker` when `doctor` reports `mode=live-docker` and the probe reports `result=supported`; otherwise report blocked/not-applicable, never passed. Keep backing files off macOS host bind mounts (the runner's container-local `/tmp` is safe).
- Docker captures use `--rm` and a removal trap. After driving or a failed/interrupted attempt run `.agents/skills/verify-bfuser/scripts/control-bfuser cleanup` and confirm `docker ps -a --filter label=bfuser.verify=1 --format '{{.Names}} {{.Status}}'` is empty. Never run broad Docker prune commands; the cached image is removed only with `cleanup --remove-image`.
