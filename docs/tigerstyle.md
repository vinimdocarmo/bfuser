# TigerStyle for bfuser (Blood v0.0.30)

This is the repo-level TigerStyle reference for the `bfuser` library core and its narrow
native bridge. It is a faithful translation of TigerBeetle's
[TIGER_STYLE.md](https://github.com/tigerbeetle/tigerbeetle/blob/main/docs/TIGER_STYLE.md)
to Blood v0.0.30: the rules come from TigerBeetle's Safety, Performance, and Developer
Experience guidelines, translated to Blood idioms, with no extra project-specific rules
invented.

The design goals are, in order: **safety**, **performance**, and **developer experience**.
All three matter, and style is judged by whether it advances them. Readability is table
stakes, a means to an end rather than the end itself.

> Style is design. The design is not just what it looks like and feels like; the design is
> how it works.

The scope of the rewrite is the library core and `native/linux_writev.c`. Existing tests and
runnable examples are updated for API compatibility and regression coverage; a dedicated
TigerStyle pass on tests and examples is a separate follow-up.

## Simplicity, Elegance, and Technical Debt

Simplicity is not a free pass or a compromise with the design goals. It is how the goals
are brought together into an elegant design. Simplicity is rarely the first attempt; it is
the hardest revision, requiring thought, multiple passes, and sketches before implementation.
Spend that thinking up front, because implementation, testing, operation, and maintenance
will dwarf the design cost.

TigerBeetle has a **zero technical debt** policy: solve showstoppers when they are found,
while the code is hot. Do not let potential memcpy latency spikes or exponential algorithms
slip through. Do it right the first time so that what is shipped is solid; it is fine to
lack features, but what exists must meet the design goals.

## Safety

> NASA's Power of Ten — Rules for Developing Safety Critical Code — changes how you code.
> The rules are like a seat-belt: initially uncomfortable, then second-nature.

### Simple, explicit control flow; no recursion

- Use **only very simple, explicit control flow** for clarity.
- **Do not use recursion.** Every execution that should be bounded must actually be bounded;
  recursion breaks that guarantee and risks stack overflow on hostile input.
- Use **only a minimum of excellent abstractions**, and only when they make the best sense
  of the domain. Abstractions are never zero cost; every abstraction risks leaking.

In Blood:

- Prefer ordinary `if`/`else`, `match`, `for`, `while`, and `loop` control flow over clever
  indirection.
- Services, layers, and linear types are the domain abstractions; do not add a wrapper
  abstraction just to hide one call or one branch.
- Keep hot helpers as free functions over borrowed slices and primitive values instead of
  methods that need to carry `self`-like state (see Performance).

### Put a limit on everything

Everything in reality has a limit. Every loop and every queue must have a fixed upper bound
to prevent infinite loops and tail latency spikes. This is fail-fast: violations are detected
sooner rather than later. For a service loop, make the shutdown condition explicit and
bound work per turn. Keep a lifetime counter or use bounded serving epochs with an explicit
handoff.

In Blood:

- Declare explicit `*_max` configuration bounds and preallocate from them at initialization.
- Put the bound in the loop structure where practical: `for index in 0..limit` or
  `while index < limit`. A stateful `loop` header only carries values across iterations;
  the body still needs a bound:

  ```blood
  loop (index: u64 = 0u64) {
      if index >= limit { break }
      continue(index + 1u64)
  }
  ```

- When the header does not express a bound, make progress and its ceiling explicit in the
  body. Keep the counter outside the loop and assert its bound or exit when it hits the
  limit:

  ```blood
  let iterations = 0u64
  loop {
      assert iterations < ITERATIONS_MAX
      iterations += 1u64
      if done {
          break
      }
  }
  ```

- In C, prefer a `for`/`while` condition that expresses the bound. A condition such as
  `while (1)` or an omitted condition in `for (;;)` leaves the bound to the body.
- Check all external capacity saturation (oversized frames, excess parked interrupts,
  exhausted deferred-reply slots) and return typed errors or backpressure instead of
  growing without bound.

### Use explicitly sized integer types

Use explicitly sized types such as `u32` for everything; avoid architecture-specific
`usize`. In Blood use `u8`, `u16`, `u32`, `u64`, `i8`, `i16`, `i32`, and `i64` as
appropriate for the domain and wire format. Blood slice and collection lengths are `u64`;
do not derive protocol field widths from host architecture types.

Blood keeps arithmetic overflow checks active in release builds (`@overflow(trap)` by
default). Integer conversions using `.to_*()` do not trap: a representable value is
preserved, and an out-of-range value wraps. Check the destination range before converting
if it is not already guaranteed by the source type or an earlier check. For an internal
`u64` count expected to fit in `u32`, assert against the `u32` maximum in the source type:

```blood
assert count <= std.u32.MAX.to_u64()
let count_u32 = count.to_u32()
assert count_u32.to_u64() == count
```

Check the lower limit as well when the input is signed. Return a typed error for
out-of-range external inputs when the operation cannot accept them.

### Assertions detect programmer errors

Assertions detect programmer errors. Operating errors are expected and must be handled;
assertion failures are unexpected. The only correct way to handle corrupt code is to crash.
Assertions downgrade catastrophic correctness bugs into liveness bugs and are a force
multiplier for discovering bugs with fuzzing and simulation.

In Blood:

- Use `assert` for programmer errors and internal invariants. Assertions and
  `requires`/`ensures` contracts remain active in release builds.
- Use `fails { ErrorType }`, `Result<T, E>`, `?`, `try`/`catch`, and typed errors for
  operational failures (malformed kernel bytes, OS errno, mount-helper failure,
  filesystem-author errors, `*_max` saturation). Never turn an operational failure into an
  assertion, and never silently swallow one.
- **Assert all function arguments, return values, preconditions, postconditions, and
  invariants.** A function must not operate blindly on unchecked data. Aim for an assertion
  density averaging a minimum of two assertions per function.
- **Pair assertions.** For every property to enforce, find at least two different code paths
  where it can be asserted—for example, assert validity before writing a reply or disk
  buffer, and again immediately after reading it back.
- On occasion, use a blatantly true assertion instead of a comment as stronger
  documentation where the condition is critical and surprising.
- **Split compound assertions:** prefer `assert(a)` followed by `assert(b)` over
  `assert(a && b)`. The split form is simpler to read and identifies the failed condition
  precisely.
- Use single-line `if` to assert an implication: `if a { assert(b) }`.
- **Assert compile-time constant relationships** as a sanity check, and document and enforce
  subtle invariants and type sizes. In Blood, assert relationships between protocol
  constants, capacity bounds, and serialized sizes.
- **The golden rule of assertions** is to assert the **positive space** that is expected
  *and* the **negative space** that is not expected, because bugs cluster around the
  valid/invalid boundary. Tests must test exhaustively—valid inputs, invalid inputs, and
  valid inputs becoming invalid.
- Assertions are a safety net, not a substitute for human understanding. Build a precise
  mental model, encode it in assertions, explain and justify the model in code and comments
  for the reviewer, and use deterministic simulation/fault injection and live verification as
  the final line of defense. Simulation can prove the presence of bugs, not their absence.

### Statically allocate memory at startup

All memory must be statically allocated at startup. **No memory may be dynamically
allocated, freed, or reallocated after initialization.** This avoids unpredictable latency
and out-of-memory behavior, avoids use-after-free, and encourages simpler designs that
consider all memory usage patterns up front.

In Blood:

- Preallocate all hot-path buffers and state tables at `Session`/`Connection` initialization
  from explicit `*_max` bounds using `Vec.with_capacity`, `Bytes.with_capacity`,
  `Bytes.zeroed`, linear fixed-capacity pools, and pre-sized arrays.
- Reuse preallocated buffers with `.clear()` (or equivalent reset) and assert that length
  and growth never exceed the initialized capacity.
- Pass request payloads as borrowed `[u8]` slices/views into preallocated buffers and encode
  replies with borrowed payload slices for vectored `writev`; do not copy or allocate per
  request.
- Startup and mount setup (option parsing, helper spawning, initial `Session` setup) may
  allocate at initialization time. Once serving begins, the hot path performs zero heap
  allocations.
- Prove the zero-allocation invariant with Blood's
  `@budget(max_heap_allocs: 0)` on private test wrappers and `std.perf.heap_allocs()`
  around decode, dispatch, sync reply, deferred reply, interrupt handling, and notification
  encoding.

### Scope and variables

Declare variables at the **smallest possible scope**, and **minimize the number of
variables in scope**, to reduce the chance that the wrong variable is used. Blood variables
live for their last use; declare them inside the branch or block where they are needed.

### 70-line functions

There is a sharp discontinuity between a function that fits on a screen and one that must
be scrolled. For this physical reason, enforce a **hard limit of 70 lines per function**.
Art is born of constraints: most functions can be divided in several ways, but only a few
splits feel right.

- Good function shape is often the inverse of an hourglass: a few parameters, a simple
  return type, and a lot of meaty logic between the braces.
- **Centralize control flow:** keep `if`/`match` statements in the parent function and move
  non-branchy fragments to helpers. Divide responsibility; all control flow is handled by
  one function, and the rest do not care about control flow. In other words, **push `if`s
  up and `for`s down**.
- **Centralize state manipulation:** let the parent keep relevant state in local variables
  and use helpers to compute changes rather than mutating state directly. Keep leaf
  functions pure.

The mechanical checker counts a Blood function from the line containing `fn` through the
line containing its closing `}` inclusive, and a C function from the return-type/declaration
line through its closing `}` inclusive.

### Compiler warnings

Appreciate, from day one, **all compiler warnings at the compiler's strictest setting**.
`blood check` and `blood lint` must be clean. Blood's overflow checks and unhandled-failure
checks stay enabled; do not silence them to make a warning disappear.

### Run at your own pace, not directly on external events

Whenever a program interacts with external entities, **do not do things directly in reaction
to external events**. Instead, run at your own pace. This keeps control flow under the
program's control, improves performance by allowing batching instead of context switching on
every event, and makes bounds on work per time period easier to maintain.

In bfuser, the kernel `/dev/fuse` descriptor, OS syscalls, and the mount helper are the
external boundary. Frame complete requests, batch vectored replies through `writev`, and
bound work per session turn and poll cycle rather than performing unbounded work in a raw
event callback.

### Beyond the core rules

- **Split compound conditions.** Compound conditions that evaluate multiple booleans make
  it hard for the reader to verify all cases. Split them into simple conditions using nested
  `if`/`else` branches, and split complex `else if` chains into `else { if { ... } }`
  trees. Consider whether an `if` also needs a matching `else` so both positive and negative
  spaces are handled or asserted.
- **Negations are not easy; state invariants positively.** Prefer the easy-to-verify form:

  ```blood
  if index < count {
      // The invariant holds.
  } else {
      // The invariant does not hold.
  }
  ```

  over the harder-to-read negated form:

  ```blood
  if index >= count {
      // It is not true that the invariant holds.
  }
  ```

- **All errors must be handled.** An analysis of production failures in distributed
  data-intensive systems found that almost all (92%) of catastrophic system failures result
  from incorrect handling of non-fatal errors explicitly signaled in software. Catch or
  propagate every typed failure; never drop an error or use a catch-all that silently
  discards it.
- **Always motivate; always say why.** Explain the rationale for a decision. It increases
  understanding, makes adherence more likely, and shares the criteria for evaluating the
  decision. Code alone is not documentation.
- **Explicitly pass options at the call site instead of relying on defaults.** Passing all
  options avoids latent, potentially catastrophic bugs if library defaults change. In Blood,
  specify option/config fields explicitly at the call site instead of depending on implicit
  defaults; where defaults are intentional, make that choice visible.

## Performance

> The lack of back-of-the-envelope performance sketches is the root of all evil.

- **Think about performance from the outset, from design through implementation.** The best
  time to achieve huge wins, such as 1000x improvements, is in the design phase, when
  mechanical sympathy matters most. Work with the grain of the system.
- **Perform back-of-the-envelope sketches** with respect to the four resources—network,
  disk, memory, CPU—and their two main characteristics: bandwidth and latency. Sketches are
  cheap; use them to be roughly right and land within 90% of the global maximum.
  For bfuser, sketch the `/dev/fuse` syscall count, bytes copied, allocation count, and
  per-request CPU/parse work.
- **Optimize the slowest resources first**—network, disk, memory, CPU—in that order, after
  compensating for frequency of use, because faster resources may be used many times more.
- **Distinguish the control plane from the data plane.** A clear delineation through
  batching enables high assertion safety without losing performance. In bfuser, mount setup,
  helper handoff, and `INIT` negotiation are control-plane work; request dispatch, reply
  encoding, and notification delivery are the data plane.
- **Amortize network, disk, memory, and CPU costs by batching accesses.** Use vectored
  `writev` replies and preallocated scratch buffers instead of per-part flattening and
  per-item syscalls.
- **Let the CPU be a sprinter.** Be predictable; do not force it to zig-zag. Give it large
  enough chunks of work, which again means batching.
- **Be explicit; minimize dependence on the compiler doing the right thing.** In particular,
  extract hot loops into stand-alone functions with primitive or slice arguments and no
  `self`-like state, so the compiler can keep values in registers and a human reader can spot
  redundant computation and copies.

## Developer Experience

> There are only two hard things in Computer Science: cache invalidation, naming things, and
> off-by-one errors.

### Naming Things

- **Get the nouns and verbs just right.** Great names capture what a thing is or does and
  provide a crisp, intuitive mental model. Spend time finding names that work together so the
  whole is greater than the sum of its parts.
- Use `snake_case` for function, variable, and file names. The underscore is the closest
  thing programmers have to a space; it separates words and encourages descriptive names.
  Blood's naming guide uses `snake_case` for files, functions, and fields, and UpperCamel for
  types and variants; follow `blood guide naming` for the rest of the language conventions.
- **Do not abbreviate variable names**, unless the variable is a primitive integer used as
  an argument to a sort function or matrix calculation. Use long-form arguments in scripts:
  `--force`, not `-f`; single-letter flags are for interactive use.
- Use proper capitalization for acronyms (`VSRState`, not `VsrState`).
- For the rest, follow the Blood style and naming guides (`blood guide style`,
  `blood guide naming`).
- **Put units and qualifiers last**, sorted by descending significance, so the variable
  starts with the most significant word and ends with the least significant word. Use
  `latency_ns_max` rather than `max_latency_ns`; use `_max`, `_min`, `_ns`, `_bytes`, and
  `_count` consistently so related names line up and group together.
- **Infuse names with meaning.** `allocator: Allocator` is a good, boring name; `gpa` and
  `arena` are excellent because they tell the reader whether cleanup is explicit. In Blood,
  name the owning or reuse role explicitly.
- **Choose related names with the same number of characters.** `source` and `target` are
  better than `src` and `dest`, so related names such as `source_offset` and `target_offset`
  line up in calculations and slices. Symmetry makes blocks easier to parse and check.
- **Prefix helper names with the calling function's name.** `read_sector()` and
  `read_sector_callback()` show the call history. This applies to callbacks and helpers in
  Blood as well.
- **Callbacks go last in the parameter list.** This mirrors control flow: callbacks are
  invoked last.
- **Order matters for readability**, even when it does not affect semantics. Put important
  things near the top; `main` goes first in entry files. For structs and services, keep
  fields before types and methods; make complex nested types top-level. When in doubt,
  consider sorting alphabetically using big-endian naming.
- **Do not overload names with multiple meanings that are context-dependent.** For example,
  TigerBeetle originally called pending transfers "two-phase commit transfers", overloading
  terminology with its consensus protocol and causing confusion. Avoid reusing a term for
  two concepts in bfuser.
- **Think of how names will be used outside the code**, in documentation and communication.
  Nouns are usually better descriptors than adjectives or present participles: `replica.pipeline`
  can be used directly as a section header, while `replica.preparing` must be rephrased.
  Noun names compose more clearly for derived identifiers such as `config.pipeline_max`.
- **Use an options struct when arguments can be mixed up.** Blood has no named arguments;
  a function taking two same-type `u64` values must use an options struct so the call site is
  unambiguous. If an argument can be absent, name it so the meaning of an `Option`/empty
  value at the call site is clear. Thread unique singleton dependencies through constructors
  positionally from most general to most specific; in Blood, ambient capabilities belong in
  `needs` rather than being threaded as disguised options.
- Keep canonical POSIX/FUSE wire terms where they are the domain nouns (`uid`, `gid`, `pid`,
  `fd`, `ino`, `errno`, `ioctl`, `xattr`); do not invent ad hoc abbreviations for them.
- **Write descriptive commit messages** that inform and delight the reader; commit messages
  are read and stored in the repository. A pull request description is not stored in the git
  repository, is invisible in `git blame`, and is not a replacement for a commit message.
- **Don't forget to say why.** Code alone is not documentation. Use comments to explain why
  the code is written the way it is. Show your workings.
- **Don't forget to say how.** For example, at the top of a test, write a description
  explaining the goal and methodology so a reader can get up to speed or skip sections
  without diving in.
- **Comments are sentences:** a space after the slash, a capital letter, and a full stop; or
  a colon if they relate to something that follows. Comments are well-written prose
  describing the code, not scribblings in the margin. Comments after the end of a line may
  be phrases without punctuation. Blood accepts only `//` and `///` comments; `/* */` block
  comments are invalid and the mechanical checker flags them.

### Cache Invalidation

- **Do not duplicate variables or take aliases to them.** This reduces the probability
  that state gets out of sync. Blood has one owner per value; borrow, `mut`, and `move`
  explicitly instead of keeping parallel mutable copies.
- **If you do not mean a function argument to be copied**, and its type is more than 16
  bytes, pass it as a borrow/view rather than copying it. In Blood, read parameters borrow
  by default; use `mut` for exclusive mutation and `move` only when ownership transfers, so
  accidental large copies are visible at the call site.
- **Construct larger structs in place by passing an out parameter during initialization.**
  In-place initialization assumes pointer stability and immovable types while eliminating
  intermediate copy-move allocations that can cause undesirable stack growth. This is viral:
  if any field is initialized in place, initialize the entire container in place. In Blood,
  use `mut` target parameters and owned/linear initialization where in-place construction
  matters, especially across FFI boundaries.
- **Shrink the scope** to minimize the number of variables at play and reduce the chance of
  using the wrong one.
- **Calculate or check variables close to where and when they are used.** Do not introduce
  variables before they are needed or leave them around when they are not. This reduces
  POCPOU (place-of-check to place-of-use) bugs, a cousin of TOCTOU. Most bugs are semantic
  gaps caused by distance in time or space.
- **Use simpler function signatures and return types** to reduce dimensionality at the call
  site; dimensionality is viral. For example, `()` is simpler than `bool`, `bool` is
  simpler than an integer status, an integer is simpler than `Option<u64>`, and
  `Option<u64>` is simpler than an `Option` that must also carry separate failures. Prefer
  the simplest exact Blood type and explicit `fails { ... }` contract.
- **Ensure functions run to completion without suspending** so precondition assertions are
  true throughout the lifetime of the function. These assertions are useful documentation
  without a suspend, but may be misleading otherwise. Blood functions and service operations
  are synchronous; structured exits use `defer`/`return`/`?`.
- **Be on your guard for buffer bleeds.** A buffer bleed is a buffer underflow, the opposite
  of a buffer overflow, where a buffer is not fully utilized and padding is not zeroed
  correctly. It can leak sensitive information or violate deterministic guarantees. Zero
  unused padding and headers, and never send stale preallocated scratch bytes.
- **Use newlines to group resource allocation and deallocation**: before resource allocation
  and after the corresponding `defer`/`errdefer` statement, so leaks are easier to spot.

### Off-By-One Errors

- **The usual suspects are casual interactions between an `index`, a `count`, or a `size`.**
  These are all primitive integer types, but should be treated as distinct types with clear
  conversion rules. Going from an `index` to a `count` requires adding one (indexes are
  zero-based, counts are one-based); going from a `count` to a `size` requires multiplying by
  the unit. This is another reason units and qualifiers belong in variable names.
- **Show your intent with respect to division.** Zig's `@divExact`, `@divFloor`, and
  `div_ceil` make rounding intent explicit. In Blood, make the rounding direction explicit
  in the calculation or helper; assert a zero remainder when the division must be exact.

### Style By The Numbers

- Run the project's formatting/linting tooling (`blood check` and `blood lint`; use
  `blood lint --fix` where applicable).
