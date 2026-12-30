# Fetched consumer fixture

This directory is a persistent template for a standalone Blood v0.0.27 consumer
of `bfuser`. It has no local path dependency, sibling checkout, or workspace
membership in `bfuser`. The normal workflow uses only the canonical HTTPS Git
source `https://github.com/vinimdocarmo/bfuser.git` and accepts either an exact
`vX.Y.Z` semver tag or a full 40-character lowercase SHA-1 commit ID. No tag is
hardcoded in the template; `materialize.sh` writes the chosen selector.

## Materialize and verify

From this checkout, create a consumer outside every `bfuser` checkout:

```sh
fixtures/fetched-consumer/materialize.sh --tag vX.Y.Z --dest /tmp/bfuser-consumer-tag
fixtures/fetched-consumer/materialize.sh --rev <40-lower-hex> --dest /tmp/bfuser-consumer-rev
```

`materialize.sh` validates the selector, requires a destination outside the
`bfuser` checkout, copies `main.blood.template` as `main.blood` with the smoke
and lock scripts, and writes `package.blood` with the canonical URL. In the
materialized consumer:

```sh
./lock.sh                                      # generate package.lock once
./verify-lock.sh --tag vX.Y.Z                  # or --rev <40-lower-hex>
./smoke.sh                                     # protocol + real-mount checks
```

`lock.sh` is only the lock-generation step. `verify-lock.sh` refuses to rewrite
the lock: it checks the manifest selector, canonical URL, absence of a `path`
override, lock `ref`, `version` (matching `X.Y.Z` for a tag pin), 40-hex SHA-1
`commit`, `blake3:` content `hash`, exact needed `caps`, and `allow_ffi`,
resolves a tag pin independently with `git ls-remote`, then uses a fresh
`BLOOD_PKG_CACHE` for `blood pkg fetch`, `blood --frozen pkg lock`, and
`blood pkg info bfuser`. It confirms the frozen command leaves `package.lock`
byte-identical and that `pkg info` reports the locked version, commit prefix,
and hash.

The consumer grants `.Clock`, `.Env`, `.Fs`, `.Process`, `.Scheduler`, and
`.Stdio` to bfuser. Blood checks the fetched package's background helpers and
examples as well as definitions called by this fixture. The manifest also sets
`allow_ffi: true`, `allow_callbacks: ["bfuser_mount_helper_reap_entry"]`, and an
empty `ffi: Ffi {}` for root-provided `std.os.Libc`. Its root `provide` lists
the documented public production services and `SyncFilesystem.Adapter`, and
points at the consumer's own `Filesystem.Consumer` layer.

## Portable smoke

`smoke.sh` runs the normal consumer package commands from the materialized
directory:

- `blood pkg fetch`
- `blood check`
- `blood build bfuser_fetched_consumer.main -o <binary>`
- `<binary> protocol`

`smoke.sh` isolates a fresh temporary `BLOOD_PKG_CACHE` and exports it for all
of those commands so a populated default cache cannot mask a fresh fetch/build.

The protocol check uses the public `bfuser.protocol` API to parse a LOOKUP
request, run INIT negotiation with ABI 7.47, encode the INIT reply, and encode a
DATA reply. With Linux and an accessible `/dev/fuse`, it then starts
`<binary> serve <mountpoint>`, which calls the public
`bfuser.linux.mount_and_serve` entrypoint. The smoke verifies `cat` of
`consumer.txt`, readdir, external unmount, clean server exit, and no remaining
mount. Missing Linux or `/dev/fuse` fails the smoke instead of counting as a
pass.

## Current status

- Canonical `v0.0.1`, `v0.0.2`, and `v0.0.3` passed independent anonymous
  lock, build, protocol, and real-mount checks on x86-64 and arm64.
- Canonical `v0.0.4` and its commit (`45f43dac7efe6792ff70dfe455b253c3cce8de06`)
  both passed independent anonymous lock, build, protocol, and real-mount checks
  on [x86-64](../../docs/parity/evidence/F-x64-20261230-a.md) and
  [arm64](../../docs/parity/evidence/F-arm64-20261230-a.md).
- Local non-release mechanics validation (2026-12-27): a disposable `file://`
  Git fixture containing the `cde5a47` tree and a local annotated tag passed
  equivalent lock verification and `smoke.sh` for both selectors on Linux arm64
  (privileged Docker container, `/dev/fuse` available, real mount observed and
  externally unmounted). The local URL substitution existed only in the
  disposable copy; the committed fixture accepts only the canonical HTTPS URL.
  This is not a canonical release verification.
