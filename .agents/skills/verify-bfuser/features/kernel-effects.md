# Kernel effects

A user can mount the effect examples on GNU/Linux and observe real kernel-visible behavior: restricted `ioctl` growth/shrink of `fioc`, `poll(2)` readiness woken by producer notifications, a clock file refreshing through inode invalidation/store, and a timestamp filename refreshing or expiring through entry invalidation/expiry, including `--no-notify` modes.

## Sub-features

- `fx-ioctl` validates restricted `FIOC_GET_SIZE`/`FIOC_SET_SIZE` on `fioc`, fixed zero attribute size EOF behavior, unknown command `EINVAL`, and non-file `EINVAL`.
- `fx-poll` exposes sixteen `0`-`F` files, wakes stored poll handles through the producer, and drives the Linux `poll(2)` client for sixteen iterations.
- `fx-poll-client` runs the nonblocking `poll_client` runner over sixteen regular files with no mount.
- `fx-inval-inode` refreshes `current_time` through invalidation or `--notify-store`; `--no-notify` keeps content readable without notification.
- `fx-inval-entry` refreshes `Time_is_<timestamp>` through invalidation or `--only-expire`; `--no-notify` keeps the cached entry visible.
- `fx-notifier-rest` runs live-tagged delete invalidation, `inc_epoch`, prune/forget, and high-bit resend tests with kernel ABI/capability gates.
- `fx-live-tests` runs the root live-tagged notifier/backing/transport/background/helper/Linux-smoke tests through the native Blood test engine.

## How to get to it (user POV)

- Run `bash examples/ioctl/smoke.sh` or `bash examples/ioctl/smoke.sh --auto-unmount`.
- Run `bash examples/poll_client/smoke.sh` (regular files, Linux `poll(2)`).
- Run `bash examples/poll/smoke.sh` or `bash examples/poll/smoke.sh --auto-unmount`.
- Run `bash examples/notify_inval_inode/smoke.sh` with no flags for invalidation, `--notify-store` for store, `--no-notify` for the disabled-notification path, or `--auto-unmount --notify-store` for a helper mount.
- Run `bash examples/notify_inval_entry/smoke.sh` with no flags for invalidation, `--only-expire` for expiry, `--no-notify` to retain the old cached entry until its TTL, or `--auto-unmount --only-expire` for a helper mount.
- Both example binaries accept `--update-interval SECONDS` (default `1.0`); the entry binary also accepts `--timeout SECONDS` for the entry TTL (default `5.0`). The smoke scripts forward these flags to the binaries, but the observation waits are fixed. Use the default timings in the smoke recipes.
- Run live tests as root: `blood test --no-color --show-output --engine native --tag live --skip-tag live-unprivileged`; unprivileged helper case: `blood test --no-color --show-output --engine native --tag live-unprivileged`.
- Run the full root live lane: `scripts/live/run-live-ci.sh --log-dir <abs-dir>`.

## Driving it with control-bfuser

Preconditions:

- `control-bfuser doctor` reports `mode=live-linux` (direct GNU/Linux host) or `mode=live-docker` (Docker lane with `prepare-docker` already run).
- GNU/Linux with `/dev/fuse` and direct mount privilege or a working fusermount helper, or the Docker lane's privileged native-architecture Linux container; `clang` or `cc` is available (the ioctl smoke builds a disposable C client, the passthrough probe builds a C helper, and the bfuser package builds `native/linux_writev.c`; the poll client itself is a Blood FFI package).
- On a Docker lane (`mode=live-docker`), insert `--runner docker` after `capture` in every live command below, for example:
  `.agents/skills/verify-bfuser/scripts/control-bfuser capture --runner docker --feature kernel-effects --label ioctl -- bash examples/ioctl/smoke.sh`.
  Inside Docker the repo is `/work`, `$SCRATCH_ROOT` is `/tmp/bfuser-verify-scratch`, and `$BFUSER_VERIFY_EVIDENCE` is `/evidence`.
