# ADR 0001: Target Blood v0.0.27 and accept the v0.0.23 drift

- Status: Accepted
- Date: 2026-12-30
- Supersedes: the Blood v0.0.23 Goal and Done-when wording of issue #1

## Context

Issue #1 was written when Blood v0.0.23 was current. The port then moved
through Blood v0.0.25, v0.0.26 and v0.0.27 in merged commits `25fe98a`,
`80cf8c0` and `660cdda`. The workspace pin, CI workflows, release docs, fetched
consumer fixture and v0.0.4 release evidence all target v0.0.27.

The source now depends on the newer toolchain. Commit `25fe98a` added the
`std.sys.IoKind.NotPermitted` arm in `errno.blood`, a variant introduced in
Blood v0.0.25. The directory reply encoders in `protocol.blood` also use a
borrow pattern that Blood v0.0.23 rejects.

## Decision

bfuser targets Blood v0.0.27 on GNU/Linux x86-64 and arm64. A clean consumer
pinned to Blood v0.0.27 is the release verification toolchain. The Blood
v0.0.23 requirement in issue #1 is an accepted toolchain-drift exception. The
operator updates the issue #1 Goal and Done-when to v0.0.27 when editing the
parent map. Historical evidence records keep the toolchain they recorded.

## Evidence: Blood v0.0.23 clean consumer probe

Probe run on 2026-12-30 against the canonical SHA-1 repository
`https://github.com/vinimdocarmo/bfuser.git`. Tag `v0.0.4` and commit
`45f43dac7efe6792ff70dfe455b253c3cce8de06` have the same package source as
`main` at `75a4401811ec37ca5ac67db522b55cbb54d1b399`. The diff contains only
`docs/release.md` and `fixtures/fetched-consumer/README.md`.

A fresh consumer was materialized with
`fixtures/fetched-consumer/materialize.sh --tag v0.0.4` and a second with
`--rev 45f43dac7efe6792ff70dfe455b253c3cce8de06`. Both manifests were changed
to `toolchain: "0.0.23"`. Results:

| Stage | Result |
| --- | --- |
| `blood pkg lock` | Pass. Both selectors produced the documented commit, hash, caps, FFI flags and callbacks. The tag lock included `refs/tags/v0.0.4`. |
| `./verify-lock.sh` | Pass under Blood v0.0.23. Fresh-cache fetch, frozen lock and `pkg info` verified commit `45f43da` and hash `blake3:082546cc4643b55b26d02dafc3b5c55081f1b59db938b4949fbde2b0add908a6`. |
| `blood pkg fetch` before lock | Fail with `pkg: manifest missing: package.lock`. Blood v0.0.23 expects the lock before fetch. `lock.sh` locks first, so the normal sequence avoids this error. |
| `blood check` and `./smoke.sh` | Fail before build on Linux arm64 with Blood `0.0.23 (#2104e071, store vintage #ce5d0f30)` and on macOS arm64 with `0.0.23 (#d1b78d0b, store vintage #ce5d0f30)`. |

The `blood check` failure has three definitions:

1. `errno.blood:238` rejects `.NotPermitted` because the v0.0.23
   `std.sys.IoKind` has 12 variants and no `NotPermitted`. A workspace check
   also rejects the matching test at `errno_tests.blood:72`.
2. `protocol.blood:2950` in `encode_directory_scratch` rejects a read of
   `scratch` while `frame` borrows it.
3. `protocol.blood:2964` in `encode_directory_plus_scratch` rejects the same
   borrow pattern.

The Linux x86-64 check was not executed directly. The downloaded v0.0.23
`linux-x86_64` compiler refused to start under this arm64 host's amd64
emulation with `blood: CPU ISA level is lower than required`. The refusal is
in the compiler front end with the same store vintage, so the build is blocked
by the same source errors, but no direct x86-64 run output was captured.

A scratch-only patch removed the `.NotPermitted` arm and test and moved the
two `scratch.directory.len()` assertions before `finish_directory_frame`. Under
Blood v0.0.23 that patch passed `blood check` and `blood test --skip-tag live`
with 463 passed and 3 Linux-only skipped on macOS arm64. The same patch fails
Blood v0.0.27 `blood check` with the error `non_exhaustive_match` because no arm
matches `NotPermitted`. One `match` cannot be exhaustive for both variant sets.

## Alternatives rejected

- Rewrite the port to compile with v0.0.23. This removes the current v0.0.25+
  error mapping, invalidates v0.0.27 CI and evidence, and conflicts with issues
  #7, #13 and #14, which run on v0.0.27.
- Support both compilers. Blood has no conditional compilation, and the
  `IoKind` match cannot cover both variant sets with one arm list. This also
  doubles the verification matrix.
- Keep the v0.0.23 condition as a hard closure gate. This blocks issue #1 on a
  compiler the repository no longer pins or tests.

## Consequences

- `README.md`, `docs/release.md`, `docs/ci.md`, `workspace.blood`, the fetched
  consumer fixture and CI remain on Blood v0.0.27.
- Evidence records that name Blood v0.0.23 remain valid for their recorded
  revisions and do not claim current-target verification.
- Issue #1 needs an operator wording update from v0.0.23 to v0.0.27, or a link
  to this record as the explicit accepted exception.
- Parity matrix row outcomes stay with issues #13 and #14. This decision
  changes no row outcome.