- Use **4 spaces of indentation**, rather than 2 spaces; it is more obvious to the eye at a
  distance.
- **Hard-limit all line lengths, without exception, to at most 100 columns** for a good
  typographic measure. Use it up; never go beyond. Nothing should be hidden by a horizontal
  scrollbar. Set an editor column ruler; to wrap a function signature, call, or data
  structure, add a trailing comma and let formatting do the rest. The number 100 is
  physical: just enough to fit two copies of the code side by side on a screen. The
  mechanical checker enforces this across `.blood` and C targets using Python
  `str.expandtabs(4)` (tab stops at four-column intervals, not four spaces per tab).
- **Add braces to the `if` statement** unless it fits on a single line, for consistency and
  defense in depth against "goto fail;" bugs.

### Dependencies

TigerBeetle has a **zero-dependencies policy**, apart from the Zig toolchain. Dependencies
inevitably lead to supply-chain attacks, safety and performance risk, and slow install
times. For foundational infrastructure, the cost of any dependency is amplified throughout
the stack.

For bfuser, the Blood toolchain and the narrow `native/linux_writev.c` bridge are the only
native surface; the bridge exists solely because Blood v0.0.30 cannot pass a `[[u8]]` slice
to an extern service from package code and cannot take the address of a slice without
`std.Unsafe`. Keep it narrow and dependency-free; do not add third-party Blood packages or
system libraries.