- Non-root `--auto-unmount` mounts on host GNU/Linux need active `user_allow_other` in `/etc/fuse.conf`.
- Use a fresh disposable scratch root; stop and report these live entry points blocked when neither host GNU/Linux nor the Docker lane is available.

- **Restricted ioctl smoke.** Run `.agents/skills/verify-bfuser/scripts/control-bfuser capture --feature kernel-effects --label ioctl -- bash examples/ioctl/smoke.sh`. Exit code `0`; output ends with `ioctl smoke passed: GET_SIZE, SET_SIZE grow/shrink, fixed zero attr size, unknown command EINVAL, non-file EINVAL, external unmount`. Capture `--auto-unmount` as a second label.
- **Poll client smoke.** Run `.agents/skills/verify-bfuser/scripts/control-bfuser capture --feature kernel-effects --label poll-client -- bash examples/poll_client/smoke.sh`. Exit code `0`; output ends with `poll_client smoke passed: 16 regular-file slots polled and read in nonblocking mode`.
- **Poll mount smoke.** Run `.agents/skills/verify-bfuser/scripts/control-bfuser capture --feature kernel-effects --label poll -- bash examples/poll/smoke.sh`. Exit code `0`; output ends with `poll smoke passed: 16 files, producer poll notifications, Linux poll_client 16 iterations, external unmount`. Capture `--auto-unmount` as a second label.
- **Inode invalidation smoke.** Run `.agents/skills/verify-bfuser/scripts/control-bfuser capture --feature kernel-effects --label notify-inode -- bash examples/notify_inval_inode/smoke.sh`. Exit code `0`; output ends with `notify_inval_inode smoke passed: clock refresh, lookup-gated notification, external unmount`. The harness reads `current_time` twice with a fixed 1.6-second sleep between reads and checks for changed content and no `notification failed` line in server stderr.
- **Inode store mode.** Run `.agents/skills/verify-bfuser/scripts/control-bfuser capture --feature kernel-effects --label notify-inode-store -- bash examples/notify_inval_inode/smoke.sh --notify-store`. Exit code `0`; same `clock refresh, lookup-gated notification` pass line, using the store notification.
- **Inode helper mount.** Run `.agents/skills/verify-bfuser/scripts/control-bfuser capture --feature kernel-effects --label notify-inode-auto-store -- bash examples/notify_inval_inode/smoke.sh --auto-unmount --notify-store`. Exit code `0`; same store-mode pass line after a helper mount.
- **Inode no-notify mode.** Run `.agents/skills/verify-bfuser/scripts/control-bfuser capture --feature kernel-effects --label notify-inode-no-notify -- bash examples/notify_inval_inode/smoke.sh --no-notify`. Exit code `0`; output ends with `notify_inval_inode smoke passed: no-notify content readable, external unmount`. Both reads must be readable clock content; the script does not compare them for equality or inequality.
- **Entry invalidation smoke.** Run `.agents/skills/verify-bfuser/scripts/control-bfuser capture --feature kernel-effects --label notify-entry -- bash examples/notify_inval_entry/smoke.sh`. Exit code `0`; output ends with `notify_inval_entry smoke passed: entry refresh, lookup-gated notification, external unmount`. The harness resolves a timestamp entry, sleeps for 1.6 seconds, checks for a different resolvable name, and checks that the original cached name no longer resolves. Each lookup can retry up to 20 times with 0.1-second sleeps.
- **Entry expire mode.** Run `.agents/skills/verify-bfuser/scripts/control-bfuser capture --feature kernel-effects --label notify-entry-expire -- bash examples/notify_inval_entry/smoke.sh --only-expire`. Exit code `0`; same `entry refresh, lookup-gated notification` pass line. Kernel offer `FUSE_HAS_EXPIRE_ONLY` is required; without it expiry propagates `ENOTSUP`.
- **Entry helper mount.** Run `.agents/skills/verify-bfuser/scripts/control-bfuser capture --feature kernel-effects --label notify-entry-auto-expire -- bash examples/notify_inval_entry/smoke.sh --auto-unmount --only-expire`. Exit code `0`; same expire-mode pass line after a helper mount.
- **Entry no-notify mode.** Run `.agents/skills/verify-bfuser/scripts/control-bfuser capture --feature kernel-effects --label notify-entry-no-notify -- bash examples/notify_inval_entry/smoke.sh --no-notify`. Exit code `0`; output ends with `notify_inval_entry smoke passed: no-notify cached entry, external unmount`. The new name must appear and the original cached name must still resolve.
- **Root live tests.** As root, run `.agents/skills/verify-bfuser/scripts/control-bfuser capture --feature kernel-effects --label live-tests -- blood test --no-color --show-output --engine native --tag live --skip-tag live-unprivileged`. A complete pass exits `0` with `failed=0`, `refused=0`, `skipped=0`, and a nonzero passed count. Use the `--show-output` ABI diagnostics to identify any kernel-gated skips.
- **Full lane (optional).** As root, run `.agents/skills/verify-bfuser/scripts/control-bfuser capture --feature kernel-effects --label live-ci -- bash -c 'scripts/live/run-live-ci.sh --log-dir "$BFUSER_VERIFY_EVIDENCE/$BFUSER_VERIFY_RUN_ID/kernel-effects/live-ci"'`. Keep `results.tsv`, `metadata.txt`, and per-command logs as evidence. Use `scripts/live/run-live-ci-unprivileged.sh` only as a real non-root user with a helper.
- **Proof.** Capture the smoke `passed:` line, live test summary, mount table evidence from the harness assertions, server exit/no-remnant status, and any notifier diagnostics. Mount-free notifier tests only prove frame encoding/gating; they are not proof of live wakeup/refresh.

