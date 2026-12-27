# Runnable async_hello example

`bfuser_example_async_hello` is a workspace package member that serves the
shared `bfuser.examples.hello.Filesystem.Hello` callback layer through the
session-thread adapter service `bfuser.session.SyncFilesystem.SessionThread`
with `bfuser.session.SessionInterrupt.Live`. It never selects the synchronous
adapter and has no Tokio-owned runtime mode.

It shares its mount configuration and worker lifecycle with `examples/hello`
through `bfuser.examples.hello_launcher`. Because it reuses the Hello layer it
serves `hello.txt` and the per-worker `stats-per-thread` file rather than
duplicating the stripped upstream async filesystem. It mounts with
`FsName("hello")`, `ReadOnly`, the default `Owner` ACL, one session worker by
default, and a shared descriptor.

## Build and run

From the repository root on GNU/Linux with `/dev/fuse` and mount or helper
privileges:

```sh
blood build bfuser_example_async_hello.main -o /tmp/bfuser-example-async-hello
mkdir -p /tmp/bfuser-async-hello-mnt
/tmp/bfuser-example-async-hello --mount-point /tmp/bfuser-async-hello-mnt
# or: /tmp/bfuser-example-async-hello /tmp/bfuser-async-hello-mnt
```

Supported common flags:

- `--mount-point DIR` or positional `DIR`
- `--auto-unmount` uses the Linux mount helper and sets the `All` ACL unless
  `--allow-root` selects `RootAndOwner`
- `--allow-root` selects the `RootAndOwner` ACL
- `--n-threads N` accepts any positive worker count; one worker stays on the
  foreground mount path, while `N > 1` uses scoped session-thread background
  workers with one `stats-per-thread` line per worker
- `--clone-fd` selects production cloned-FD background workers when combined
  with `--n-threads N` (`N > 1`); with the default one worker there are no
  extra descriptors to clone
- `-o OPTION` / `--option OPTION` passes `MountOption.Custom`
- `-h` / `--help`

`--async` is rejected with exit code 2 because this package always selects the
session-thread adapter. `--n-threads 0`, invalid counts, and unknown options
also fail with exit code 2.

The program serves until the mount is unmounted independently:

```sh
cat /tmp/bfuser-async-hello-mnt/hello.txt
ls /tmp/bfuser-async-hello-mnt
fusermount3 -u /tmp/bfuser-async-hello-mnt   # or umount /tmp/bfuser-async-hello-mnt
```

The server exits after the connection ends, unmounts its owner if it is still
attached, and closes the device descriptor.

## Smoke check

[`smoke.sh`](smoke.sh) builds the package, starts it through the session-thread
adapter, checks `cat`, `ls`, worker descriptor topology, and
`stats-per-thread` through a real mount, unmounts externally, and verifies the
server exits cleanly and no mount remains:

```sh
examples/async_hello/smoke.sh
examples/async_hello/smoke.sh --n-threads 2
examples/async_hello/smoke.sh --n-threads 2 --clone-fd
examples/async_hello/smoke.sh --auto-unmount --allow-root
```

It needs Linux, `/dev/fuse`, and either direct mount permission or a working
`fusermount3`/`fusermount` helper. `--auto-unmount` without `--allow-root` and
`--allow-root` mount with `allow_other`; a non-root helper mount therefore also
needs `user_allow_other` in `/etc/fuse.conf`. It is not part of the mount-free
CI job.