### Tooling

Tools have costs. A small standardized toolbox is simpler to operate than an array of
specialized instruments each with a dedicated manual. TigerBeetle's primary tool is Zig:
invest in it so the team can tackle new problems quickly with minimum accidental
complexity. The right tool for the job is often the tool already in use; adding tools has a
higher cost than people appreciate. Prefer typed project tooling over ad hoc shell scripts:
for example, standardize scripts in the project language rather than `scripts/*.sh`, for
portability and type safety.

For bfuser, the primary tool is the Blood toolchain (`blood check`, `blood lint`,
`blood test`, `blood build`). The mechanical TigerStyle checker is a small Python 3
standard-library script (`scripts/check-tigerstyle.py`) with no external dependencies, so
it runs everywhere the repository does; do not add tooling dependencies casually.

## Mechanical Enforcement

`scripts/check-tigerstyle.py` is the lightweight mechanical gate for the enforceable
TigerStyle rules. It defaults to the root non-test library `.blood` files—excluding
`*_tests.blood`, `package.blood`, and `workspace.blood`—plus `native/linux_writev.c`.
Use `--workspace` to include examples and manifests. Workspace discovery checks Blood
and C sources, skips hidden directories, and excludes test files and fixtures.
Pass explicit paths to check a subset.

```sh
# Verify the checker itself catches violations and passes clean code.
python3 scripts/check-tigerstyle.py --self-test

# Check the default library core and native C bridge.
python3 scripts/check-tigerstyle.py

# Check the workspace, including findings that need review.
python3 scripts/check-tigerstyle.py --workspace --review

# Check specific paths.
python3 scripts/check-tigerstyle.py protocol.blood native/linux_writev.c
```

