# Runnable poll_client example

`bfuser_example_poll_client` is a workspace package member that runs the
upstream `poll_client` client loop against a mounted [`poll`](../poll/README.md)
filesystem. It opens the sixteen names `0`-`9` and `A`-`F` in the current
working directory, sets `O_NONBLOCK`, polls them with Linux `poll(2)`, reads
ready descriptors, and prints sixteen upstream-formatted iterations through the
existing `selector` and `format_line` layer.

## Build and run

From the repository root on GNU/Linux:

```sh
blood build bfuser_example_poll_client.main -o /tmp/bfuser-example-poll-client
(cd /tmp/bfuser-poll-mnt && /tmp/bfuser-example-poll-client)
```

The runner has no options beyond `-h` / `--help`; unexpected arguments fail
with exit code 2. It needs a mounted `fsel` filesystem or another directory
containing the sixteen file names.

## Smoke check

[`smoke.sh`](smoke.sh) verifies the client loop against sixteen temporary
regular files using real Linux `poll(2)` and nonblocking reads. The full FUSE
mount and producer wakeup flow is covered by [`examples/poll/smoke.sh`](../poll/smoke.sh).

```sh
examples/poll_client/smoke.sh
```

The fixture smoke needs Linux; the FUSE integration smoke also needs `/dev/fuse`
and mount or helper privileges. It is not part of the mount-free CI job.
