# bfuser

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="assets/header-dark.svg">
  <source media="(prefers-color-scheme: light)" srcset="assets/header-light.svg">
  <img alt="bfuser" src="assets/header-light.svg" width="480">
</picture>

`bfuser` is a Blood userspace filesystem library for GNU/Linux. It mounts and
serves filesystems through `/dev/fuse`. The package targets Blood v0.0.30. The
library core follows [TigerStyle](docs/tigerstyle.md). Deterministic simulation
tests cover the FUSE codec and session state machine without a mount. Live mount
tests run in CI on Linux x64 and arm64.

## Quick start

Requires GNU/Linux, `/dev/fuse`, mount or helper privileges, and Blood v0.0.30.

From the repository root, build and mount the [hello example](examples/hello/README.md):

```sh
blood build bfuser_example_hello.main -o /tmp/bfuser-example-hello
mkdir -p /tmp/bfuser-hello-mnt
/tmp/bfuser-example-hello --mount-point /tmp/bfuser-hello-mnt
```

Read `/tmp/bfuser-hello-mnt/hello.txt`, then unmount with
`fusermount3 -u /tmp/bfuser-hello-mnt` (or `umount`). Flags and the smoke check
are in [`examples/hello`](examples/hello/README.md).

Run `blood check` and `blood test --skip-tag live` from the package root for the mount-free
suite; it does not need a FUSE device or mount privileges. Tests tagged `live` exercise real
mounts and helper handoffs on GNU/Linux with `/dev/fuse`; select them explicitly with
`blood test --tag live` (use `--skip-tag live-unprivileged` as root, or
`--tag live-unprivileged` as a non-root user with a helper).

## Documentation

- [API inventory map](docs/api.md) covers callback defaults, backend availability, and the native encoding contract.
- [Parity matrix](docs/parity/README.md) records the evidence required for full GNU/Linux parity.
- [Glossary](GLOSSARY.md) defines the project terms.
- [TigerStyle](docs/tigerstyle.md) is the library style reference.

## Credits

Thanks to [Christopher Berner](https://github.com/cberner), author of the Rust [`fuser`](https://github.com/cberner/fuser) library, for the original API and design that inspired `bfuser`.

## License

This project is licensed under the [MIT License](LICENSE).
