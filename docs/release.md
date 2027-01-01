# Release and fetched-consumer verification

Releases run only from the canonical SHA-1 repository at
`https://github.com/vinimdocarmo/bfuser.git`. The archived SHA-256 repository
`vinimdocarmo/bfuser-sha256-archive` is research evidence only. Do not tag,
release, publish, or fetch it as a dependency. These rules follow the
[evidence decision][evidence-decision] and [publishing decision][publishing-decision].

## Opening status

This baseline records the repository state when this document was written.
Repeat these checks before a release.

| Check | Result |
| --- | --- |
| Canonical repository | `vinimdocarmo/bfuser`, SHA-1 object format |
| Visibility | Public |
| Release tags and releases | `v0.0.1` through `v0.0.7` |
| Anonymous GitHub API | Reachable |
| Anonymous `git ls-remote` | Succeeds |
| Anonymous fresh consumer | Passed for `v0.0.1` through `v0.0.7` on x86-64 and arm64 |

Do not count an authenticated run, a local path dependency, or a temporary
fixture repository as anonymous verification. A release requires a fresh
consumer that fetches the canonical repository and a release tag without
private credentials.

## Blood v0.0.30 pin selector

Blood v0.0.30 accepts Git tags or 40-character lowercase hex Git commit IDs for
Git dependencies. The canonical repository uses SHA-1. The persistent
standalone consumer fixture lives in
[`fixtures/fetched-consumer/`](../fixtures/fetched-consumer/README.md). Its
`package.blood.template` uses the canonical URL at the repository root and no
hardcoded tag:

```blood
Dep {
    name: "bfuser"
    source: .Git {
        url: "https://github.com/vinimdocarmo/bfuser.git"
        // exactly one of: tag: "vX.Y.Z" or rev: "<40-lower-hex>"
    }
    caps: [.Clock, .Env, .Fs, .Process, .Scheduler, .Stdio]
    allow_ffi: true
    allow_callbacks: ["bfuser_mount_helper_reap_entry"]
}
```

`fixtures/fetched-consumer/materialize.sh --tag vX.Y.Z --dest DIR` or
`fixtures/fetched-consumer/materialize.sh --rev <40-lower-hex> --dest DIR`
validates the selector and writes a standalone consumer outside every `bfuser`
checkout. It never uses `.Path`, a sibling checkout, or a local fixture
repository. Omit `path` because the package is at the repository root. Keep
`tag` and `rev` separate. Blood accepts the exact tag name written in `tag`.
This project uses semver tags named `vX.Y.Z`, so `tag` must be `vX.Y.Z`. A
lookup for another spelling such as `0.1.0` fails when only `v0.1.0` exists.
Blood does not accept semver ranges or a short commit SHA. The CLI form is
`blood pkg add github:vinimdocarmo/bfuser@vX.Y.Z` or
`blood pkg add github:vinimdocarmo/bfuser@<40-hex>`, with `--caps` and
`--allow-ffi` matching the fixture.

## Lock verification

Set `version` in `package.blood` to the release semver before tagging. Blood
records that value as the lock `version`, and an omitted manifest version
defaults to `0.1.0`.

Check `package.lock` after locking or fetching a consumer. It must contain:

| Field | Required value |
| --- | --- |
| `url` | `https://github.com/vinimdocarmo/bfuser.git` |
| `ref` | `refs/tags/vX.Y.Z` for a tag pin. A commit pin has no `ref`. |
| `version` | The `version` in the bfuser package manifest |
| `commit` | 40-character lowercase SHA-1 that matches the tag or pinned commit |
| `hash` | `blake3:` followed by a 64-character lowercase hex digest |
| `caps` | `[.Clock, .Env, .Fs, .Process, .Scheduler, .Stdio]` for the fetched definitions Blood checks |
| `allow_ffi` | `true` for the FFI dependency |
| `allow_callbacks` | `["bfuser_mount_helper_reap_entry"]` for the detached helper reaper callback |
| `path` | The package subdirectory when the package is not at the repository root |

A materialized consumer generates its lock once with `./lock.sh` (copied from
`fixtures/fetched-consumer/lock.sh`; runs `blood pkg lock` with a fresh cache).
That is the lock-generation step and refuses to overwrite an existing lock.
Verify a locked consumer with a fresh package cache using
`./verify-lock.sh --tag vX.Y.Z` or `./verify-lock.sh --rev <40-hex>`, which
runs the equivalent of:

```sh
cache="$(mktemp -d)"
export BLOOD_PKG_CACHE="$cache"
blood pkg fetch
blood --frozen pkg lock
blood pkg info bfuser
```

