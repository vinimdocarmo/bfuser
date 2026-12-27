# Fetched consumer fixture

This directory is a persistent template for a standalone Blood v0.0.23 consumer
of `bfuser`. It has no local path dependency, sibling checkout, or workspace
membership in `bfuser`. The normal workflow uses only the canonical HTTPS Git
source `https://github.com/vinimdocarmo/bfuser.git` and accepts either an exact
`vX.Y.Z` semver tag or a full 40-character lowercase SHA-1 commit ID. No tag is
checked in because the canonical repository has no release tag.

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
the lock: it checks the manifest selector, URL, lock `ref`, `version`, 40-hex
SHA-1 `commit`, `blake3:` content `hash`, exact needed `caps`, and `allow_ffi`,
resolves a tag pin independently with `git ls-remote`, then uses a fresh
`BLOOD_PKG_CACHE` for `blood pkg fetch`, `blood --frozen pkg lock`, and
`blood pkg info bfuser`. It confirms the frozen command leaves `package.lock`
byte-identical and that `pkg info` reports the locked version, commit prefix,
and hash.

The consumer manifest grants only the capabilities its call path reaches:
`.Env`, `.Fs`, `.Process`, and `.Stdio`, plus `allow_ffi: true` and an empty
`ffi: Ffi {}` for root-provided `std.os.Libc`. Its root `provide` lists the
documented public production services and `SyncFilesystem.Adapter`, and points
at the consumer's own `Filesystem.Consumer` layer.

## Portable smoke

`smoke.sh` runs the normal consumer package commands from the materialized
directory:

- `blood pkg fetch`
- `blood check`
- `blood build bfuser_fetched_consumer.main -o <binary>`
- `<binary> protocol`

The protocol check uses the public `bfuser.protocol` API to parse a LOOKUP
request, run INIT negotiation with ABI 7.47, encode the INIT reply, and encode a
DATA reply. With Linux and an accessible `/dev/fuse`, it then starts
`<binary> serve <mountpoint>`, which calls the public
`bfuser.linux.mount_and_serve` entrypoint. The smoke verifies `cat` of
`consumer.txt`, readdir, external unmount, clean server exit, and no remaining
mount. Missing Linux or `/dev/fuse` fails the default smoke instead of counting
as a pass. `--protocol-only` skips the mount check and is not release mount
evidence.

## Local disposable fixture validation

`verify-lock.sh` has a clearly labeled `--local-fixture-url file://...` option
only for disposable local validation. It always prints
`LOCAL NON-RELEASE FIXTURE MODE` when used. The option is never part of the
normal canonical workflow and never counts as anonymous canonical release
evidence.

## Current status

- Canonical checked-in resolved locks: pending. The canonical repository is
  still private with no release tag, so anonymous fetch cannot be claimed.
- Canonical anonymous `F-x64` and `F-arm64` evidence: pending for the same
  reason. Do not change visibility, create tags, or use private credentials as
  part of the fixture workflow.
- Local non-release mechanics validation (2026-12-27): a disposable `file://`
  Git fixture containing the `cde5a47` tree and a local annotated tag passed
  `lock.sh`, `verify-lock.sh`, and `smoke.sh` for both selectors on Linux arm64
  (privileged Docker container, `/dev/fuse` available, real mount observed and
  externally unmounted). This is equivalent-mechanics evidence only, not a
  canonical release verification.
