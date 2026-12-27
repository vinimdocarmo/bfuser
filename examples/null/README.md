# Runnable null example

`bfuser_example_null` is a workspace package member that serves the
`bfuser.examples.null.Filesystem.Null` default callback layer through the
synchronous Linux mount entrypoint. It has no state and every operation keeps
the foundation default, including `ENOSYS` for lookup, getattr, and readdir.

## Build and run

From the repository root on GNU/Linux with `/dev/fuse` and mount or helper
privileges:

```sh
blood build bfuser_example_null.main -o /tmp/bfuser-example-null
mkdir -p /tmp/bfuser-null-mnt
/tmp/bfuser-example-null --mount-point /tmp/bfuser-null-mnt
# or: /tmp/bfuser-example-null /tmp/bfuser-null-mnt
```

Supported common flags:

- `--mount-point DIR` or positional `DIR`
- `--auto-unmount` uses the Linux mount helper and sets the `All` ACL unless
  `--allow-root` selects `RootAndOwner`
- `--allow-root` selects the `RootAndOwner` ACL
- `--n-threads N` accepts any positive worker count; one worker stays on the
  foreground path, while `N > 1` uses scoped shared-FD background workers
- `--clone-fd` selects production cloned-FD background workers when combined
  with `--n-threads N` (`N > 1`); with the default one worker there are no
  extra descriptors to clone
- `-o OPTION` / `--option OPTION` passes `MountOption.Custom`
- `-h` / `--help`

`--n-threads 0`, invalid counts, and unknown options fail with exit code 2.

## Smoke check

[`smoke.sh`](smoke.sh) builds the example, mounts it, verifies the mount appears,
checks that the default lookup is refused, unmounts externally, and verifies the
server exits cleanly:

```sh
examples/null/smoke.sh
examples/null/smoke.sh --n-threads 2
examples/null/smoke.sh --n-threads 2 --clone-fd
examples/null/smoke.sh --auto-unmount --allow-root
```

It needs Linux, `/dev/fuse`, and either direct mount permission or a working
`fusermount3`/`fusermount` helper. `--auto-unmount` without `--allow-root` and
`--allow-root` mount with `allow_other`; a non-root helper mount therefore also
needs `user_allow_other` in `/etc/fuse.conf`. It is not part of the mount-free
CI job.
