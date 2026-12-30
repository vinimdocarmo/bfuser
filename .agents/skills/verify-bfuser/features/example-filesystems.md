# Runnable example filesystems

A user can build and mount the runnable `hello`, `async_hello`, `null`, and other example filesystems on GNU/Linux, read their mounted files and `stats-per-thread`, select sync/session-thread async and worker modes, use helper AutoUnmount mounts, and unmount externally while the server exits cleanly and removes nothing it does not own.

## Sub-features

- `ex-build` builds a runnable example binary once with `blood build`.
- `ex-hello` mounts `hello`, serves `hello.txt` with `Hello World!`, lists the entry, and reports one 20-digit zero-padded stats line per worker.
- `ex-async` serves the same filesystem through `--async` or the dedicated `async_hello` package (which rejects `--async`).
- `ex-workers` supports `--n-threads N` shared workers and `--n-threads N --clone-fd` cloned-FD workers, with expected `/dev/fuse` descriptor counts and stats lines.
- `ex-null` mounts the default-callback `null` filesystem, where lookup/readdir is refused with the default error.
- `ex-auto` mounts through the helper with `--auto-unmount --allow-root`.
- `ex-teardown` detaches externally, waits for server exit status `0`, and confirms the mount is gone.

## How to get to it (user POV)

- Run `bash examples/hello/smoke.sh` and its `--async`, `--n-threads 2`, `--n-threads 2 --clone-fd`, or `--auto-unmount --allow-root` variants.
- Run `bash examples/async_hello/smoke.sh` and its worker/auto-unmount variants.
- Run `bash examples/null/smoke.sh` and its worker/auto-unmount variants.
- Build and run directly: `blood build bfuser_example_hello.main -o <path>` then `<path> --mount-point <dir>` from [`examples/hello/README.md`](../../../../examples/hello/README.md), or the corresponding example README.
- Mount flags: `--mount-point DIR` or positional `DIR`, `--async` (hello), `--n-threads N`, `--clone-fd`, `--auto-unmount`, `--allow-root`, `-o/--option OPTION`, `-h/--help`; `--mount-point`, `--n-threads`, and `--option` also accept `=VALUE` forms.

## Driving it with control-bfuser

Preconditions:

- `control-bfuser doctor` reports `mode=live-linux` (direct GNU/Linux host) or `mode=live-docker` (Docker lane with `prepare-docker` already run).
- GNU/Linux with `/dev/fuse` and direct mount privilege (root or `CAP_SYS_ADMIN`) or a working `fusermount3`/`fusermount` helper, or the Docker lane's privileged native-architecture Linux container.
- On a Docker lane (`mode=live-docker`), insert `--runner docker` after `capture` in every live command below, for example:
  `.agents/skills/verify-bfuser/scripts/control-bfuser capture --runner docker --feature example-filesystems --label hello-sync -- bash examples/hello/smoke.sh`.
  Inside Docker the repo is `/work`, `$SCRATCH_ROOT` is `/tmp/bfuser-verify-scratch`, and `$BFUSER_VERIFY_EVIDENCE` is `/evidence`. The mountpoint and disposable data stay inside the container.
- Non-root helper mounts using `--auto-unmount` or `--allow-root` mount with `allow_other`; on host GNU/Linux `/etc/fuse.conf` must have an active `user_allow_other` line.
- `$SCRATCH_ROOT` is a fresh directory for host-live runs. Stop here on non-Linux hosts without a healthy Docker live lane and report the live entry points blocked.

