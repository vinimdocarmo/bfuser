# bfuser

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="assets/header-dark.svg">
  <source media="(prefers-color-scheme: light)" srcset="assets/header-light.svg">
  <img alt="bfuser" src="assets/header-light.svg" width="480">
</picture>

`bfuser` is a Blood userspace filesystem library for GNU/Linux.
The package targets Blood v0.0.27. The foundation defines the filesystem callbacks, their
default outcomes, and the values shared by the FUSE protocol, session, and Linux adapter.
The pure protocol codec adds Linux FUSE ABI 7.47 request, reply, notification, and INIT
negotiation records without OS calls. Mounting and serving requests are tracked in
[the Linux parity issue](https://github.com/vinimdocarmo/bfuser/issues/1).

Run `blood check` and `blood test --skip-tag live` from the package root for the mount-free
suite; it does not need a FUSE device or mount privileges. Tests tagged `live` exercise real
mounts and helper handoffs on GNU/Linux with `/dev/fuse`; select them explicitly with
`blood test --tag live` (use `--skip-tag live-unprivileged` as root, or
`--tag live-unprivileged` as a non-root user with a helper).

## Documentation

- [API inventory map](docs/api.md) covers callback defaults, backend availability, and the native encoding contract.
- [Parity matrix](docs/parity/README.md) records the evidence required for full GNU/Linux parity.
- [Glossary](GLOSSARY.md) defines the project terms.

## Credits

Thanks to [Christopher Berner](https://github.com/cberner), author of the Rust [`fuser`](https://github.com/cberner/fuser) library, for the original API and design that inspired `bfuser`.