Keep `BLOOD_PKG_CACHE` set for `blood check`, `blood test`, and `blood build`;
`smoke.sh` creates and exports an isolated fresh `BLOOD_PKG_CACHE` for
`blood pkg fetch`, `blood check`, and the consumer build itself.
`blood pkg fetch` rejects a lock whose commit does not match its tag and
rejects a content hash mismatch. `blood --frozen pkg lock` refuses to fetch or
update and requires the provenance receipt written by the preceding fetch in
the same cache. Do not use plain `blood pkg lock` as a verification step. It
rewrites a tampered lock with fresh resolved values. The verifier also confirms
`--frozen pkg lock` leaves `package.lock` byte-identical, resolves tag pins
with `git ls-remote`, requires a tag pin's lock `version` to match `X.Y.Z`, and
matches `pkg info` against the locked version, commit, and hash. It rejects any
manifest or lock `path` override and the opposite pin selector.

Compare `commit` with the canonical repository before publishing evidence:

```sh
git rev-parse vX.Y.Z^{commit}
```

## FFI authority

The dependency declares its libc calls and shim symbols in `package.blood`.
Blood implements mount-helper socket setup, spawn, `SCM_RIGHTS` receipt,
diagnostic capture, and detached reaping through libc FFI. The C shim handles
only vectored FUSE writes. Blood builds `native/linux_writev.c` from the
fetched package during the normal consumer build on Linux. The package does
not link libfuse or use `std.Unsafe`.

The standalone fixture grants authority in its `Dep` and provides the exported
services at the root:

- Set `allow_ffi: true` and `allow_callbacks: ["bfuser_mount_helper_reap_entry"]`
  on the bfuser `Dep`. Blood requires `allow_ffi` for external FFI dependencies
  (including indirect ones) and `allow_callbacks` for exported `@c_fn` entry
  points such as the detached mount-helper reaper. With `allow_ffi`, a `main` or
  test can `provide` a direct dependency's service without holding `ffi`.
- Grant `.Env`, `.Fs`, `.Process`, and `.Stdio` for the fixture's mount-helper
  and session path. Blood also checks fetched bfuser definitions outside that
  call path: background serving needs `.Scheduler`, and examples need `.Clock`.
- Root-provide the exported `extern service` tokens and production layers:
  `std.sys.Host`, `std.os.Libc`, `bfuser.linux.NativeMountSyscalls`,
  `bfuser.linux.NativeWritevSys`, `bfuser.linux.NativeProcessIdentity`,
  `bfuser.mount_helper.Native`, `bfuser.linux.MountSyscalls.Native`,
  `bfuser.linux.Kernel.Libc`, `bfuser.linux.MountHelperHost.Live`,
  `bfuser.linux.ProcessIdentity.Native`, `bfuser.session.SyncFilesystem.Adapter`,
  and the consumer's own `Filesystem.Consumer` layer.
- A consumer that root-provides `std.os.Libc` also needs `ffi: Ffi {}` in its
  own manifest; `allow_ffi: true` on the bfuser `Dep` grants its C services.
- The fixture's protocol check uses the public `bfuser.protocol` API
  (`parse_request_view`, `start_init`, `encode_init_reply_scratch`,
  `encode_response_scratch`). Its
  real-mount check uses the public `bfuser.linux.mount_and_serve` entrypoint
  from `linux_entrypoint.blood` and a read-only consumer filesystem layer.

The package path, FFI surface, exported services, public entrypoints, and
capability list are fixed by the landed sources and fixture. The `0.0.7`
manifest `version` is set; publishing requires the canonical tag and fresh
anonymous lock/evidence.

## Fresh consumer procedure

1. Create the consumer outside any bfuser checkout with
   `fixtures/fetched-consumer/materialize.sh --tag vX.Y.Z --dest DIR` or
   `--rev <40-hex> --dest DIR`. Use only the canonical `.Git` URL. Do not use
   `.Path`, a sibling checkout, a local fixture repository,
   `BLOOD_PKG_ALLOW_LOCAL=1`, or private credentials in the fixture.
2. Record an open gate as blocked instead of guessing a package path, service
   name, capability, tag, or commit. The current template already fills the
   landed package path, FFI surface, exported services, and public entrypoints.
3. Resolve and commit the consumer manifest and `package.lock` with `./lock.sh`
   in the materialized consumer, then verify it with `./verify-lock.sh` using a
   fresh `BLOOD_PKG_CACHE`. While the canonical repository is private, anonymous
   fetch fails and the check stays blocked. Do not fabricate a lock.
4. Run `blood check`, any consumer `blood test` files, `blood build <entry>`,
   and the protocol and real-mount checks through the consumer's normal build on
   GNU/Linux x86-64 and arm64. `smoke.sh` performs the fetch, check, build,
   protocol, and real-mount checks for this fixture with an isolated fresh cache.
   Let Blood build any C wrapper from the fetched package. Record the kernel,
   FUSE ABI, mount mode, privilege, helper, `/dev/fuse`, worker, and descriptor
   metadata required by the parity matrix. Record emulated x86-64 as emulated,
   not as native hardware.
