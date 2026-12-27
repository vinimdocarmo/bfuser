# Run XFSTESTS-async-arm64-20261227-e

- Run ID: XFSTESTS-async-arm64-20261227-e
- Lane: XFSTESTS-async (final arm64 fuse-xfstests evidence; fixture failures fixed by `bd0eb9f`)
- Scope: Final pinned `fuse-xfstests` async full three-phase run through `examples/simple` at code commit `bd0eb9f0932f48dabcab72877c26ec4c5b300b12` merged into integration `775654b9ff72dd879ae53384808384aae454c51c` (based on `e589b4d337fcb5ad6ff20893266cac591d519b58`), in privileged Linux arm64 containers with kernel `7.0.14-linuxkit`, fresh data dirs, and no host mounts. Fixture parity evidence on arm64 only: main summary reports only linuxkit environment-limited `generic/633`; ACL reports `Passed all 15 tests`; idmapped `generic/656` and `698` pass, with `633`/`644`/`689` environment-limited and `696`/`697` failing only on the upstream linuxkit kernel O_TMPFILE EOVERFLOW limitation (upstream commit `539dce114465`), `699` not run. Runner `exit_status=1` from those environment/upstream-kernel limitations. No x86-64 xfstests, canonical fetched-consumer, all-row, or full-parity claim. This supersedes the historical `e589b4d` baseline in [XFSTESTS-async-arm64-20261227-d](XFSTESTS-async-arm64-20261227-d.md), where `generic/696`/`697` fixture failures were fixed by `bd0eb9f`.
- Outcome: fail (fixture tests pass on arm64; only linuxkit environment limitations generic/633/644/689 and upstream-kernel idmapped 696/697 EOVERFLOW remain; runner exit_status 1; not full parity)
- Started at (UTC): 2026-12-27T18:53:27Z

## Metadata

- bfuser revision: `775654b9ff72dd879ae53384808384aae454c51c` (integration merge; code fix `bd0eb9f0932f48dabcab72877c26ec4c5b300b12`, base `e589b4d337fcb5ad6ff20893266cac591d519b58`, binary sha256 `0bb1bc2e0f67d38744c905ecef75d035e8c8678c33418e4e5b1d1976fb69ae88`)
- Reference revision: b5b0f1d681914755582087bfe8b86bf754ff6509
- Blood version: not printed in captured metadata (arm64 target toolchain Blood 0.0.23)
- Target: `linux-arm64`
- CPU mode: default fixture build
- libc: n/a (not captured in these logs)
- Kernel: `Linux 7.0.14-linuxkit aarch64` (checker `PLATFORM` hostname `7be75aed561d`; `Linux/aarch64 ... 7.0.14-linuxkit #1 SMP PREEMPT Mon Nov 16 18:31:34 UTC 2026`)
- FUSE ABI ceiling: not captured in these logs
- Negotiated ABI: not captured in these logs (`examples/simple` does not log INIT)
- Negotiated capabilities: not captured in these logs
- Mount mode: `fusermount3` fixture mode (`mount_mode=fusermount3`, `fuser_default_suid=omitted-linuxkit`); helper version not printed in metadata
- Helper version: n/a (metadata records `fusermount3` mode only)
- Privilege: uid 0 from metadata; capabilities/user namespace not captured in these logs
- /dev/fuse: n/a (not captured in these logs; `FSTYP -- fuse.fuser`)
- /etc/fuse.conf: n/a (not captured in these logs)
- Workers: n/a (not printed in metadata; `examples/simple` session-thread async default fixture)
- Descriptor mode: n/a (not printed in metadata)
- Connection kind: n/a (not printed in metadata; `examples/simple` fixture)
- Backing mode: n/a (not printed in metadata; `examples/simple --data-dir` Blood-native store)
- Suite revisions: fuse-xfstests ref `fleetfs-xfs-v2026.03.20`, commit `2fde5edbff502197ec41d90c4b97dc0d961854f0`; reference runner `fuser:xfstests.sh@b5b0f1d681914755582087bfe8b86bf754ff6509`; pjdfstest `d3beed6f5f15c204a8af3df2f518241931a42e94`
- Filters and exclusions: `main: upstream xfstests-exclusions.txt` (58 pinned entries logged as `[expunged]`); `idmapped: -g idmapped -e generic/645`; `acl: -g acl`; no test edits or added exclusions. Selection: 723 main (781 auto minus 58 pinned exclusions) + 8 idmapped + 15 ACL = 746 tests.
- Command: `bash /work/scripts/live/run-xfstests.sh --fixture /tmp/xfstests-acl-async-fixture.conf --suite-dir /code/live-suites/fuse-xfstests --results-dir /tmp/xfstests-acl-results-async --variant async-session-thread`; fixture metadata records `disposable_root=/var/tmp/xfstests-acl-async-root`, `mount_command=/tmp/bfuser-example-simple`, `mount_mode=fusermount3`, API option `--async` (exact outer container wrapper/timeout prefix is not in the preserved logs).

