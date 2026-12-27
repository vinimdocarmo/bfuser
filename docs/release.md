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
| Visibility | Private |
| Release tags and releases | None (`0` tags, `0` releases) |
| Anonymous GitHub API | HTTP 404 |
| Anonymous `git ls-remote` | Fails with `Repository not found` and authentication failed |
| Anonymous fresh consumer | Blocked |

Do not count an authenticated run, a local path dependency, or a temporary
fixture repository as anonymous verification. A release requires a fresh
consumer that fetches the canonical repository and a release tag without
private credentials.

## Blood v0.0.23 pin selector

Blood v0.0.23 accepts only 40-character lowercase hex Git commit IDs for Git
dependencies. The canonical repository uses SHA-1. Start from the canonical
URL and fill the marked gates before running the consumer:

```blood
Dep {
    name: "bfuser"
    source: .Git {
        url: "https://github.com/vinimdocarmo/bfuser.git"
        tag: "v0.1.0"
        path: "<gate: package path if not the repository root>"
    }
    caps: [] // <gate: replace with the capabilities bfuser declares>
    allow_ffi: true
}
```

For a commit pin, replace `tag` with the full 40-character lowercase SHA-1:

```blood
        rev: "<gate: 40-character lowercase commit SHA-1>"
```

Omit `path` when the package is at the repository root. Keep `tag` and `rev`
separate. Blood accepts the exact tag name written in `tag`. This project uses
semver tags named `vX.Y.Z`, so `tag` must be `vX.Y.Z`. A lookup for another
spelling such as `0.1.0` fails when only `v0.1.0` exists. Blood does not accept
semver ranges or a short commit SHA. The CLI form is
`blood pkg add github:vinimdocarmo/bfuser@v0.1.0` or
`blood pkg add github:vinimdocarmo/bfuser@<40-hex>`, with `--path`, `--caps`,
and `--allow-ffi` matching the gates above.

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
| `allow_ffi` | `true` for the FFI dependency |
| `path` | The package subdirectory when the package is not at the repository root |

Verify a clean checkout with a fresh package cache:

```sh
cache="$(mktemp -d)"
export BLOOD_PKG_CACHE="$cache"
blood pkg fetch
blood --frozen pkg lock
blood pkg info bfuser
```

Keep `BLOOD_PKG_CACHE` set for `blood check`, `blood test`, and `blood build`.
`blood pkg fetch` rejects a lock whose commit does not match its tag and
rejects a content hash mismatch. `blood --frozen pkg lock` refuses to fetch or
update and requires the provenance receipt written by the preceding fetch in
the same cache. Do not use plain `blood pkg lock` as a verification step. It
rewrites a tampered lock with fresh resolved values.

Compare `commit` with the canonical repository before publishing evidence:

```sh
git rev-parse vX.Y.Z^{commit}
```

## FFI authority

The dependency package declares the C surface in its manifest. The probe on
`task/linux-ffi-probe` used this shape:

```blood
ffi: Ffi {
    symbols: ["<gate: exact or trailing-wildcard C symbols>"]
    linux: Link {
        c_sources: ["<gate: C sources inside the package>"]
        c_flags: ["<gate: required C flags>"]
    }
}
```

The consumer grants authority in its `Dep` and provides exported services at
the root:

- Set `allow_ffi: true` on the bfuser `Dep`. Blood requires this for external
  FFI dependencies, including indirect ones. With `allow_ffi`, a `main` or test
  can `provide` a direct dependency's service without holding `ffi`.
- Grant only the capabilities that the landed bfuser manifest declares. Do not
  copy the probe's `caps: []` before checking that manifest.
- Root-provide each exported `extern service` that bfuser requires. The Linux
  package exports `bfuser.linux.NativeMountSyscalls`,
  `bfuser.linux.NativeWritevSys`, and `bfuser.mount_helper.Native`;
  production wiring also provides
  `bfuser.linux.MountSyscalls.Native`, `bfuser.linux.Kernel.Libc`,
  `bfuser.linux.MountHelperHost.Live`, `std.os.Libc`, and `std.sys.Host`.
- `bfuser.linux.mount` and `MountHelperHost.Live` need `.Fs`, `.Env`, and
  `.Process`; grant those on the bfuser `Dep` or through `Grant` rules. A
  consumer that root-provides `std.os.Libc` also needs `ffi: Ffi {}` in its
  own manifest; `allow_ffi: true` on the bfuser `Dep` grants its C services.
- Keep raw pointers and `std.Unsafe` out of the fetched package. The probe
  needed a C wrapper for child-only mount-helper socket inheritance and for
  receiving `/dev/fuse` through `SCM_RIGHTS`. Blood builds `c_sources` from the
  fetched package during the normal build. The package currently declares the
  helper symbols under `bfuser_mount_helper_*`, builds
  `native/mount_helper.c` and `native/linux_writev.c`, and does not link libfuse.

The final bfuser package path, version, capability list in the package
manifest, and frozen consumer entry points remain gates until the package
foundation and Linux backend branches land on the canonical repository.

## Fresh consumer procedure

1. Create the consumer outside any bfuser checkout. Use only the canonical
   `.Git` URL. Do not use `.Path`, a sibling checkout, a local fixture
   repository, `BLOOD_PKG_ALLOW_LOCAL=1`, or private credentials in the fixture.
2. Fill every gate from the landed branches. If a gate is open, record the
   check as blocked instead of guessing a package path, service name, or
   capability.
3. Resolve and commit the consumer manifest and `package.lock`. Use a fresh
   `BLOOD_PKG_CACHE`, then run the lock verification commands above. While the
   canonical repository is private, anonymous fetch fails and the check stays
   blocked.
4. Run `blood check`, `blood test`, `blood build <entry>`, and the protocol and
   real-mount checks through the consumer's normal build on GNU/Linux x86-64 and
   arm64. Let Blood build any C wrapper from the fetched package. Record the
   kernel, FUSE ABI, mount mode, privilege, helper, `/dev/fuse`, worker, and
   descriptor metadata required by the parity matrix. Record emulated x86-64 as
   emulated, not as native hardware.
5. Before tagging, run the commit-pin consumer on x86-64 and arm64. After the
   canonical tag exists, run an independent tag-pin consumer and an independent
   commit-pin consumer on both architectures. Record the selector, manifest
   URL and path, lock `ref`, `commit`, and `hash`, exact command, environment,
   and outcome.
6. Store each run under the parity evidence directory using the evidence
   template from issue #13. Update the parity matrix with the shipped bfuser
   revision and version, Blood `0.0.23`, target, environment, and evidence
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

## Open gates for the future consumer fixture

The separate consumer fixture still needs these inputs before it can be
committed and exercised:

- The final `package.blood` path, manifest `version`, and capability list from
  the package foundation and Linux backend branches.
- The FFI `symbols`, Linux `c_sources`, `c_flags`, exported service names for
  root `provide`, and public entry points for protocol and real-mount checks.
- The parity matrix and evidence paths from issue #13 and live environment
  records from issue #14.
- Anonymous access to the canonical repository and at least one canonical
  release tag. The repository is currently private with no tags.
- The fixture itself: a separate Blood v0.0.23 project for each pin selector,
  checked-in `package.lock` files, normal build and run commands, and
  `F-x64` and `F-arm64` evidence records.

[evidence-decision]: https://github.com/vinimdocarmo/bfuser-sha256-archive/issues/7
[publishing-decision]: https://github.com/vinimdocarmo/bfuser-sha256-archive/issues/10
