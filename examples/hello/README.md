# Runnable hello example

`bfuser_example_hello` is a workspace package member that serves the
`bfuser.examples.hello.Filesystem.Hello` callback layer through the synchronous
Linux mount entrypoint. It mounts with `FsName("hello")`, `ReadOnly`, the
default `Owner` ACL, one session worker, and a shared descriptor.

## Build and run

From the repository root on GNU/Linux with `/dev/fuse` and mount or helper
privileges:

```sh
blood build bfuser_example_hello.main -o /tmp/bfuser-example-hello
mkdir -p /tmp/bfuser-hello-mnt
/tmp/bfuser-example-hello --mount-point /tmp/bfuser-hello-mnt
```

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
```

It needs Linux, `/dev/fuse`, and either direct mount permission or a working
`fusermount3`/`fusermount` helper. It is not part of the mount-free CI job.