Exact captured metadata:

```text
suite=fuse-xfstests
suite_ref=fleetfs-xfs-v2026.03.20
suite_revision=2fde5edbff502197ec41d90c4b97dc0d961854f0
reference_revision=b5b0f1d681914755582087bfe8b86bf754ff6509
upstream_script=fuser:xfstests.sh@b5b0f1d681914755582087bfe8b86bf754ff6509
variant=async-session-thread
api_option=--async
target=linux-arm64
kernel=7.0.14-linuxkit
uid=0
fixture=/tmp/xfstests-acl-async-fixture.conf
disposable_root=/var/tmp/xfstests-acl-async-root
mount_command=/tmp/bfuser-example-simple
mount_mode=fusermount3
fuser_default_suid=omitted-linuxkit
exclusions=/tmp/xfstests-acl-results-async/xfstests-exclusions.txt
filters_and_exclusions=main: upstream xfstests-exclusions.txt; idmapped: -g idmapped -e generic/645; acl: -g acl
results=/tmp/xfstests-acl-results-async
started_at=2026-12-27T18:53:27Z
```

## Results

The full three-phase run completed and the evidence directory preserves the three phase result logs, `check.time`, mount logs, exclusion snapshot, runner status, and pjdfstest logs. `exit_status` is `1` because environment-limited/upstream-kernel failures remain. `generic/696` and `generic/697` pass in the main phase; the historical `e589b4d` fixture failures are fixed. In the idmapped phase they fail only with `openat_tmpfile_supported - Value too large for defined data type` EOVERFLOW logs and no `is_ixgrp` failure.

| Phase | Outcome | Observed result | Notes |
| --- | --- | --- | --- |
| main | fail | `Ran: 723`, `Not run: 563`, `Failures: generic/633`, `Failed 1 of 723 tests`; 159 timed passes, 1 failed, 563 not run, 58 expunged | xfstests summary reports only `generic/633` failed (linuxkit FUSE `security.capability` getxattr EINVAL, environment-limited); 722/723 not failed by xfstests denominator, 563 are explicitly `Not run`, not executed passes |
| idmapped | fail | `Ran: 8`, `Not run: 1` (`generic/699`), `Failures: generic/633 generic/644 generic/689 generic/696 generic/697`, `Failed 5 of 8 tests`; passed `generic/656`, `generic/698`; `generic/645` expunged by `-e` | `633`/`644`/`689` environment-limited (fscaps/setxattr idmap); `696`/`697` fail only with upstream linuxkit kernel `openat_tmpfile_supported` EOVERFLOW (commit `539dce114465`), not fixture failures |
| acl | pass (12 executed pass, 0 fail, 3 not run; xfstests reports `Passed all 15 tests`) | `Ran: 15`, `Not run: 3` (`generic/026`, `077`, `449`), `Passed all 15 tests`; 12 executed passes, 0 failures | `generic/697` passes; all 15 tests reported passed with 3 not run |

Exact main check summary (`async`; `Kernel version: 7.0.14-linuxkit`):

