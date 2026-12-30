# Mount-free library suite

A filesystem author can typecheck, lint, run the deterministic mount-free suite covering the FUSE protocol codec, INIT negotiation, session dispatch, reply lifetimes, interrupts, callbacks and defaults, notifier gating, backing eligibility, deterministic seeded simulation/fault injection, zero-allocation hot-path budget proofs, and example CLI parsing, and run the mechanical TigerStyle checker without `/dev/fuse`, a mount helper, mount privileges, or Linux.

## Sub-features

- `mfree-check` typechecks the workspace and reports `ok: check`.
- `mfree-lint` reports `ok: 0 lint findings` and exits `0`.
- `mfree-suite` runs every non-live test with `--skip-tag live` and reports zero failures/refusals.
- `mfree-protocol` targets the pure FUSE protocol codec tests.
- `mfree-session` targets session dispatch, reply, interrupt, and teardown tests.
- `mfree-simulation` targets the deterministic seeded simulation/fault-injection suite, including `@budget(max_heap_allocs: 0)` hot-path proofs.
- `mfree-callbacks` targets callback defaults and example CLI parser tests.
- `mfree-checker` runs the mechanical TigerStyle checker self-test and the default library-core plus native C bridge check.

## How to get to it (user POV)

- Run `blood check` from the repository root.
- Run `blood lint` from the repository root.
- Run `blood test --skip-tag live` from the repository root.
- Run `blood test protocol_tests.blood`, `blood test session_tests.blood`, `blood test simulation_tests.blood`, or `blood test examples/hello_cli_tests.blood` for a focused slice.
- Run `python3 scripts/check-tigerstyle.py --self-test` and `python3 scripts/check-tigerstyle.py` from the repository root.
- Run `.agents/skills/verify-bfuser/scripts/control-bfuser doctor` for preflight.

## Driving it with control-bfuser

Preconditions:

- `control-bfuser doctor` exits `0`, prints `toolchain=0.0.27`, and reports `mode=mount-free`, `mode=live-linux`, or `mode=live-docker`.
- `BFUSER_VERIFY_RUN_ID` and `BFUSER_VERIFY_EVIDENCE` are exported for this run.
- No `/dev/fuse`, Linux host, mount helper, or root privilege is required for this feature.

- **Doctor.** Run `.agents/skills/verify-bfuser/scripts/control-bfuser doctor`. Exit code `0`; output contains `blood_version=blood 0.0.27 ...`, `mode=mount-free`, `mode=live-linux`, or `mode=live-docker`, and `doctor: ok`.
- **Typecheck launch.** Run `.agents/skills/verify-bfuser/scripts/control-bfuser capture --feature mount-free-suite --label check -- blood check`. Exit code `0`; stdout is `ok: check`.
- **Lint.** Run `.agents/skills/verify-bfuser/scripts/control-bfuser capture --feature mount-free-suite --label lint -- blood lint`. Exit code `0`; stdout is `ok: 0 lint findings`. Any diagnostic in output is reviewed, not ignored.
- **Full mount-free suite.** Run `.agents/skills/verify-bfuser/scripts/control-bfuser capture --feature mount-free-suite --label suite -- env BLOOD_NO_VERDICT_CACHE=1 blood test --skip-tag live`. Exit code `0`; the final summary line begins `ok ` and contains `failed=0` and `refused=0`; on GNU/Linux it also contains `skipped=0`. On macOS the Linux-only `bfuser.linux.real` transport tests may appear as `skipped ... target os mismatch (requires linux)`; record them as skipped, not passed.
- **Simulation target.** Run `.agents/skills/verify-bfuser/scripts/control-bfuser capture --feature mount-free-suite --label simulation -- blood test simulation_tests.blood`. Exit code `0`; summary contains `failed=0` and a nonzero passed count, covering seeded protocol/session streams, fault injection, capacity saturation, and zero-allocation budget proofs.
- **Protocol codec target.** Run `.agents/skills/verify-bfuser/scripts/control-bfuser capture --feature mount-free-suite --label protocol -- blood test protocol_tests.blood`. Exit code `0`; summary contains `failed=0` and a nonzero passed count.
- **Session target.** Run `.agents/skills/verify-bfuser/scripts/control-bfuser capture --feature mount-free-suite --label session -- blood test session_tests.blood`. Exit code `0`; summary contains `failed=0`.
- **Callback defaults target.** Run `.agents/skills/verify-bfuser/scripts/control-bfuser capture --feature mount-free-suite --label callbacks -- blood test filesystem_tests.blood`. Exit code `0`; summary contains `failed=0`.
- **Example CLI parser target.** Run `.agents/skills/verify-bfuser/scripts/control-bfuser capture --feature mount-free-suite --label hello-cli -- blood test examples/hello_cli_tests.blood`. Exit code `0`; summary contains `passed=` with a nonzero count and `failed=0`.
- **TigerStyle checker.** Run `.agents/skills/verify-bfuser/scripts/control-bfuser capture --feature mount-free-suite --label checker -- bash -c 'python3 scripts/check-tigerstyle.py --self-test && python3 scripts/check-tigerstyle.py'`. Exit code `0`; stdout contains `tigerstyle self-test: passed` and `tigerstyle: N file(s) clean` for the default root library `.blood` files plus `native/linux_writev.c`.
- **Proof.** Confirm the captured artifacts exist with `ls -la "$BFUSER_VERIFY_EVIDENCE/$BFUSER_VERIFY_RUN_ID/mount-free-suite"`. Each label has `.meta`, `.stdout`, `.stderr`, and `.exit`; the suite `.meta` records the command, git revision, host OS/architecture, and timestamps.

## Gotchas

- On macOS, building a runnable example binary with `blood build bfuser_example_hello.main` fails at link with undefined `_bfuser_slice_ref`, `_bfuser_writev`, and `_umount2`. That is the out-of-scope Linux mount adapter, not a mount-free regression. Run live features through the Docker lane with `--runner docker` when `doctor` reports `mode=live-docker`; never substitute these mount-free tests for live proof.
- `--skip-tag live` excludes live-tagged tests, and Linux-only tests selected on macOS skip with `target os mismatch (requires linux)`. A skip is never a pass; on GNU/Linux CI the full mount-free suite has `skipped=0`.
- Test verdicts can be cached (`cached=...`). Use `BLOOD_NO_VERDICT_CACHE=1` for fresh proof execution.
- `blood check` writes the gitignored `.blood/` cache; the doctor itself is read-only and creates nothing.
- `blood lint` baseline is clean (`ok: 0 lint findings`). Do not suppress unexpected diagnostics; any finding is drift or a regression to review.
- `scripts/check-tigerstyle.py` defaults to root non-test library `.blood` files plus `native/linux_writev.c`; pass explicit paths to check a subset. It does not replace assertions, allocation budgets, or live verification.