The checker reports `path:line:column: [rule] message` and exits `0` when clean, `1` when
violations are found, and `2` for usage or I/O errors.

| Checker rule | TigerStyle source | Mechanical behavior |
| --- | --- | --- |
| `function-length` | Safety: hard limit of 70 lines per function | Blood spans `fn` through closing `}`; C spans the declaration line through closing `}`; both inclusive. |
| `line-length` | Style By The Numbers: at most 100 columns | Checks all lines in `.blood` and C targets using Python `str.expandtabs(4)` (tab stops at four-column intervals). |
| `recursion` | Safety: do not use recursion | Flags syntactically named self-calls and call cycles among the selected files (see below). |
| `loop-bound` | Safety: put a limit on everything | Checks bare Blood `loop`, Blood and C `while`, C `for`, and braced C `do` loops for visible bound evidence (see below). |
| `block-comment` | Blood v0.0.30 syntax + comments are prose | Flags `/* */` in `.blood`; only `//` and `///` are valid Blood comments. C block comments remain valid C and are not flagged. |
| `compound-condition`, `compound-assertion` | Safety: split compound conditions and assertions | `--review` reports a top-level `&&` or `\|\|` in an `if`, `while`, or `assert`. |
| `positional-u64` | Naming: use an options struct when arguments can be mixed up | `--review` reports Blood function definitions with multiple positional `u64` parameters. |
| `discarded-catch` | Safety: handle all errors | `--review` reports Blood catch arms with an empty action or a plain return. It also reports literal fallbacks when the statement explicitly discards the result. |