```text
Kernel version: 7.0.14-linuxkit
Sun Dec 27 19:06:20 UTC 2026
Ran: generic/001 generic/002 generic/004 generic/005 generic/008 generic/009 generic/010 generic/012 generic/013 generic/014 generic/015 generic/016 generic/017 generic/018 generic/020 generic/021 generic/022 generic/023 generic/024 generic/025 generic/026 generic/027 generic/028 generic/029 generic/030 generic/031 generic/032 generic/033 generic/034 generic/035 generic/036 generic/037 generic/038 generic/039 generic/040 generic/041 generic/042 generic/043 generic/044 generic/045 generic/046 generic/047 generic/048 generic/049 generic/050 generic/051 generic/052 generic/053 generic/054 generic/055 generic/056 generic/057 generic/058 generic/059 generic/060 generic/061 generic/063 generic/064 generic/065 generic/066 generic/067 generic/068 generic/071 generic/072 generic/073 generic/075 generic/076 generic/077 generic/078 generic/079 generic/080 generic/081 generic/082 generic/083 generic/084 generic/085 generic/087 generic/088 generic/090 generic/091 generic/092 generic/093 generic/094 generic/095 generic/096 generic/097 generic/098 generic/100 generic/101 generic/102 generic/104 generic/106 generic/107 generic/108 generic/110 generic/111 generic/112 generic/113 generic/114 generic/115 generic/116 generic/118 generic/119 generic/121 generic/122 generic/123 generic/124 generic/125 generic/126 generic/128 generic/129 generic/131 generic/132 generic/133 generic/134 generic/135 generic/136 generic/137 generic/138 generic/139 generic/140 generic/141 generic/142 generic/143 generic/144 generic/145 generic/146 generic/147 generic/148 generic/149 generic/150 generic/151 generic/152 generic/153 generic/154 generic/155 generic/156 generic/157 generic/158 generic/159 generic/160 generic/161 generic/162 generic/163 generic/164 generic/165 generic/166 generic/167 generic/168 generic/169 generic/170 generic/171 generic/172 generic/173 generic/174 generic/175 generic/176 generic/177 generic/178 generic/179 generic/180 generic/181 generic/182 generic/183 generic/184 generic/185 generic/186 generic/187 generic/188 generic/189 generic/190 generic/191 generic/192 generic/193 generic/194 generic/195 generic/196 generic/197 generic/198 generic/199 generic/200 generic/201 generic/202 generic/203 generic/204 generic/205 generic/206 generic/207 generic/209 generic/210 generic/211 generic/212 generic/213 generic/214 generic/215 generic/216 generic/217 generic/218 generic/219 generic/220 generic/221 generic/222 generic/223 generic/224 generic/225 generic/226 generic/227 generic/228 generic/229 generic/230 generic/231 generic/232 generic/233 generic/234 generic/235 generic/236 generic/237 generic/238 generic/239 generic/240 generic/241 generic/242 generic/243 generic/244 generic/245 generic/246 generic/247 generic/248 generic/249 generic/250 generic/251 generic/252 generic/253 generic/254 generic/255 generic/256 generic/257 generic/258 generic/259 generic/260 generic/261 generic/262 generic/263 generic/264 generic/265 generic/266 generic/267 generic/268 generic/269 generic/270 generic/271 generic/272 generic/273 generic/274 generic/275 generic/276 generic/277 generic/278 generic/279 generic/280 generic/281 generic/282 generic/283 generic/284 generic/285 generic/286 generic/287 generic/288 generic/289 generic/290 generic/291 generic/292 generic/293 generic/295 generic/296 generic/297 generic/298 generic/299 generic/300 generic/301 generic/302 generic/303 generic/304 generic/305 generic/307 generic/308 generic/309 generic/311 generic/312 generic/313 generic/314 generic/315 generic/316 generic/317 generic/318 generic/320 generic/321 generic/322 generic/324 generic/325 generic/326 generic/327 generic/328 generic/329 generic/330 generic/331 generic/332 generic/333 generic/334 generic/335 generic/336 generic/337 generic/338 generic/340 generic/341 generic/342 generic/343 generic/344 generic/345 generic/346 generic/347 generic/348 generic/352 generic/353 generic/354 generic/355 generic/356 generic/357 generic/358 generic/359 generic/360 generic/361 generic/362 generic/363 generic/364 generic/365 generic/366 generic/368 generic/369 generic/370 generic/371 generic/372 generic/373 generic/374 generic/376 generic/377 generic/378 generic/379 generic/380 generic/381 generic/382 generic/383 generic/384 generic/385 generic/386 generic/387 generic/388 generic/390 generic/392 generic/393 generic/395 generic/396 generic/397 generic/398 generic/399 generic/400 generic/401 generic/402 generic/403 generic/404 generic/405 generic/406 generic/407 generic/408 generic/409 generic/410 generic/411 generic/412 generic/413 generic/414 generic/415 generic/416 generic/417 generic/418 generic/419 generic/420 generic/421 generic/422 generic/423 generic/425 generic/427 generic/428 generic/429 generic/430 generic/431 generic/432 generic/433 generic/434 generic/435 generic/436 generic/437 generic/439 generic/440 generic/441 generic/443 generic/445 generic/446 generic/447 generic/448 generic/449 generic/450 generic/451 generic/453 generic/454 generic/455 generic/456 generic/457 generic/458 generic/459 generic/461 generic/462 generic/463 generic/464 generic/465 generic/466 generic/468 generic/469 generic/470 generic/472 generic/474 generic/475 generic/478 generic/479 generic/480 generic/481 generic/482 generic/483 generic/484 generic/485 generic/486 generic/487 generic/488 generic/489 generic/490 generic/491 generic/492 generic/493 generic/494 generic/495 generic/496 generic/497 generic/498 generic/499 generic/500 generic/501 generic/502 generic/503 generic/505 generic/506 generic/507 generic/508 generic/509 generic/510 generic/511 generic/512 generic/513 generic/514 generic/515 generic/516 generic/517 generic/518 generic/520 generic/523 generic/524 generic/525 generic/526 generic/527 generic/528 generic/529 generic/530 generic/532 generic/533 generic/534 generic/535 generic/536 generic/537 generic/538 generic/539 generic/540 generic/541 generic/542 generic/543 generic/544 generic/545 generic/546 generic/547 generic/548 generic/549 generic/550 generic/552 generic/553 generic/554 generic/555 generic/556 generic/557 generic/558 generic/559 generic/560 generic/561 generic/562 generic/563 generic/565 generic/566 generic/567 generic/568 generic/569 generic/570 generic/571 generic/572 generic/573 generic/574 generic/575 generic/576 generic/577 generic/578 generic/579 generic/580 generic/581 generic/582 generic/583 generic/584 generic/585 generic/586 generic/587 generic/588 generic/589 generic/590 generic/591 generic/592 generic/593 generic/594 generic/595 generic/596 generic/599 generic/600 generic/601 generic/602 generic/603 generic/604 generic/605 generic/606 generic/607 generic/608 generic/609 generic/610 generic/611 generic/612 generic/613 generic/614 generic/615 generic/616 generic/617 generic/618 generic/619 generic/620 generic/621 generic/622 generic/623 generic/624 generic/625 generic/626 generic/627 generic/628 generic/629 generic/630 generic/632 generic/633 generic/634 generic/635 generic/636 generic/637 generic/638 generic/639 generic/640 generic/641 generic/643 generic/644 generic/645 generic/646 generic/647 generic/648 generic/649 generic/651 generic/652 generic/653 generic/654 generic/655 generic/656 generic/657 generic/658 generic/659 generic/660 generic/661 generic/662 generic/663 generic/664 generic/665 generic/666 generic/667 generic/668 generic/669 generic/670 generic/671 generic/672 generic/673 generic/674 generic/675 generic/677 generic/678 generic/679 generic/680 generic/681 generic/682 generic/683 generic/684 generic/685 generic/686 generic/687 generic/688 generic/689 generic/690 generic/691 generic/692 generic/693 generic/694 generic/695 generic/696 generic/697 generic/698 generic/699 generic/700 generic/701 generic/702 generic/703 generic/704 generic/705 generic/706 generic/708 generic/709 generic/710 generic/711 generic/712 generic/713 generic/714 generic/715 generic/716 generic/717 generic/718 generic/719 generic/720 generic/721 generic/722 generic/723 generic/724 generic/725 generic/726 generic/727 generic/728 generic/729 generic/730 generic/731 generic/733 generic/734 generic/735 generic/737 generic/738 generic/739 generic/740 generic/741 generic/742 generic/743 generic/744 generic/745 generic/746 generic/747 generic/748 generic/749 generic/751 generic/752 generic/753 generic/754 generic/755 generic/757 generic/758 generic/761 generic/762 generic/763 generic/764 generic/765 generic/766 generic/767 generic/768 generic/769 generic/770 generic/771 generic/772 generic/773 generic/774 generic/775 generic/776 generic/778 generic/779 generic/781 generic/782 generic/783 generic/784 generic/785 generic/786 generic/787 generic/788 generic/789 generic/790 generic/791
...
Not run: generic/009 generic/012 generic/014 generic/015 generic/016 generic/017 generic/018 generic/021 generic/022 generic/025 generic/026 generic/027 generic/031 generic/032 generic/034 generic/038 generic/039 generic/040 generic/041 generic/042 generic/043 generic/044 generic/045 generic/046 generic/047 generic/048 generic/049 generic/050 generic/051 generic/052 generic/054 generic/055 generic/056 generic/057 generic/058 generic/059 generic/060 generic/061 generic/063 generic/064 generic/065 generic/066 generic/067 generic/068 generic/072 generic/073 generic/076 generic/077 generic/078 generic/079 generic/081 generic/082 generic/083 generic/085 generic/090 generic/092 generic/093 generic/094 generic/096 generic/101 generic/102 generic/104 generic/106 generic/107 generic/108 generic/110 generic/111 generic/114 generic/115 generic/116 generic/118 generic/119 generic/121 generic/122 generic/129 generic/134 generic/136 generic/137 generic/138 generic/139 generic/140 generic/142 generic/143 generic/144 generic/145 generic/146 generic/147 generic/148 generic/149 generic/150 generic/151 generic/152 generic/153 generic/154 generic/155 generic/156 generic/157 generic/158 generic/159 generic/160 generic/161 generic/162 generic/163 generic/164 generic/165 generic/166 generic/167 generic/168 generic/170 generic/171 generic/172 generic/173 generic/174 generic/175 generic/176 generic/177 generic/178 generic/179 generic/180 generic/181 generic/182 generic/183 generic/185 generic/186 generic/187 generic/188 generic/189 generic/190 generic/191 generic/194 generic/195 generic/196 generic/197 generic/199 generic/200 generic/201 generic/202 generic/203 generic/204 generic/205 generic/206 generic/211 generic/213 generic/216 generic/217 generic/218 generic/219 generic/220 generic/222 generic/223 generic/224 generic/225 generic/226 generic/227 generic/228 generic/229 generic/230 generic/231 generic/232 generic/233 generic/234 generic/235 generic/238 generic/239 generic/240 generic/242 generic/243 generic/244 generic/250 generic/251 generic/252 generic/253 generic/254 generic/255 generic/256 generic/259 generic/260 generic/261 generic/262 generic/264 generic/265 generic/266 generic/267 generic/268 generic/269 generic/270 generic/271 generic/272 generic/273 generic/274 generic/275 generic/276 generic/277 generic/278 generic/279 generic/280 generic/281 generic/282 generic/283 generic/284 generic/287 generic/288 generic/289 generic/290 generic/291 generic/292 generic/293 generic/295 generic/296 generic/297 generic/298 generic/299 generic/300 generic/301 generic/302 generic/303 generic/304 generic/305 generic/311 generic/312 generic/315 generic/316 generic/320 generic/321 generic/322 generic/324 generic/325 generic/326 generic/327 generic/328 generic/329 generic/330 generic/331 generic/332 generic/333 generic/334 generic/335 generic/336 generic/338 generic/341 generic/342 generic/343 generic/347 generic/348 generic/352 generic/353 generic/356 generic/357 generic/358 generic/359 generic/361 generic/365 generic/368 generic/369 generic/370 generic/371 generic/372 generic/373 generic/374 generic/376 generic/379 generic/380 generic/381 generic/382 generic/383 generic/384 generic/385 generic/386 generic/387 generic/388 generic/390 generic/392 generic/395 generic/396 generic/397 generic/398 generic/399 generic/400 generic/402 generic/404 generic/405 generic/406 generic/407 generic/408 generic/409 generic/410 generic/411 generic/413 generic/414 generic/415 generic/416 generic/417 generic/418 generic/419 generic/421 generic/425 generic/427 generic/429 generic/435 generic/440 generic/441 generic/447 generic/449 generic/450 generic/453 generic/454 generic/455 generic/456 generic/457 generic/458 generic/459 generic/461 generic/462 generic/463 generic/466 generic/468 generic/470 generic/472 generic/474 generic/475 generic/479 generic/480 generic/481 generic/482 generic/483 generic/484 generic/485 generic/487 generic/488 generic/489 generic/491 generic/492 generic/493 generic/494 generic/495 generic/496 generic/497 generic/498 generic/499 generic/500 generic/501 generic/502 generic/503 generic/505 generic/506 generic/507 generic/508 generic/509 generic/510 generic/511 generic/512 generic/513 generic/514 generic/515 generic/516 generic/517 generic/518 generic/520 generic/525 generic/526 generic/527 generic/530 generic/534 generic/535 generic/536 generic/537 generic/538 generic/540 generic/541 generic/542 generic/543 generic/544 generic/545 generic/546 generic/547 generic/548 generic/549 generic/550 generic/552 generic/553 generic/554 generic/555 generic/556 generic/557 generic/558 generic/559 generic/560 generic/561 generic/562 generic/563 generic/566 generic/569 generic/570 generic/572 generic/573 generic/574 generic/575 generic/576 generic/577 generic/578 generic/579 generic/580 generic/581 generic/582 generic/583 generic/584 generic/585 generic/587 generic/588 generic/589 generic/590 generic/592 generic/593 generic/594 generic/595 generic/596 generic/599 generic/600 generic/601 generic/602 generic/603 generic/605 generic/606 generic/607 generic/608 generic/612 generic/613 generic/614 generic/619 generic/620 generic/621 generic/622 generic/623 generic/624 generic/625 generic/626 generic/627 generic/628 generic/629 generic/630 generic/635 generic/636 generic/640 generic/641 generic/643 generic/644 generic/645 generic/646 generic/648 generic/649 generic/651 generic/652 generic/653 generic/654 generic/655 generic/656 generic/657 generic/658 generic/659 generic/660 generic/661 generic/662 generic/663 generic/664 generic/665 generic/666 generic/667 generic/668 generic/669 generic/670 generic/671 generic/672 generic/673 generic/674 generic/675 generic/677 generic/679 generic/681 generic/682 generic/686 generic/687 generic/688 generic/689 generic/690 generic/691 generic/692 generic/693 generic/694 generic/695 generic/698 generic/699 generic/700 generic/701 generic/702 generic/703 generic/704 generic/705 generic/709 generic/710 generic/711 generic/712 generic/713 generic/714 generic/715 generic/716 generic/717 generic/718 generic/719 generic/720 generic/721 generic/722 generic/723 generic/724 generic/725 generic/726 generic/727 generic/730 generic/731 generic/733 generic/734 generic/735 generic/737 generic/738 generic/739 generic/740 generic/741 generic/742 generic/743 generic/744 generic/745 generic/746 generic/747 generic/751 generic/752 generic/753 generic/757 generic/762 generic/764 generic/765 generic/766 generic/767 generic/768 generic/769 generic/770 generic/771 generic/772 generic/773 generic/774 generic/775 generic/776 generic/778 generic/779 generic/781 generic/782 generic/783 generic/784 generic/785 generic/786 generic/787 generic/788 generic/789 generic/790 generic/791
Failures: generic/633
Failed 1 of 723 tests
```

