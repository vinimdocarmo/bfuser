# CI

## Mount-free workflow

[`.github/workflows/mount-free.yml`](../.github/workflows/mount-free.yml) runs on
every push and pull request for `bfuser` on native GNU/Linux x86-64 and arm64.
It installs the official Blood v0.0.23 assets with SHA-256 verification and runs
the normal package commands:

- `blood check`
- `blood lint`
- `blood test --skip-tag live`

The workflow does not use `/dev/fuse`, a mount helper, mount privileges, or CPU
emulation. Tests that need a real mount or helper carry the `live` tag, so
`--skip-tag live` excludes them from selection instead of running them and
counting an unavailable environment as a pass. Live-mount suites remain in
issue #14 and do not run here.

A live-enabled run selects those tests explicitly with `blood test --tag live`
on a GNU/Linux host with accessible `/dev/fuse` and the required privileges or
helper (use `--skip-tag live-unprivileged` as root, or `--tag live-unprivileged`
as a non-root user with a helper). Live tests fail when a mount, helper handoff,
or expected mount-table effect cannot be achieved; they do not silently return a
pass. Privileged direct mounts need root or `CAP_SYS_ADMIN`, and non-root
`AutoUnmount` with the `Owner` ACL needs `fusermount3` 3.15 or later.

## Runners and prerequisites

Runner labels and private-repository behavior follow the official
[GitHub-hosted runners reference][hosted-runners] and
[GitHub Actions billing][actions-billing].

| Target | Runner label | Machine | Runner image basis |
| --- | --- | --- | --- |
| `linux-x64` | `ubuntu-24.04` | `x86_64` | [Ubuntu 24.04 image][ubuntu-x64] |
| `linux-arm64` | `ubuntu-24.04-arm` | `aarch64` | [Ubuntu 24.04 arm64 image][ubuntu-arm64] |

Both images provide the Blood Linux host floor: glibc 2.39 (requires 2.27 or
later) and Clang 16.0.6, 17.0.6, and 18.1.3 (requires 16 or later). The prebuilt
Blood compiler requires x86-64-v3 on `linux-x64`; arm64 generated code defaults
to Armv8.2-A with dot product and LSE. The workflow keeps the default CPU mode
and asserts `uname -s`, `uname -m`, and `blood --version` before running the
package commands. It also prints `clang --version` and the linked glibc version.
If the host cannot run the pinned compiler, the workflow fails rather than
falling back to emulation.

This repository is private and has GitHub Actions enabled. No self-hosted runners
are currently configured. Standard GitHub-hosted arm64 usage requires no runner
registration or repository permission beyond Actions being available, but on a
private repository it draws from the account's included compute usage and is
then billed at the standard Linux 2-core arm64 rate. The account needs included
compute usage or a valid payment method; GitHub Actions is not available for
private repositories on legacy per-repository plans. GitHub Free includes USD 12
per month of compute usage, and standard Linux rates are USD 0.006 per minute for
2-core x64 and USD 0.005 per minute for 2-core arm64 ([runner pricing][pricing],
[included usage][billing]).

If hosted `ubuntu-24.04-arm` capacity is unavailable to this account, configure a
self-hosted Linux arm64 runner and point the `linux-arm64` matrix entry at it.
Do not replace it with QEMU or cross-architecture emulation, and do not skip the
arm64 job.

## Pinned Blood assets

Both assets come from the official
[Blood v0.0.23 release][blood-release]. The workflow downloads the archive and
`SHA256SUMS.txt`, requires the matching entry to equal the pinned digest below,
verifies it with `sha256sum -c`, extracts `blood` and `std-store/sysroot.k2`,
and adds `blood` to `GITHUB_PATH`.

| Host | Asset | SHA-256 |
| --- | --- | --- |
| `linux-x86_64` | `blood-0.0.23-linux-x86_64.tar.gz` | `22bc7b4896607dfc0d69dab91db54416b94367b81646e77d12054f682866ec9a` |
| `linux-arm64` | `blood-0.0.23-linux-arm64.tar.gz` | `d91624e00ac7560d213b17b6e0e44bd147710971a15a4fbd6985bf6efb506d7e` |

`actions/checkout` is pinned to the `v7.0.1` commit SHA.

## Scope and pending evidence

`blood test` discovers `*_tests.blood` files, so executable protocol and session
tests run here. One local Linux arm64 mount-free run is recorded in
[D-arm64-20261227-a](parity/evidence/D-arm64-20261227-a.md) for deterministic
protocol cells only. No hosted CI run, x86-64 evidence, live mount, async
evidence, or parity row outcome is recorded; this workflow does not mark any
parity row as passing.

[hosted-runners]: https://docs.github.com/en/actions/reference/runners/github-hosted-runners
[actions-billing]: https://docs.github.com/en/billing/concepts/product-billing/github-actions
[pricing]: https://docs.github.com/en/billing/reference/actions-runner-pricing
[billing]: https://docs.github.com/en/billing/concepts/product-billing/github-actions#included-compute-usage-and-storage
[ubuntu-x64]: https://github.com/actions/runner-images/blob/main/images/ubuntu/Ubuntu2404-Readme.md
[ubuntu-arm64]: https://github.com/actions/runner-images/blob/main/images/ubuntu/Ubuntu2404-Arm64-Readme.md
[blood-release]: https://github.com/anomalyco/blood/releases/tag/v0.0.23
