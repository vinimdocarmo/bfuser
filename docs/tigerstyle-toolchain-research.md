# Blood 0.0.27 and the TigerStyle audit

The probes below record Blood 0.0.27. The repository pin moved to 0.0.29 after this
research; the source-rule split still holds because 0.0.29's caller graph and copy counters
did not change. Re-run the probes if a new rule depends on 0.0.29 lint or budget details.

Keep the Python checker for source rules and scope. Use Blood's existing `check` and `lint`
gates for typed failures and known code smells, and native budget tests for measured hot-path
regressions. Blood's caller and IR tools are useful for investigating findings; neither is a
complete recursion, work-bound, or allocation checker.

## What to enforce

| Audit finding | Practical enforcement |
| --- | --- |
| **Scope** | Select the library, `native/linux_writev.c`, production `.blood` under `examples/` (both support modules and runnable `main.blood`), and root/example manifests. Exclude `*_tests.blood` and test directories from the **style** gate. Use the source file set for whitespace, comments, and line length, including `package.blood` and `workspace.blood`. Keep the existing Blood test lane. A clean `blood check` validates the workspace and its 11 example packages but doesn't enforce this file set or style. |
| **Layer recursion** | Give layer operations their own owner in the source checker. Within a layer, resolve an unqualified call to a known namespace free helper where unambiguous. A qualified helper call must likewise resolve to the free function. Keep positive checks for direct free/receiver recursion and same-file cycles. Leave unresolved dispatch and callback edges to review; `show --callers` can corroborate cross-file named edges, but also has conservative candidates. |
| **Loop bounds and fixed work/input volume** | Recognize `for … in start..end` and `..=end` as visible trip bounds; treat literals or known caps differently from unchecked lengths and general iterators. For a stateful `loop`, look for an advancing counter and exit cap. Review the origin of each cap, work on `continue` and retry paths, nested scans, blocking calls, and aggregate bytes/items per turn. For example, [the read loop](../linux_connection.blood#L170) combines a request-byte ceiling with a retry budget; the mere presence of a range would not establish either. Exercise max-sized and over-limit inputs plus retry/saturation paths. `@budget(max_steps: N)` can catch excess executed work on a controlled fixture, but counts differ between VM and native and do not bound wait time or external work. |
| **Hot-path allocations and copies** | Maintain a coverage list for decode, dispatch, sync/deferred reply, interrupt and notification, including adapter/worker and saturation paths. Preallocate outside the sampled interval; use private `@budget(max_heap_allocs: 0)` wrappers and `std.perf.heap_allocs()` deltas inside the worker running the request. Add `max_buffer_copies` or `std.perf.buffer_copies()` where Blood's copy counter matches the invariant. For payload movement, use targeted byte/count checks or review `clone`, grow, flatten and copy sites separately: `Bytes.push_bytes` into preallocated storage passed a zero-copy budget in the probe. Counters do not establish whether bytes were copied by explicit stores, the native bridge or the kernel, or whether the hot path frees memory. |
| **Ignored operational errors** | Keep the compiler's `unhandled_failure` and lint warnings `silent_catch` / `empty_catch_swallow`. Ratchet the specific advice `silent_try_discard` in production if needed; advice alone exits 0. Review named fallbacks, discards of separately returned `Result`/status values, and cleanup policy. `unused_pure_result` is advice about discarded pure return values, not a general discarded-error check. Avoid a blanket ban on `let _ = …` or every catch. |
| **Compound conditions and assertions** | Tokenize condition/assertion expressions (including multiline/parenthesized forms) and flag explicit logical combinations in source, starting with `assert` conjunctions. Ignore operators in strings/comments and unrelated nested expressions. Preserve short-circuit semantics and evaluation counts; splitting `assert a \|\| b` into two assertions changes its meaning. Blood's `conditional_assert` targets tests and is a different rule. |
| **Callsite defaults and same-type positional arguments** | Start with known bfuser option/config types (for example `SessionLimits`) and source literals missing known fields; allow intentional, visible defaults or explicit base updates. General default detection needs resolved types and the original initializer, which `map --sig` doesn't supply. For positional arguments, flag adjacent equal primitive types at definitions as a review cue; group swappable values into options or domain types. Keep semantic/ABI exceptions explicit. `bool_param_flag` advises on multiple public bool parameters and `swappable_str_params` on four or more consecutive non-`mut` strings; neither catches two `u64`s. |

Roll out widened scope with an explicit baseline if cleanup is separate. At bfuser `54f3fc1`,
the [checker](../scripts/check-tigerstyle.py) and [CI](../.github/workflows/mount-free.yml)
default covered 27 clean files. Running the checker over the 74 tracked non-test Blood files
plus the bridge gave 439 reports: 342 line-length, 19 function-length, 6 loop-bound, and 72
recursion (including false positives such as `examples/hello.blood:191:45`). The workspace
manifest's single 270-column member list was one line-length finding. Reproduce the expanded
selection from the matching revision:

```sh
python3 scripts/check-tigerstyle.py --self-test
python3 scripts/check-tigerstyle.py
git ls-files -z -- '*.blood' ':!*_tests.blood' ':!tests/**' |
  xargs -0 python3 scripts/check-tigerstyle.py native/linux_writev.c
```

## Toolchain probes

Probed macOS 15.8.3 arm64 (`blood 0.0.27 #fcb6d629`) and Linux aarch64 in the local
`bfuser-verify-toolchain:0.0.27-arm64` container (`#ec1d035d`). Both reported std-store vintage
`#b6a0044a`. Compiler source citations use the official `v0.0.27` tag. Probes used the
workspace or disposable source copies, with the Linux host repo
bind-mounted read-only. `--read-only-store` works against an initialized, matching head; a
fresh read-only Linux copy returned `no_store`, and a drifted checkout returned `host_refused`.
Initialize a disposable copy normally if needed. The official
[release](https://github.com/anomalyco/blood/releases/tag/v0.0.27) also ships Linux x86-64;
that architecture was not probed here. The [release requirements][hosts] list macOS 15+ on
Apple Silicon and Clang 16+/glibc 2.27+ on Linux.

### Diagnostics and call graph

- `blood --format=json check` on bfuser returned `ok:true`, `diagnostics:[]`, 12 packages.
  In a scratch package, `let _ = operation(n)` where `operation` declares `fails
  { OperationError }` exited 1 with `[check] rejected unhandled_failure … at main.blood:11:13`.
  The `diagnostics` entries here were rendered strings.
- `blood --format=json lint` on bfuser returned
  `{"schema_version":1,"count":0,"errors":0,"warnings":0,"advice":0,"findings":[]}` on both
  hosts. The explicit operand variant `blood --format=json lint examples/hello.blood
  examples/hello/main.blood package.blood workspace.blood` was also clean on macOS, despite
  the checker findings. In the scratch package, a catch-all returning `0u64` gave
  `silent_catch` (warning), a named catch returning `()` gave `empty_catch_swallow`
  (warning), and `let _ = try operation(n)` gave `silent_try_discard` (advice).
  `blood --format=json lint discard_try` reported one advice and exited 0.
  A named catch returning `5u64`, `let _ = result_value(n)`, a compound `if`/`assert`,
  an omitted defaulted struct field, two `u64` parameters, and a predicate-only `while`
  all passed without a matching lint. Lint JSON has `findings[].rule`, `severity`, `site`
  and optional `span`; inspect the schema and exit status before reading findings, since a
  lint pre-check failure emits check JSON instead. `blood lint --help` documents suppression
  and opt-ins via `blood-lint.json`, with no project-defined rule hook. See the upstream
  [rule table and formatter][lint], [catch rules][catch] and [idiom rules][idiom].
- `blood --format=json lint perf.blood` on the scratch fixture reported `clone_in_loop`
  (warning) for a repeated string clone, `loop_transient_buffer` (advice) for
  `Vec.with_capacity(8)` inside a ranged loop, and `discarded_allocating_call` (advice)
  for discarding that constructor's result. These and `needless_clone` find specific
  patterns, even when a test wouldn't reach the site. They do not enforce a hot-path
  boundary or a zero allocation budget. See the [performance rule fixtures][perf-lint].
- `blood --format=json show --callers --kind calls bfuser.examples.hello.lookup` returned
  `count:1` and caller `bfuser.examples.hello.Filesystem.Hello`, `kind:"layer"`, `depth:1`;
  `line` was 0 on the macOS read-only head and 188 in the Linux copy. It names the containing
  layer, not the method or callsite: querying `bfuser.examples.hello.Filesystem.Hello.lookup`
  returned `not_found`. `--all` walks transitive callers. In the scratch package, querying a
  genuine `direct_recursion` function returned `count:0`, while `mutual_a` and `mutual_b`
  in separate files each listed the other. The [graph implementation][graph] discards
  self-edges explicitly.
- `blood --format=json map --deps --hotspots --smells --sig examples/hello.blood` reported
  `deps:[{"from":"examples","to":".","count":1113}]`, `cycles:[]`, and 3 public signatures.
  `blood --format=json map --outline --all examples/hello.blood` returned 22 rows, including
  private `lookup`. `blood --format=json show --sig bfuser.examples.hello.base_attr` exposes
  three `u64` plus two `u32` parameters, as human-readable signature text. For `SessionLimits`,
  `show --sig` returned only `struct bfuser.filesystem.SessionLimits`; plain `show` showed
  the default member values. Map cycles are directory-module dependencies (including type
  references), not function cycles. The scratch mutual-recursion pair, both in the root
  module, produced `cycles:[]`. See the [map implementation][graph].

### IR and runtime measurements

- `blood --format=json build audit_probe.main --emit ir -o ir-out` emitted 31 LLVM `.ll`
  shards for a small scratch entry on both hosts, including the runtime. `--emit bir`
  returned `bad_operand`. LLVM IR is useful for targeted investigation of generated calls and
  copies, but its lowered operations, runtime shims and specialized symbols don't encode
  source-style findings or prove how often a path executes. `blood --format=json profile
  --prove bfuser.protocol.decode_request_header bfuser.linux.read_request_locked` returned
  `checked:0, loop_checked:0, skipped_fns:1` on macOS. This mode reports BIR bounds and
  integer-overflow checks, including checks *inside* loops; it doesn't certify trip counts
  or input volume. `profile --static` instead produces an object-code census. See the
  [proof-site collection][prove] and [perf guide][perf].
- `BLOOD_NO_VERDICT_CACHE=1 blood --format=json test --engine native -k allocat`
  returned `passed:25, failed:0, exit_code:0` on both hosts for bfuser. In a scratch
  project, `blood --format=json test --engine native -k budget` exited 1: a wrapper with
  `max_heap_allocs: 0` trapped `heap_budget_exceeded` on `Vec.with_capacity(8)`, cloning
  `Vec<u8>` trapped `buffer_copy_budget_exceeded` under `max_buffer_copies: 0`, and summing
  `0..1024` under `max_steps: 20` trapped `step_budget_exceeded`. `Bytes.push_bytes(data)`
  after `Bytes.with_capacity(data.len())` passed under `max_buffer_copies: 0`. Under
  `--engine vm`, the three violations reported `Gap` and exited 2. The [counter API][counters]
  documents per-thread allocation/copy counts and that `std.perf.steps()` reads zero in
  native binaries; the [budget docs][budgets] describe runtime step exclusions and uncounted
  arena memory. Use the tests as an executed-path gate, not a proof of all paths.
- `blood --format=json profile audit_probe.main --alloc --heap-live --runs 1 --warmup 0`
  returned `heap_allocs:1`, `heap_bytes:32`, `buffer_copies:0` and `live_count:0` on both
  hosts; the allocation site was `std.Vec.with_capacity` with caller `allocates`. Hardware
  `insns` was `null` on both probes. This is whole-workload instrumentation and good drill-down
  after a budget failure. `profile --save`/`--compare` and `bench` are for controlled workload
  comparisons; `bench` entries cannot declare `needs`. See the [perf guide][perf] and
  [allocation profiler][profile].
- Optional developer diagnostic: `BLOOD_BUDGET_AUDIT="$PWD/build-budget.tsv" blood
  --format=json build audit_probe.main --release -o audit-bin` succeeded and appended a
  `release  1  dirty  1  op  BufPush` row with the witness `one_alloc -> allocates`.
  The native test invocation with this setting emitted no TSV in the macOS scratch probe.
  This is an [internal, temporary emitter audit][audit] of heap-budgeted units in the closed
  build, not a supported lint or a reason to fail CI on a `dirty` row.

[hosts]: https://github.com/anomalyco/blood/blob/v0.0.27/README.md#get-started
[lint]: https://github.com/anomalyco/blood/blob/v0.0.27/compiler/lint/types.blood#L104
[catch]: https://github.com/anomalyco/blood/blob/v0.0.27/compiler/lint/rules/silent_catch.blood
[idiom]: https://github.com/anomalyco/blood/blob/v0.0.27/compiler/lint/idiom_rules.blood
[perf-lint]: https://github.com/anomalyco/blood/blob/v0.0.27/compiler/lint/perf_rules_tests.blood#L119
[graph]: https://github.com/anomalyco/blood/blob/v0.0.27/compiler/drive/read/graph_map.blood
[prove]: https://github.com/anomalyco/blood/blob/v0.0.27/compiler/drive/profile/types_prove.blood#L944-L986
[perf]: https://github.com/anomalyco/blood/blob/v0.0.27/docs/guide/perf.md
[counters]: https://github.com/anomalyco/blood/blob/v0.0.27/std/perf.blood#L9-L19
[budgets]: https://github.com/anomalyco/blood/blob/v0.0.27/docs/blood-defaults.md#budgets
[profile]: https://github.com/anomalyco/blood/blob/v0.0.27/compiler/drive/profile/run.blood
[audit]: https://github.com/anomalyco/blood/blob/v0.0.27/compiler/emit/budget_audit.blood