Exact ACL check summary:

```text
Ran: generic/026 generic/053 generic/077 generic/099 generic/105 generic/237 generic/307 generic/318 generic/319 generic/375 generic/389 generic/444 generic/449 generic/529 generic/697
Not run: generic/026 generic/077 generic/449
Passed all 15 tests
```

Exact idmapped check summary:

```text
Not run: generic/699
Failures: generic/633 generic/644 generic/689 generic/696 generic/697
Failed 5 of 8 tests
```

### Main-phase failures and fixed fixture tests

- `generic/633` (environment-limited): `vfstest.c: 307: fscaps - Invalid argument - failure: expected_dummy_vfs_caps_uid` and `vfstest.c: 2418: run_test - Invalid argument - failure: fscaps on regular mounts`; linuxkit FUSE `security.capability` getxattr returns EINVAL, not a fixture failure.
- `generic/696` and `generic/697` pass in the main phase (`0s` each in `check.time` / `xfstests.log`) after `bd0eb9f` fixed default ACL inheritance on non-posix mounts; the earlier `e589b4d` fixture failures are resolved.
- Idmapped `generic/696`/`697` output only `openat_tmpfile_supported - Value too large for defined data type - failure: create` from the upstream kernel guard (commit `539dce114465`, `fs: refuse O_TMPFILE creation with an unmapped fsuid or fsgid`); targeted final runs show no `is_ixgrp` failure. `generic/644`/`689` remain environment-limited idmapped fscaps/setxattr failures.
- `generic/697` passes in the ACL phase (`check.time` and `check.log`).