- **Build one binary.** For the host runner, export `SCRATCH_ROOT` from the launch setup so the capture shell inherits it. Run `.agents/skills/verify-bfuser/scripts/control-bfuser capture --feature example-filesystems --label build -- bash -c 'mkdir -p "$SCRATCH_ROOT" && blood build bfuser_example_hello.main -o "$SCRATCH_ROOT/bfuser-example-hello" && test -x "$SCRATCH_ROOT/bfuser-example-hello"'`. Exit code `0`; `$SCRATCH_ROOT/bfuser-example-hello` exists and is executable during capture. Docker removes the binary with the container when the capture exits.
- **Sync hello smoke.** Run `.agents/skills/verify-bfuser/scripts/control-bfuser capture --feature example-filesystems --label hello-sync -- bash examples/hello/smoke.sh`. Exit code `0`; output ends with `hello smoke passed: worker descriptors, cat hello.txt, readdir, stats, external unmount`. The harness mounts a fresh temp mountpoint, waits for the mount, checks `cat hello.txt` is `Hello World!`, `ls` contains `hello.txt`, one 20-digit stats line exists, unmounts externally, waits for server exit `0`, and verifies no mount remains.
- **Session-thread hello.** Run `.agents/skills/verify-bfuser/scripts/control-bfuser capture --feature example-filesystems --label hello-async -- bash examples/hello/smoke.sh --async`. Exit code `0`; same `hello smoke passed:` line, selecting `SyncFilesystem.SessionThread`.
- **Dedicated async_hello.** Run `.agents/skills/verify-bfuser/scripts/control-bfuser capture --feature example-filesystems --label async-hello -- bash examples/async_hello/smoke.sh`. Exit code `0`; output ends with `async_hello smoke passed: session-thread workers, cat hello.txt, readdir, stats, external unmount`. The smoke also confirms `--async` is rejected by this package.
- **Shared workers.** Run `.agents/skills/verify-bfuser/scripts/control-bfuser capture --feature example-filesystems --label hello-shared -- bash examples/hello/smoke.sh --n-threads 2`. Exit code `0`; `hello smoke passed:` line and the harness verifies one shared `/dev/fuse` descriptor and two `stats-per-thread` lines.
- **Cloned workers.** Run `.agents/skills/verify-bfuser/scripts/control-bfuser capture --feature example-filesystems --label hello-cloned -- bash examples/hello/smoke.sh --n-threads 2 --clone-fd`. Exit code `0`; `hello smoke passed:` line and the harness verifies two `/dev/fuse` descriptors and two stats lines.
- **AutoUnmount helper.** Run `.agents/skills/verify-bfuser/scripts/control-bfuser capture --feature example-filesystems --label hello-auto -- bash examples/hello/smoke.sh --auto-unmount --allow-root`. Exit code `0`; `hello smoke passed:` line after a helper `allow_other` mount; requires a helper and `user_allow_other` for non-root.
- **Null defaults.** Run `.agents/skills/verify-bfuser/scripts/control-bfuser capture --feature example-filesystems --label null -- bash examples/null/smoke.sh`. Exit code `0`; output ends with `null smoke passed: worker descriptors, mount appears, default lookup refused, external unmount`.
- **Proof.** Capture the smoke `passed:` line and the `.meta`/`.stdout`/`.stderr`/`.exit` artifacts; the smoke harness itself verifies mount-table presence/absence, file bytes/listing/stats, descriptor count, and clean exit.

### Direct user observation (optional)

This capture builds and runs `hello` in one disposable scratch directory, so
the same command works with `--runner docker` after `capture`. It uses
`findmnt` from util-linux to identify the exact mountpoint and checks readiness
for up to 100 polls at 0.05-second intervals.

