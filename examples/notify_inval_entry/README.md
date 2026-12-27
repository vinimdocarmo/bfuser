# Runnable notify_inval_entry example

`bfuser_example_notify_inval_entry` is a workspace package member that serves
the `bfuser.examples.notify_inval_entry.Filesystem.EntryClock` callback layer.
It mounts the timestamped `Time_is_<seconds>` file with `FsName("clock")` and
`MountOption.ReadOnly`; an update loop renames the entry and sends
`InvalidateEntry` or `ExpireEntry` through the notifier after a kernel lookup.

## Build and run

From the repository root on GNU/Linux with `/dev/fuse` and mount or helper
privileges:

```sh
blood build bfuser_example_notify_inval_entry.main -o /tmp/bfuser-example-notify-inval-entry
mkdir -p /tmp/bfuser-entry-mnt
/tmp/bfuser-example-notify-inval-entry --mount-point /tmp/bfuser-entry-mnt
ls /tmp/bfuser-entry-mnt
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
- `-t` / `--timeout SECONDS` sets the entry TTL (default `5.0`)
- `-u` / `--update-interval SECONDS` (default `1.0`)
- `-n` / `--no-notify` refreshes the name without sending notifications
- `--only-expire` sends `Notifier.expire_entry` instead of `Notifier.inval_entry`;
  a kernel without `FUSE_HAS_EXPIRE_ONLY` surfaces `ENOTSUP` instead of a no-op
- `-h` / `--help`

`--clone-fd`, extra workers, and unknown options fail with exit code 2 instead
of becoming no-ops.

## Smoke check

[`smoke.sh`](smoke.sh) builds and mounts the example, looks up the current
`Time_is_<seconds>` name, waits across a clock second, and verifies the old
cached name is invalidated, expired, or still cached (with `--no-notify`) and
that the new name is listed before unmounting externally:

```sh
examples/notify_inval_entry/smoke.sh
examples/notify_inval_entry/smoke.sh --only-expire
examples/notify_inval_entry/smoke.sh --no-notify
```

The smoke needs Linux, `/dev/fuse`, and either direct mount permission or a
working `fusermount3`/`fusermount` helper. It is not part of the mount-free CI
job.

## Notification transport and scope

The update loop runs on the caller thread through
`Session.with_background_context` while the session serves. `Filesystem.init`
captures `Notifier.from_config`, and the loop calls
`Notifier.inval_entry_connection` or `Notifier.expire_entry_connection`
through the owned `Connection.Linux(transport.state())` handle while the worker
waits in receive. After the session ends, cleanup takes the connection back,
unmounts through the mount owner, and closes it once. The pure `update_name`
callback seam remains available for mount-free example tests.