For Blood, the recursion check recognizes ordinary `name(...)`, `Type.method(...)`,
fully namespace-qualified calls, and method calls on a first parameter typed as the method's
owner. For C, it recognizes bare `name(...)` calls and excludes member access. Call cycles
are checked among uniquely named top-level definitions across selected Blood files, and
within each selected C file. Layer and trait bodies do not join the cross-file graph because
a bare call can refer to an unrelated free function; they still report a direct self-call
when no top-level function shares the name. Review must check callbacks, aliases, generic
calls with explicit type arguments, and service or trait dispatch.
The checker has no compiler name resolution. See
[Blood toolchain research](tigerstyle-toolchain-research.md) for what the compiler and its
runtime counters can enforce.

The loop check accepts a header with a visible ordered comparison or `!=` (`||` requires
evidence on both sides; `&&` needs it on one side), or a literal-false condition. A test
against a boolean literal does not count as a comparison bound. Otherwise, the checker
looks in the outer body for progress on a plain counter: `+=`/`-=` by a positive decimal
integer literal, or C `++`/`--`. It requires an ordered comparison of that counter in an
`assert` or an `if` that exits with an unconditional `break`, with the comparison facing
the direction of progress. A body-local binding, direct assignment, conflicting update, or
explicit Blood `mut` use disqualifies that counter. A bound expression using a name written
in the loop body also fails the check. Blood's iterator `for` and stateful `loop (index: ...)`
forms are left to review.

This is a syntax check. Review the bound's origin, counter lifetime, and progress on every
path, including early `continue`, iterator behavior, and changes through calls or aliases.
Review, `blood check`, `blood lint`, `blood test`, and live verification also cover the other
rules, including assertions, static allocation and `@budget(max_heap_allocs: 0)` proofs,
naming, formatting, error handling, documentation, and performance sketches.

CI gates the default scope and reports workspace findings separately. The review rules are
syntactic. They do not prove that a bound is fixed, that a fallback handles an operational
failure, or that a request path avoids heap allocation and copies.

## The Last Stage

At the end of the day, keep trying things out, have fun, and remember: it is called
TigerBeetle, not only because it is fast, but because it is small.