```sh
.agents/skills/verify-bfuser/scripts/control-bfuser capture \
    --feature example-filesystems --label hello-direct -- bash -c '
set -euo pipefail
command -v findmnt >/dev/null
root="$(mktemp -d "${TMPDIR:-/tmp}/bfuser-hello-direct.XXXXXX")"
root="$(cd "$root" && pwd -P)"
MNT="$root/mnt"
SERVER_PID=""
detach() {
    fusermount3 -u -q -z -- "$MNT" ||
        fusermount -u -q -z -- "$MNT" ||
        umount -l -- "$MNT"
}
cleanup() {
    if findmnt --mountpoint "$MNT" >/dev/null; then detach || true; fi
    if [ -n "$SERVER_PID" ]; then
        kill "$SERVER_PID" 2>/dev/null || true
        wait "$SERVER_PID" 2>/dev/null || true
    fi
    if [ -f "$root/server.out" ]; then cat "$root/server.out"; fi
    if [ -f "$root/server.err" ]; then cat "$root/server.err" >&2; fi
    if [ -d "$MNT" ] && ! rmdir -- "$MNT"; then
        echo "hello-direct: scratch kept at $root" >&2
        return
    fi
    rm -f -- "$root/hello" "$root/server.out" "$root/server.err"
    rmdir -- "$root"
}
trap cleanup EXIT
trap "exit 130" INT
trap "exit 143" TERM
mkdir "$MNT"
blood build bfuser_example_hello.main -o "$root/hello"
"$root/hello" --mount-point "$MNT" >"$root/server.out" 2>"$root/server.err" &
SERVER_PID=$!
ready=0
for attempt in $(seq 1 100); do
    kill -0 "$SERVER_PID" 2>/dev/null || break
    fstype="$(findmnt --noheadings --output FSTYPE --mountpoint "$MNT" || true)"
    case "$fstype" in
        fuse|fuse.*) ready=1; break ;;
    esac
    sleep 0.05
done
if [ "$ready" -ne 1 ]; then
    echo "hello-direct: FUSE mount did not appear" >&2
    exit 1
fi
findmnt --mountpoint "$MNT"
content="$(cat "$MNT/hello.txt")"
printf "%s\n" "$content"
test "$content" = "Hello World!"
ls -1 "$MNT" | grep -Fx hello.txt
stats="$(cat "$MNT/stats-per-thread")"
printf "%s\n" "$stats"
[[ $stats =~ ^[0-9]{20}$ ]]
detach
wait "$SERVER_PID"
SERVER_PID=""
if findmnt --mountpoint "$MNT" >/dev/null; then
    echo "hello-direct: mount remained after unmount" >&2
    exit 1
fi
echo "hello-direct: server exited 0; mount is gone"
'
```

## Gotchas

- Do not run live commands directly on a macOS host: `blood build` fails at link with Linux-only symbols (`_bfuser_slice_ref`, `_bfuser_writev`, `_umount2`), and smoke scripts exit `1` with `smoke: requires Linux`. Use `--runner docker` from a `mode=live-docker` doctor result; if the Docker lane is unavailable, report live blocked and do not count mount-free CLI tests as live verification.
- Docker captures use `--rm` and a removal trap. After driving or after a failed/interrupted attempt run `.agents/skills/verify-bfuser/scripts/control-bfuser cleanup` and confirm `docker ps -a --filter label=bfuser.verify=1 --format '{{.Names}} {{.Status}}'` is empty. Never prune shared Docker resources; the cached image remains unless you run `cleanup --remove-image`.
- A second server may not reuse a mounted directory; use a fresh mountpoint per run. Never kill servers by name; the smoke scripts track and clean up only their own PIDs and temp roots.
- `--auto-unmount` and `--allow-root` on hello/async_hello/null mount with `allow_other`; non-root helper mounts fail when `user_allow_other` is absent from `/etc/fuse.conf` (exit `1` via `serve_error`). `simple` has no `--allow-root` (rejected as an unsupported option with exit `2`), and its `--auto-unmount` maps mount `EACCES` to exit `2`.
- `--n-threads 0`, malformed worker counts, and unsupported options fail with exit `2`; they are rejected, not ignored. `--clone-fd` alone is accepted (one worker, one `/dev/fuse` descriptor); a worker count above the Session limit fails at serve time with exit `1`.
- Smoke scripts delete their temp directory on exit; `control-bfuser capture` keeps the proof outside that directory.