### Upstream expunged exclusions (58, same in sync and async)

generic/003, generic/006, generic/007, generic/011, generic/062, generic/069, generic/070, generic/074, generic/086, generic/089, generic/099, generic/103, generic/105, generic/109, generic/117, generic/120, generic/127, generic/130, generic/208, generic/294, generic/306, generic/310, generic/319, generic/323, generic/339, generic/375, generic/389, generic/391, generic/394, generic/424, generic/426, generic/438, generic/444, generic/452, generic/460, generic/467, generic/471, generic/476, generic/477, generic/504, generic/519, generic/531, generic/551, generic/564, generic/597, generic/598, generic/631, generic/642, generic/650, generic/676, generic/707, generic/732, generic/736, generic/750, generic/756, generic/759, generic/760, generic/777

### Not-run main tests (563 with reasons)

Verbatim reason counts from `full-async/xfstests.log` (full per-test log and result tree paths are below):

| Count | Reason |
| ---: | --- |
| 134 | `Reflink not supported by scratch filesystem type: fuse.fuser` |
| 90 | `require /var/tmp/xfstests-acl-async-root/run.pO3w8Z/main/scratchdev to be valid block disk` |
| 37 | `Reflink not supported by test filesystem type: fuse.fuser` |
| 31 | `disk quotas not supported by this filesystem type: fuse.fuser` |
| 28 | `No encryption support for fuse.fuser` |
| 28 | `fuse.fuser does not support shutdown` |
| 25 | `Filesystem fuse.fuser not supported in _scratch_mkfs_sized` |
| 22 | `xfs_io fiemap  failed (old kernel/wrong fs?)` |
| 15 | `xfs_io exchangerange  support is missing` |
| 14 | `swapfiles are not supported` |
| 11 | `fsverity utility required, skipped this test` |
| 8 | `Dedupe not supported by test filesystem type: fuse.fuser` |
| 6 | `Dedupe not supported by scratch filesystem type: fuse.fuser` |
| 6 | `idmapped mounts not support by fuse.fuser` |
| 6 | `require /var/tmp/xfstests-acl-async-root/run.pO3w8Z/main/scratchdev to be local device` |
| 5 | `Sparse files are not supported or do not work as expected` |
| 5 | `kernel doesn't support renameat2 syscall` |
| 5 | `xfs_io fcollapse  failed (old kernel/wrong fs?)` |
| 4 | `This test requires a valid $LOGWRITES_DEV` |
| 4 | `fuse.fuser does not support freezing` |
| 4 | `xfs_io finsert  failed (old kernel/wrong fs?)` |
| 3 | `/var/tmp/xfstests-acl-async-root/run.pO3w8Z/main/scratchdev fuse.fuser does not support -o dax=always` |
| 3 | `FITRIM not supported on /var/tmp/xfstests-acl-async-root/run.pO3w8Z/main/scratchdir` |
| 3 | `Test device is too small (0 KiB)` |
| 3 | `duperemove utility required, skipped this test` |
| 3 | `file system doesn't support chattr +i` |
| 3 | `getcap utility required, skipped this test` |
| 3 | `require /var/tmp/xfstests-acl-async-root/run.pO3w8Z/main/testdev to be valid block disk` |
| 3 | `write atomic not supported by this block device` |
| 2 | `/var/tmp/xfstests-acl-async-root/run.pO3w8Z/main/scratchdev fuse.fuser does not support -o dax` |
| 2 | `Require fcntl setdeleg support` |
| 2 | `defragmentation not supported for fstype "fuse.fuser"` |
| 2 | `fuse.fuser does not allow unrestricted byte streams for names` |
| 2 | `fuse.fuser does not support casefold feature` |
| 2 | `scsi_debug module not found` |
| 2 | `xfs_io exchangerange  -s 64k -l 64k support is missing` |
| 2 | `xfs_io pwrite doesn't support -A` |
| 1 | `/var/tmp/xfstests-acl-async-root/run.pO3w8Z/suite/src/file_attr not built` |
| 1 | `Cannot find debugfs on /sys/kernel/debug` |
| 1 | `FSTRIM not supported` |
| 1 | `Need device logical block size(4096) < fs block size(512)` |
| 1 | `Only test on sector size < half of block size` |
| 1 | `This test requires a valid $SCRATCH_LOGDEV` |
| 1 | `This test requires at least 0GB free on /var/tmp/xfstests-acl-async-root/run.pO3w8Z/main/scratchdir to run` |
| 1 | `This test requires at least 10GB free on /var/tmp/xfstests-acl-async-root/run.pO3w8Z/main/scratchdir to run` |
| 1 | `This test requires at least 4GB free on /var/tmp/xfstests-acl-async-root/run.pO3w8Z/main/testdir to run` |
| 1 | `This test requires at least 5GB free on /var/tmp/xfstests-acl-async-root/run.pO3w8Z/main/testdir to run` |
| 1 | `This test requires at least 8GB free on /var/tmp/xfstests-acl-async-root/run.pO3w8Z/main/scratchdir to run` |
| 1 | `accton utility required, skipped this test` |
| 1 | `can't mkfs fuse.fuser with geometry` |
| 1 | `file system doesn't support chattr +A` |
| 1 | `file system doesn't support chattr +ASai` |
| 1 | `file system doesn't support chattr +ia` |
| 1 | `filesystem does not support huge file size` |
| 1 | `filesystem fuse.fuser timestamp bounds are unknown` |
| 1 | `fuse.fuser does not define maximum ACL count` |
| 1 | `fuse.fuser does not have a fixed number of inodes available` |
| 1 | `fuse.fuser does not support duplicate fsid` |
| 1 | `lsattr not supported by test filesystem type: fuse.fuser` |
| 1 | `need fio >= 3.38 (found 3.36)` |
| 1 | `setcap utility required, skipped this test` |
| 1 | `test requires delayed allocation buffered writes` |
| 1 | `xfs_io chattr +i failed (old kernel/wrong fs?)` |
| 1 | `xfs_io chattr +ia failed (old kernel/wrong fs?)` |
| 1 | `xfs_io chattr +x failed (old kernel/wrong fs?)` |
| 1 | `xfs_io fiemap -a failed (old kernel/wrong fs?)` |
| 1 | `xfs_io fsmap support is missing` |
| 1 | `xfs_io label  failed (old kernel/wrong fs?)` |
| 1 | `xfs_io madvise doesn't support -R` |
| 1 | `xfs_io shutdown  failed (old kernel/wrong fs?)` |
| 1 | `xfs_io startupdate  support is missing` |
| 1 | `xfs_io swapext  not supported on fuse.fuser` |

