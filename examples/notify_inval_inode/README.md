# Runnable notify_inval_inode example

`bfuser_example_notify_inval_inode` is a workspace package member that serves
the `bfuser.examples.notify_inval_inode.Filesystem.InodeClock` callback layer.
It mounts the single `current_time` file with `FsName("clock")` and
`MountOption.ReadOnly`; an update loop refreshes the clock content and sends
`InvalidateInode` or `Store` frames through the notifier after a kernel lookup.

## Build and run

From the repository root on GNU/Linux with `/dev/fuse` and mount or helper
privileges:

```sh
blood build bfuser_example_notify_inval_inode.main -o /tmp/bfuser-example-notify-inval-inode
mkdir -p /tmp/bfuser-clock-mnt
/tmp/bfuser-example-notify-inval-inode --mount-point /tmp/bfuser-clock-mnt
cat /tmp/bfuser-clock-mnt/current_time
```

The program mounts with the default `Owner` ACL unless `--auto-unmount` is
selected, one session worker, and a shared descriptor. It serves until the
mount is unmounted independently and exits after cleaning up.

Supported flags:

- `--mount-point DIR` or positional `DIR`
- `--auto-unmount` passes `MountOption.AutoUnmount` and sets the `All` ACL
- `--allow-root` selects `SessionAcl.RootAndOwner`
- `--n-threads 1` (one worker only; other counts are rejected)
- `-o OPTION` / `--option OPTION` passes `MountOption.Custom`
- `-u` / `--update-interval SECONDS` (default `1.0`)
- `-n` / `--no-notify` refreshes content without sending notifications
- `-s` / `--notify-store` uses `Notifier.store` instead of `Notifier.inval_inode`
- `-h` / `--help`

`--clone-fd`, extra workers, and unknown options fail with exit code 2 instead
of becoming no-ops.

## Smoke check

[`smoke.sh`](smoke.sh) builds and mounts the example, reads `current_time`,
waits across a clock second, reads it again, and verifies that the content
refreshes through the selected notification effect before unmounting
externally. Extra arguments go to the server, for example:

```sh
examples/notify_inval_inode/smoke.sh
examples/notify_inval_inode/smoke.sh --notify-store
```

With `--no-notify` the script exercises the disabled-notification clock loop
across an update interval and checks readable content, clean unmount, and no
notifier warning. Mount-free tests assert that `Disabled` sends no frames; the
live check does not require stale kernel cache because the kernel may revalidate
the opened file independently of FUSE notifications. The smoke needs Linux,
`/dev/fuse`, and either direct mount permission or a working
`fusermount3`/`fusermount` helper. It is not part of the mount-free CI job.

## Notification transport and scope

The update loop runs on the caller thread through
`Session.with_background_context` while the session serves. `Filesystem.init`
captures `Notifier.from_config`, and the loop calls
`Notifier.inval_inode_connection` or `Notifier.store_connection` through the
owned `Connection.Linux(transport.state())` handle while the worker waits in
receive. After the session ends, cleanup takes the connection back, unmounts
through the mount owner, and closes it once. The pure `update_clock` callback
seam remains available for mount-free example tests. Live kernel notification
effects for epoch, prune, resend, and delete remain outside this example.
