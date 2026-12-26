# Linux FFI and mount-helper handoff probe

Task [#9](https://github.com/vinimdocarmo/bfuser-sha256-archive/issues/9), following [the GNU/Linux backend decision](https://github.com/vinimdocarmo/bfuser-sha256-archive/issues/4). Target Blood `0.0.23` (`#2104e071`). The probe package is on throwaway branch `task/linux-ffi-probe` under [`probes/linux-ffi`](https://github.com/vinimdocarmo/bfuser/tree/656ef24ffbbec589dfa7a52d76a1d0aca294d909/probes/linux-ffi); a separate consumer lives under `probes/linux-ffi-consumer` on that branch.

## Result

| Needed interaction | Direct named FFI in a fetched package | Finding |
| --- | --- | --- |
| `mount(2)` / `umount2(2)` | Works | Mounted tmpfs at `/tmp/bfuser-ffi-probe-mnt`, wrote a marker, observed the mount in `/proc/self/mounts`, read the marker, and unmounted. |
| `socketpair(2)` | Works | Declared with a `mut` `@repr(C)` two-`i32` record; filled both descriptors. |
| FUSE ioctls (`FUSE_DEV_IOC_CLONE`, `BACKING_OPEN`, `BACKING_CLOSE`) | Works at the call/ABI level | Direct variadic imports and fixed-argument C wrappers both returned the same errno on an unconnected `/dev/fuse`: clone `22` (`EINVAL`), backing-open `1` (`EPERM`), backing-close `1` (`EPERM`). A successful operation against an active FUSE connection was not exercised. |
| Child-only socket inheritance for a mount helper | Needs a C wrapper for a supported path | A fetched package cannot call `posix_spawnp` directly with Blood `Vec<str>` argv (`bare str and view str cannot cross C ABI`). `std.sys` has no public child-fd action, and the `SpawnActions` fields have no public constructor. The wrapper used `posix_spawn_file_actions_adddup2(child_sock, child_sock)` to clear `FD_CLOEXEC` only in the helper and set `_FUSE_COMMFD`. |
| Receiving `/dev/fuse` via `SCM_RIGHTS` | Needs a C wrapper | A `msghdr` needs pointers to local iovec and control buffers. Blood v0.0.23 exposes no address-of operation; `Ptr`/`MutPtr` construction and pointer arithmetic need `std.Unsafe`, which fetched packages cannot hold. The C wrapper called `recvmsg` and extracted the descriptor. |

The combined helper test spawned `/usr/bin/fusermount3 -o fsname=bfuser-ffi-probe -- /tmp/bfuser-ffi-probe-mnt`, received the FUSE descriptor, waited for the helper (status `0`), observed the mount in `/proc/self/mounts`, unmounted through direct `umount2`, and closed the received descriptor. This was run as root in a privileged container; the unprivileged setuid-helper path and `AutoUnmount` lifetime were not tested.

## C wrapper in a fetched dependency

The dependency declares `ffi: Ffi { symbols: [...], linux: Link { c_sources: ["probe.c"], c_flags: [...] } }`. The consumer adds it with `allow_ffi: true` and `caps: []`, and root-provides the exported `probe.Linux` and `probe.Wrapper` services. Blood compiled and linked the C source from the fetched package on both architectures without a local checkout.

## GitHub fetch blocker and repository migration

During the probe, the canonical `vinimdocarmo/bfuser` repository used Git's SHA-256 object format (64-character object IDs). Blood v0.0.23's package fetcher accepts only 40-character lowercase hex commit IDs (`pkg_commit_sha_ok` checks exactly 40 characters in `compiler/drive_core/workspace/lock.blood`), and `pkg_git_parse_ls_remote` rejects 64-character remote IDs. Consequently, `blood pkg lock` and `blood pkg add` failed on a real `bfuser` Git dependency with:

```text
pkg: Git revision '<64-hex-sha>' not found in https://github.com/vinimdocarmo/bfuser.git
```

The same happened with a branch selector because remote object IDs still fail the 40-character check. To isolate the FFI question, the identical probe package was pushed to a temporary private SHA-1 fixture repository at commit `8c3fa43f84e6be6a1f0d5a183694cb9e7b0b3832` (path `probes/linux-ffi`). A fresh consumer fetched and locked it, built the C wrapper, and ran all three checks successfully.

By decision [#10](https://github.com/vinimdocarmo/bfuser-sha256-archive/issues/10), the canonical `vinimdocarmo/bfuser` repository was then recreated with SHA-1 object format and this probe was carried onto its `task/linux-ffi-probe` branch at commit `656ef24ffbbec589dfa7a52d76a1d0aca294d909`. A fresh consumer fetched and locked that canonical repository and ran the same checks successfully; the temporary fixture repository was archived after the migration.

```text
direct_mount=true ioctl=true helper=true
```

## Environment

| Role | Tested setup |
| --- | --- |
| Linux arm64 | Ubuntu 24.04.5 in privileged Docker Desktop container; kernel `7.0.14-linuxkit aarch64`; glibc 2.39; Clang 18.1.3; Blood 0.0.23 (`#2104e071`); fuse3 3.14.0. Native build and execution. |
| Linux x86-64 | Same Blood 0.0.23 compiler cross-built target `linux-x64` with `BLOOD_CPU=generic` and Clang 18.1.3 targeting `x86_64-unknown-linux-gnu` against an Ubuntu 24.04 amd64 sysroot; binary ran in a privileged `linux/amd64` Ubuntu 24.04 container under Docker Desktop emulation. The released x86-64 Blood binary could not run there because the emulated CPU lacks AVX2/x86-64-v3. Not tested on native x86-64 hardware. |

## Remaining unknowns

- Native x86-64 hardware and the released x86-64 Blood compiler; the x86-64 binary ABI was exercised, but only under emulation.
- Successful `FUSE_DEV_IOC_CLONE` and backing-open/close calls against an active FUSE connection (only their error path on an unconnected device was compared).
- Unprivileged mount-helper use, `AutoUnmount` watcher lifetime, and child reaping under panic/exit.
- An exotic direct `fork`/`execl` spawn without a C wrapper was not attempted; the C `posix_spawn` action path avoids changing parent `FD_CLOEXEC` state and is the recommended wrapper shape.