### pjdfstest recheck (final binary)

Exact final local arm64 pjdfstest logs report `Files=205, Tests=2732`, `Result: PASS` for both variants; no exclusions or skips. This record's `async` run is accompanied by the `pjdfstest/async-session-thread` artifacts below.

```text
/code/live-suites/pjdfstest/tests/utimensat/09.t ........ ok
All tests successful.
Files=205, Tests=2732, 66 wallclock secs ( 0.28 usr  0.18 sys +  7.64 cusr  5.25 csys = 13.35 CPU)
Result: PASS
```

Exact pjdfstest variant metadata:

```text
suite=pjdfstest
suite_revision=d3beed6f5f15c204a8af3df2f518241931a42e94
reference_revision=b5b0f1d681914755582087bfe8b86bf754ff6509
upstream_script=fuser:pjdfs.sh@b5b0f1d681914755582087bfe8b86bf754ff6509
variant=async-session-thread
api_option=--async
target=linux-arm64
kernel=7.0.14-linuxkit
uid=0
mount=/tmp/pjdfs-final-async-session-thread/mnt
mount_fstype=fuse
mount_mode=fusermount3
filters_and_exclusions=none (upstream Linux pjdfs.sh runs prove -rf over all tests)
command=cd /tmp/pjdfs-final-async-session-thread/mnt && prove -rf /code/live-suites/pjdfstest/tests
started_at=2026-12-27T19:06:54Z
```

