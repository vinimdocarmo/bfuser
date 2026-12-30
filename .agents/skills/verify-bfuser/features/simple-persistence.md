# Simple filesystem persistence

A user can mount the `simple` example filesystem to create, write, append, truncate, chmod, mkdir, rename, list, unlink, and rmdir entries; create symlinks and hard links; run mount-option and worker variants; and persist the tree across mounts with `--data-dir`, where an exclusive store lock rejects a competing server and all writes survive unmount/remount.

## Sub-features

- `simple-memory` exercises file and directory operations through a real mount with default `nosuid,nodev`.
- `simple-flags` maps `--suid`, `--dev`, `--direct-io`, `--async`, `--n-threads N`, `--clone-fd`, `--auto-unmount`, and `-o/--option` to observable mount/worker behavior; the parser and README also accept `--idmap` and `--posix-acl` for kernel capability/ACL negotiation.
- `simple-persist` writes `--data-dir` version 3 `simple-state.json` snapshots, `simple-state.log` mutations (small trees can compact the log to zero bytes), the `.simple-state.json.lock` sentinel, and per-inode `contents/<ino>` files for regular files and symlinks, rejects a second server with `persistent simple store is already locked`, and reads/writes across remounts.
- `simple-symlink` creates raw-byte symlink targets, reads them with `readlink`, renames/unlinks, and persists targets across remounts.
- `simple-hardlink` links entries in the same and different directories, shares data/inode, renames, persists, and cleans up on the last name removal.
- `simple-cli-errors` rejects `--fsck`, verbosity flags, `--n-threads 0`, and invalid worker counts with exit `2`; permission-denied mount also exits `2` while other mount/serve errors exit `1`.

## How to get to it (user POV)

- Run `bash examples/simple/smoke.sh` with `--direct-io`, `--async`, `--n-threads 2`, `--n-threads 2 --clone-fd`, `--suid --dev`, or `--auto-unmount`.
- Run `bash examples/simple/persistence_smoke.sh` (add `--async` for the session-thread adapter).
- Run `bash examples/simple/symlink_smoke.sh` and `bash examples/simple/hardlink_smoke.sh` (add `--async`).
- Build and run directly: `blood build bfuser_example_simple.main -o <path>` then `<path> [--data-dir DIR] --mount-point <dir>`, including `--idmap` or `--posix-acl` on kernels offering those capabilities; flags and persistence layout are documented in [`examples/simple/README.md`](../../../../examples/simple/README.md).
- Run mount-free parser/store tests: `blood test examples/simple_cli_tests.blood examples/simple_store_tests.blood`.

## Driving it with control-bfuser

Preconditions:

- `control-bfuser doctor` reports `mode=live-linux` (direct GNU/Linux host) or `mode=live-docker` (Docker lane with `prepare-docker` already run).
- GNU/Linux with `/dev/fuse` and direct mount privilege or a working fusermount helper, or the Docker lane's privileged native-architecture Linux container.
- On a Docker lane (`mode=live-docker`), insert `--runner docker` after `capture` in every live command below, for example:
  `.agents/skills/verify-bfuser/scripts/control-bfuser capture --runner docker --feature simple-persistence --label memory -- bash examples/simple/smoke.sh`.
  Inside Docker the repo is `/work`, `$SCRATCH_ROOT` is `/tmp/bfuser-verify-scratch`, and `$BFUSER_VERIFY_EVIDENCE` is `/evidence`; keep `--data-dir` under container-local `/tmp`, never a macOS host bind mount such as `/evidence`.
- Non-root `--auto-unmount` mounts with `allow_other`, requiring active `user_allow_other` in host `/etc/fuse.conf`.
- Use a fresh disposable `$SCRATCH_ROOT`; never point `--data-dir` at an existing store or a mountpoint owned by another run. Stop and report blocked when neither host GNU/Linux nor the Docker lane is available.

