# bfuser

`bfuser` is a Blood port of the Rust `fuser` userspace filesystem library for GNU/Linux.
The package targets Blood v0.0.23. The foundation defines the filesystem callbacks, their
default outcomes, and the values shared by the FUSE protocol, session, and Linux adapter.
The pure protocol codec adds Linux FUSE ABI 7.47 request, reply, notification, and INIT
negotiation records without OS calls. Mounting and serving requests are tracked in
[the Linux parity issue](https://github.com/vinimdocarmo/bfuser/issues/1).

Run `blood check` and `blood test` from the package root. The tests do not need a FUSE
device or mount privileges.

## Documentation

- [API inventory map](docs/api.md) covers callback defaults, backend availability, and the native encoding contract.
- [Parity matrix](docs/parity/README.md) records the evidence required for full GNU/Linux parity.
- [Glossary](GLOSSARY.md) defines the project terms.