5. Before tagging, run the commit-pin consumer on x86-64 and arm64. After the
   canonical tag exists, run an independent tag-pin consumer and an independent
   commit-pin consumer on both architectures. Record the selector, manifest
   URL and path, lock `ref`, `commit`, and `hash`, exact command, environment,
   and outcome.
6. Store each run under the parity evidence directory using the evidence
   template from issue #13. Update the parity matrix with the shipped bfuser
   revision and version, Blood `0.0.30`, target, environment, and evidence
   links. Skipped and unavailable cases never count as passes.

## Canonical release checklist

- [ ] Work in the canonical SHA-1 repository. Confirm the origin is
      `https://github.com/vinimdocarmo/bfuser.git` and
      `git rev-parse --show-object-format` is `sha1`.
- [ ] Keep `vinimdocarmo/bfuser-sha256-archive` out of the release path, tags,
      release notes, manifests, consumer fixtures, and documentation links that
      define a release target or dependency.
- [ ] Confirm the required build, deterministic protocol, and live-mount
      evidence is recorded for Linux x86-64 and arm64.
- [ ] Set the package manifest `version` to the release semver and freeze the
      package path, capabilities, FFI declarations, exported services, and
      consumer checks.
- [ ] Before creating a tag, confirm the canonical repository fetches
      anonymously from a fresh commit-pin consumer on both architectures
      without private credentials. Run lock verification, the wrapper build,
      protocol checks, and real-mount checks. Record the check as blocked while
      the repository is private. Do not change visibility or publish tags as
      part of a documentation change.
- [ ] Only after the pre-tag commit-pin evidence passes, create the annotated
      release tag on the verified 40-character commit in the canonical
      repository only: `git tag -a vX.Y.Z -m "vX.Y.Z" <commit>`. Push only that
      canonical tag. Do not publish tags or maintenance updates from the
      archive.
- [ ] After pushing the tag, independently verify the pushed tag with a fresh
      tag-pin consumer and a fresh commit-pin consumer on both architectures.
      Run lock verification, the wrapper build, protocol checks, and real-mount
      checks. Confirm the tag pin records `refs/tags/vX.Y.Z` and the same
      resolved commit and hash as the commit pin.
- [ ] Only after the post-tag tag-pin and commit-pin evidence passes, publish
      the GitHub release from the canonical SHA-1 repository. Do not publish a
      release from the archive.
- [ ] Update the parity matrix with the shipped version, environments, and
      evidence links. Keep skipped and unavailable cases out of the pass claim.

## Fixture and release evidence

The standalone fixture is committed under `fixtures/fetched-consumer/`:

- `package.blood.template` and `materialize.sh` create a separate Blood
  v0.0.30 project outside every bfuser checkout for either an exact `vX.Y.Z`
  tag or a full 40-character lowercase SHA-1 revision. No tag is hardcoded and
  no private credential or local fixture repository is used by the normal
  workflow.
- `main.blood.template` (materialized as `main.blood`) implements the consumer
  protocol check over `bfuser.protocol` and the real-mount check over
  `bfuser.linux.mount_and_serve` with a consumer-owned read-only filesystem
  layer.
- `lock.sh`, `verify-lock.sh`, and `smoke.sh` provide lock generation,
  fresh-cache lock/commit/hash verification, and the normal-build protocol plus
  real-mount smoke with an isolated fresh package cache.

The [v0.0.7 release](https://github.com/vinimdocarmo/bfuser/releases/tag/v0.0.7)
tags `230b31fa5d5bf239c59acd4dbf452c777f7b0334`. Independent anonymous tag
and commit pins matched on package hash
`blake3:b26b0229305b15b8c8ddfad292de0c8e77120cd9c53d7f4a1b6bd30be719b37d`
and passed lock, build, protocol, and real-mount checks on
[native x86-64](parity/evidence/F-x64-20270101-a.md) and
[native arm64](parity/evidence/F-arm64-20270101-a.md). The release draws from
main `5bf52399a7faeefa7ebe86bf53deb6d22a6d447a`, whose
[Mount-free CI](https://github.com/vinimdocarmo/bfuser/actions/runs/53125256222)
and [Live Linux CI](https://github.com/vinimdocarmo/bfuser/actions/runs/53125256288)
passed on both targets. The live run records known xfstests limitations
separately from executed passes.

A disposable local `file://` Git fixture containing the `cde5a47` tree and a
local annotated tag validated the equivalent mechanics on Linux arm64 without
claiming canonical evidence. Both tag and commit pin consumers passed
`lock.sh`, `verify-lock.sh`, and `smoke.sh` (protocol plus real mount) in a
privileged arm64 Docker container with `/dev/fuse`. That result is local
non-release evidence only.

[evidence-decision]: https://github.com/vinimdocarmo/bfuser-sha256-archive/issues/7
[publishing-decision]: https://github.com/vinimdocarmo/bfuser-sha256-archive/issues/10