## Gotchas

- Live effects need a real kernel mount; mount-free notifier/poll/ioctl tests do not demonstrate kernel-visible wakeup, invalidation, or ioctl delivery. Never report them as live proof.
- `notify_inval_inode --no-notify` still refreshes content over time; the check is behavior/readability without the notification path. `notify_inval_entry --no-notify` expects the old cached entry to remain, the opposite of the notified modes.
- A long update interval can leave clock data unchanged during the smoke's 1.6-second sleep. A shorter entry TTL can let the original entry expire independently of notification. For custom timings, drive the binary directly and choose an observation window that separates a background update from the entry TTL.
- `--only-expire` requires kernel `FUSE_HAS_EXPIRE_ONLY`; otherwise expiry returns `ENOTSUP` instead of acting as a no-op.
- The notifier-rest live tests skip when the kernel lacks the required offer: ABI below 7.44 for `inc_epoch`, below 7.45 for `prune`, or missing `FUSE_HAS_RESEND` for resend. On such kernels the root live summary can report skips; the hosted lane records that row `not-verified`, and a skip is never a pass.
- `poll_client/smoke.sh` needs Linux and a C compiler and creates its own temporary regular files; it does not mount a filesystem. The real mount poll integration is `examples/poll/smoke.sh`.
- Smoke scripts self-clean temp roots; capture proof before cleanup. Never kill servers by name or unmount paths this run did not create.
- On macOS a direct host run exits `requires Linux` and live tests skip with target OS mismatch. Use `--runner docker` when `doctor` reports `mode=live-docker`; otherwise report blocked, never passed. The Docker runner starts as root, so do not use it to claim the `live-unprivileged` helper selection; run that as a real non-root Linux user on a host or CI.
- Docker captures use `--rm` and a removal trap. After driving or a failed/interrupted attempt run `.agents/skills/verify-bfuser/scripts/control-bfuser cleanup` and confirm `docker ps -a --filter label=bfuser.verify=1 --format '{{.Names}} {{.Status}}'` is empty. Never run broad Docker prune commands; the cached image is removed only with `cleanup --remove-image`.
