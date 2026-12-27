# Runnable poll example

`bfuser_example_poll` is a workspace package member that serves the
`bfuser.examples.poll.Filesystem.Poll` callback layer through the synchronous
Linux mount entrypoint. The mount contains the sixteen upstream `fsel` files
`0`-`9` and `A`-`F`; a producer loop advances byte counts every 250 ms and wakes
stored poll handles through the connection-bound `PollNotifier` path.

## Build and run

From the repository root on GNU/Linux with `/dev/fuse` and mount or helper
privileges:

```sh
blood build bfuser_example_poll.main -o /tmp/bfuser-example-poll
mkdir -p /tmp/bfuser-poll-mnt
/tmp/bfuser-example-poll --mount-point /tmp/bfuser-poll-mnt
# in another terminal:
(cd /tmp/bfuser-poll-mnt && /tmp/bfuser-example-poll-client)
```

The program mounts with `FsName("fsel")` and `MountOption.ReadOnly`, the default
`Owner` ACL unless `--auto-unmount` is selected, one session worker, and a
shared descriptor. It serves until the mount is unmounted independently and
exits after cleaning up.

Supported flags:

- `--mount-point DIR` or positional `DIR`
- `--auto-unmount` passes `MountOption.AutoUnmount` and sets the `All` ACL as
  upstream `poll` does; this needs a working mount helper
- `--allow-root` selects `SessionAcl.RootAndOwner`
- `--n-threads 1` (one worker only; other counts are rejected)
- `-o OPTION` / `--option OPTION` passes `MountOption.Custom` through the
  existing mount option validation
- `-h` / `--help`

`--clone-fd`, extra workers, and unknown options fail with exit code 2 instead
of becoming no-ops.

## Smoke check

[`smoke.sh`](smoke.sh) builds this package and the [`poll_client`](../poll_client/README.md)
runner, mounts the filesystem, checks the sixteen-file listing, runs the real
Linux nonblocking `poll(2)` client for sixteen iterations through the mounted
descriptor, verifies the ready/idle line format and ready reads, then unmounts
externally and verifies the server exits cleanly.

```sh
examples/poll/smoke.sh
examples/poll/smoke.sh --auto-unmount
```

It needs Linux, `/dev/fuse`, and either direct mount permission or a working
`fusermount3`/`fusermount` helper. `--auto-unmount` sets the `All` ACL, which
mounts with `allow_other`; a non-root helper mount therefore also needs
`user_allow_other` in `/etc/fuse.conf`. It is not part of the mount-free CI job.

## Notification transport

The producer loop runs on the caller thread through
`Session.with_background_context` while the session serves. The mounted
connection is owned by `LinuxTransport`, and its shared state is provided as
`Connection.Linux(transport.state())` so the producer calls
`PollNotifier.notify_connection` and preserves typed connection errno values
while the worker waits in receive. After the session ends, cleanup takes the
connection back, unmounts through the mount owner, and closes it once. The pure
`produce` callback seam remains available for mount-free example tests.