### Kernel limitation reproduction

`repro/idmap-repro.out` reproduces EOVERFLOW (errno 75) on tmpfs and ext4 idmapped mounts without `examples/simple`, and upstream `vfstest --test-setgid-create-umask` on ext4 emits the same `openat_tmpfile_supported` logs. Upstream commit `539dce114465` adds the `fsuidgid_has_mapping()` guard to `vfs_tmpfile()` before the filesystem callback. This is an upstream linuxkit kernel limitation, not a fixture failure.

## Artifact paths

- Summary: /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-acl-fixes-evidence/SUMMARY.md
- Commit patch and description: /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-acl-fixes-evidence/commit.patch, /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-acl-fixes-evidence/commit.txt
- Binary hash: /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-acl-fixes-evidence/binary-sha256.txt
- Full async metadata: /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-acl-fixes-evidence/full-async/metadata.txt
- Full async exit status: /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-acl-fixes-evidence/full-async/exit_status (`1`)
- Main result: /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-acl-fixes-evidence/full-async/results-main/check.log, /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-acl-fixes-evidence/full-async/results-main/check.time, /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-acl-fixes-evidence/full-async/results-main/check.full
- ACL result: /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-acl-fixes-evidence/full-async/results-acl/check.log, /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-acl-fixes-evidence/full-async/results-acl/check.time, /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-acl-fixes-evidence/full-async/results-acl/check.full
- Idmapped result: /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-acl-fixes-evidence/full-async/results-idmapped/check.log, /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-acl-fixes-evidence/full-async/results-idmapped/check.time, /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-acl-fixes-evidence/full-async/results-idmapped/check.full
- Phase logs: /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-acl-fixes-evidence/full-async/xfstests.log, /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-acl-fixes-evidence/full-async/xfstests_acl.log, /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-acl-fixes-evidence/full-async/xfstests_idmap.log, /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-acl-fixes-evidence/full-async/xfstests_mount.log, /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-acl-fixes-evidence/full-async/xfstests_mount_acl.log, /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-acl-fixes-evidence/full-async/xfstests_mount_idmap.log
- Exclusion snapshot: /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-acl-fixes-evidence/full-async/xfstests-exclusions.txt
- pjdfstest sync: /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-acl-fixes-evidence/pjdfstest/sync/metadata.txt, /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-acl-fixes-evidence/pjdfstest/sync/pjdfs.log, /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-acl-fixes-evidence/pjdfstest/sync/exit_status
- pjdfstest async-session-thread: /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-acl-fixes-evidence/pjdfstest/async-session-thread/metadata.txt, /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-acl-fixes-evidence/pjdfstest/async-session-thread/pjdfs.log, /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-acl-fixes-evidence/pjdfstest/async-session-thread/exit_status
- Kernel-limit repro: /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-acl-fixes-evidence/repro/idmap-repro.sh, /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-acl-fixes-evidence/repro/idmap-repro.out, /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-acl-fixes-evidence/repro/idmaptest.c, /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-acl-fixes-evidence/repro/idmapexisting.c
- Final targeted probe logs: /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-acl-fixes-evidence/targeted-final/sync.log, /private/var/folders/cj/df4ptzn97d7254n_hqkhqwm80000gn/T/opencode/bfuser-acl-fixes-evidence/targeted-final/async.log
- Hosted CI records at the same integration commit: [L-sync-x64-20261227-f](L-sync-x64-20261227-f.md), [L-sync-arm64-20261227-h](L-sync-arm64-20261227-h.md), [D-x64-20261227-a](D-x64-20261227-a.md), [D-arm64-20261227-b](D-arm64-20261227-b.md)
