# Runnable hello example

`bfuser_example_hello` is a workspace package member that serves the
`bfuser.examples.hello.Filesystem.Hello` callback layer through the synchronous
or session-thread async Linux mount entrypoint. It mounts with `FsName("hello")`,
`ReadOnly`, the default `Owner` ACL, one session worker, and a shared
descriptor.

## Build and run

From the repository root on GNU/Linux with `/dev/fuse` and mount or helper
privileges:

```sh
blood build bfuser_example_hello.main -o /tmp/bfuser-example-hello
mkdir -p /tmp/bfuser-hello-mnt
/tmp/bfuser-example-hello --mount-point /tmp/bfuser-hello-mnt
# or: /tmp/bfuser-example-hello /tmp/bfuser-hello-mnt
```

`--async` serves the same filesystem through `SyncFilesystem.SessionThread`
with `SessionInterrupt.Live`, covering the session-thread async selection. No
Tokio-owned runtime mode is provided.

Supported common flags:

- `--mount-point DIR` or positional `DIR`
- `--async` selects the session-thread async adapter
- `--auto-unmount` uses the Linux mount helper and sets the `All` ACL unless
  `--allow-root` selects `RootAndOwner`
- `--allow-root` selects the `RootAndOwner` ACL
- `--n-threads N` accepts any positive worker count; one worker stays on the
  foreground path, while `N > 1` uses scoped shared-FD background workers and
  `stats-per-thread` has one zero-padded line per worker
- `--clone-fd` selects production cloned-FD background workers when combined
  with `--n-threads N` (`N > 1`); with the default one worker there are no
  extra descriptors to clone
- `-o OPTION` / `--option OPTION` passes `MountOption.Custom`
- `-h` / `--help`

`--n-threads 0`, invalid counts, and unknown options fail with exit code 2.

The program serves until the mount is unmounted independently:

```sh
cat /tmp/bfuser-hello-mnt/hello.txt
ls /tmp/bfuser-hello-mnt
fusermount3 -u /tmp/bfuser-hello-mnt   # or umount /tmp/bfuser-hello-mnt
```

The server exits after the connection ends, unmounts its owner if it is still
attached, and closes the device descriptor.

## Smoke check

[`smoke.sh`](smoke.sh) builds the example, starts it, checks `cat`, `ls`, and
`stats-per-thread` through a real mount, unmounts externally, and verifies the
server exits cleanly and no mount remains:

```sh
examples/hello/smoke.sh
examples/hello/smoke.sh --async
examples/hello/smoke.sh --n-threads 2
examples/hello/smoke.sh --n-threads 2 --clone-fd
examples/hello/smoke.sh --n-threads 2 --clone-fd --async
examples/hello/smoke.sh --auto-unmount --allow-root
```

It needs Linux, `/dev/fuse`, and either direct mount permission or a working
`fusermount3`/`fusermount` helper. `--auto-unmount` without `--allow-root` and
`--allow-root` mount with `allow_other`; a non-root helper mount therefore also
needs `user_allow_other` in `/etc/fuse.conf`. It is not part of the mount-free
CI job.