- **Build once.** Run `.agents/skills/verify-bfuser/scripts/control-bfuser capture --feature simple-persistence --label build -- bash -c 'mkdir -p "$SCRATCH_ROOT" && blood build bfuser_example_simple.main -o "$SCRATCH_ROOT/bfuser-example-simple" && test -x "$SCRATCH_ROOT/bfuser-example-simple"'`. Exit code `0`; executable exists (host-live runs create the scratch root here; Docker runs have it pre-created inside the container).
- **In-memory operations smoke.** Run `.agents/skills/verify-bfuser/scripts/control-bfuser capture --feature simple-persistence --label memory -- bash examples/simple/smoke.sh`. Exit code `0`; output ends with `simple smoke passed: mount flags, worker descriptors, create, write, append, truncate, chmod, mkdir, rename, readdir, unlink, rmdir, external unmount`.
- **Direct I/O variant.** Run `control-bfuser capture --feature simple-persistence --label direct-io -- bash examples/simple/smoke.sh --direct-io`. Exit code `0`; same `simple smoke passed:` line.
- **Async variant.** Run `control-bfuser capture --feature simple-persistence --label async -- bash examples/simple/smoke.sh --async`. Exit code `0`; same `simple smoke passed:` line.
- **Worker variants.** Run `... capture --feature simple-persistence --label shared-workers -- bash examples/simple/smoke.sh --n-threads 2` and `... --label cloned-workers -- bash examples/simple/smoke.sh --n-threads 2 --clone-fd`. Both exit `0` with the `simple smoke passed:` line; the harness verifies one versus two `/dev/fuse` descriptors.
- **Mount option flags.** Run `... capture --feature simple-persistence --label suid-dev -- bash examples/simple/smoke.sh --suid --dev` (and optionally `--auto-unmount`). Exit code `0`; harness verifies default `nosuid,nodev`, that selected flags clear their defaults, and clean unmount.
- **Persistence smoke.** Run `.agents/skills/verify-bfuser/scripts/control-bfuser capture --feature simple-persistence --label persistence -- bash examples/simple/persistence_smoke.sh`. Exit code `0`; output ends with `simple persistence smoke passed: lock rejection, write, unmount, remount, read, modify, remount, read`. The harness checks `simple-state.json` and `.simple-state.json.lock`, rejects a second server with `persistent simple store is already locked` without changing the snapshot, and reads back writes across multiple mounts.
- **Persistence side-effect view.** To inspect the store directly, run a captured `bash -c` scenario that starts `"$SCRATCH_ROOT/bfuser-example-simple" --data-dir "$SCRATCH_ROOT/data" --mount-point "$SCRATCH_ROOT/mnt"` in the background, waits for the mount entry, writes `printf 'persisted\n' > "$SCRATCH_ROOT/mnt/note.txt"`, runs `ls -la "$SCRATCH_ROOT/data" "$SCRATCH_ROOT/data/contents"`, unmounts, waits for exit `0`, remounts, runs `cat "$SCRATCH_ROOT/mnt/note.txt"` (expect `persisted`), and cleans up by path. Proof includes the data-directory listing, remount content, and absence of mounts.
- **Symlink smoke.** Run `... capture --feature simple-persistence --label symlink -- bash examples/simple/symlink_smoke.sh`. Exit code `0`; output ends with `simple symlink smoke passed: raw target create/readlink/rename/unlink and remount persistence`.
- **Hard-link smoke.** Run `... capture --feature simple-persistence --label hardlink -- bash examples/simple/hardlink_smoke.sh`. Exit code `0`; output ends with `simple hard link smoke passed: same/cross-directory links, shared data, rename, remount, last-name cleanup`.
- **CLI errors.** In a captured `bash -c` using the built binary, run `"$SCRATCH_ROOT/bfuser-example-simple" --fsck --mount-point "$SCRATCH_ROOT/mnt"` and `--n-threads 0`; each exits `2` and prints a usage error. `--help` exits `0` and prints the usage line.
- **Proof.** Keep all `.meta`/`.stdout`/`.stderr`/`.exit` artifacts plus any direct store listing and remount output. A successful write alone is not persistence proof; the remount/readback or store view is required.

## Gotchas

- `--data-dir` uses a Blood-native version 3 snapshot/log format with per-inode content files; it is not Rust `rmp-serde`/upstream `fuser` layout. Do not assert upstream byte compatibility.
- Small trees compact after mutations and can leave `simple-state.log` at 0 bytes; do not require a non-empty log. `contents/<ino>` files exist for regular files and symlinks, not directories.
- The lock sentinel `DIR/.simple-state.json.lock` stays on disk. A second server on the same store must fail non-zero, leave no mount, print `persistent simple store is already locked`, and leave the snapshot unchanged.
- `--fsck` and verbosity flags are rejected with exit `2`, not treated as no-ops. Permission-denied mount failures also exit `2`; other failure kinds exit `1`.
- `--auto-unmount` sets the `All` ACL and mounts `allow_other`; non-root helper mounts need `user_allow_other`.
- Smoke scripts self-clean their temporary directories and mounted trees; keep copied output/environment evidence outside them.
- Do not run the simple binary or live scripts directly on macOS: they fail at link/with `requires Linux`. Use the Docker lane with `--runner docker` when `doctor` reports `mode=live-docker`; otherwise report the live feature blocked and use only the mount-free parser/store tests.
- Docker captures use `--rm` and a removal trap. After driving or a failed/interrupted attempt run `.agents/skills/verify-bfuser/scripts/control-bfuser cleanup` and confirm `docker ps -a --filter label=bfuser.verify=1 --format '{{.Names}} {{.Status}}'` is empty. Never run broad Docker prune commands; the cached image is removed only with `cleanup --remove-image`.
