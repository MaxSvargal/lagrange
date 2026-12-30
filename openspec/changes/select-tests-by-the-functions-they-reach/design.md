## Context

`Gatehouse.Tests.Closure` builds a file-to-file graph. An edge comes from
a module reference (resolved to the file of the longest defined prefix),
from port and config wiring, from a `defimpl`, and from a string literal
that names a file or a glob without `**`. Reach is transitive. Every
closure also holds the 230 globals of `.gatehouse.exs` (224 of them
migrations), the app's `mix.exs` and `test/test_helper.exs`, and what the
helper reaches. A test tagged `closure: :tree` holds every source. The
key (`testing/FR-003`) is a sha256 over the sorted closure paths and
their bytes.

The numbers in proposal.md show the effect: a median closure of 1545 of
3986 files, and one edited `usage-rules.md` selecting 1448 tests. The
causes, MEASURED 2026-11-15 and 2026-11-16 on tree `31bce847` with the
prototype described below:

- A module-level edge makes every function of a module reach what any of
  its functions reaches. `Gatehouse.Steps.step/1` has a clause per gate
  step, so a test that calls one step function of a module that calls
  `Steps` reaches every step.
- A string literal that names a file is followed as code: the files the
  glob matches join the closure and their own edges are followed. The
  glob `packages/*/usage-rules.md` in `prompt_names.ex` and the path of
  `rehearsal.txt` in `rehearsal.ex` are data: the code reads the bytes and
  never loads what the bytes name.
- A test file that references a module only through an attribute key
  (`@scan {__MODULE__, :scan}`), a `defimpl`, or an `import` it never
  calls still reaches the whole module.

All prototype measurements below ran on the developer Mac, load average
31 to 37, with scripts in the session's scratchpad; no test was run except
where a row says so.

## Options

Each option was built as a prototype over the same tree and measured on
the same three numbers: closure size, the closure of `text_test.exs`, and
the tests selected for the diff `aaee19ef` to `baf90dae` (25 changed
files). MEASURED 2026-11-16 on tree `31bce847`.

| Option | p10 | p50 | p90 | max | text_test | selected |
|---|---|---|---|---|---|---|
| Today (module-level, literals followed) | 1520 | 1545 | 1750 | 3299 | 1522 | 1612 |
| (b) literal file edges stop the walk | 234 | 652 | 1552 | 2688 | 1231 | not run |
| (a) function-level reach, file key | 252 | 610 | 1275 | 2580 | 260 | 293 |
| (a) function-level reach, node key | 252 | 610 | 1275 | 2580 | 260 | 156 |
| (a), without the 230 globals | 22 | 380 | 1045 | 2350 | 30 | - |
| (a), own reach: no helper, no globals | 3 | 96 | 737 | 1576 | - | - |

(b) is a code-only closure that drops every literal edge, so it is a lower
bound for any variant of (b) and is itself unsound (a test that reads a
fixture would lose it). Counting a literal only where the test names it
directly gave p50 652 and max 3302. Module-level code reach dominates, so
(b) cannot meet the targets alone. Its sound core, that a file read as
data is a leaf, is kept inside (a) as Decision 4.

(a) "file key" keys a test over the files of its reached nodes, so a
change anywhere in a reached file still selects it. "Node key" keys it
over the nodes themselves (Decision 6). For the diff, the file key
selects 293 (212 by `ids.ex`, 57 by `usage-rules.md`, 23 by `handback.ex`);
the node key selects 156: 113 by changed code nodes (in `ids.ex` only the
new `@scenario` attribute, `heading_ids/1` and `scenario_ids/1` changed)
and 64 by changed non-code files, 61 of them by `usage-rules.md`, which
those tests read. The diff `aaee19ef` to `31bce847` (149 files) selects
298 with the file key and 279 with the node key; 136 of its tests read
`rehearsal.txt`.

(c) per-test runtime evidence was sampled by running one test file alone
under `mix test` and listing the repository's modules loaded during the
run. MEASURED 2026-11-16:

| Test file | project modules loaded | outside the (a) closure | (a) non-global files |
|---|---|---|---|
| `text_test.exs` | 16 | 0 | 30 |
| `events_hygiene_test.exs` | 22 | 0 | 108 |
| `tests/closure_test.exs` | 16 | 0 | 25 |
| `tests/affected_test.exs` | 18 | 0 | 28 |
| `steps_test.exs` | 19 | 0 | 107 |

(c) is the narrowest, and it is not sound alone. A module loaded at
compile time (a macro, a `use`, an Ash or Spark transformer, an
attribute) runs before the test and is not loaded by it; a file the test
reads is not a module; modules Mix loads before the run cannot be told
apart; an async VM loads modules for several files at once, so
attributing them needs call tracing; and a run must be recorded before
the first selection.

It is a good check of (a), though. The first run of this sample found
`Gatehouse.Gate` loaded by `steps_test.exs` and outside its (a) closure:
the test's nested module declares `@behaviour Gatehouse.Gate`, and the
prototype parsed `@behaviour` as a user attribute that nobody reads.
Decision 1 now puts every reserved attribute in the module body, and the
table above is the rerun. (c) is kept as a cross-check of (a) (Decision
9), not as the base.

**Chosen: (a), function-level reach with a node key.** It meets
the selection target and subsumes the sound part of (b). Read from source text
it is not sound: traced runs on 2026-12-29 made calls its closure did not hold,
so its links between code come from the compiler (`scr/011`).

## Decisions

### Decision 1. The nodes

A node is one of:

- `{:fun, Module, name}`: every clause and arity of a `def`, `defp`,
  `defmacro`, `defmacrop`, `defguard` or `defdelegate` of that name. One
  node for all arities keeps a default-argument or multi-arity function
  together, and costs little: few names have arities with disjoint
  bodies;
- `{:body, Module}`: the module's code outside any definition, including
  `use`, `require`, `import`, `alias`, `defstruct` and every reserved
  attribute that changes what the module is: `@behaviour`,
  `@before_compile`, `@after_compile`, `@after_verify`, `@on_load`,
  `@on_definition`, `@derive`, `@compile`, `@enforce_keys`,
  `@external_resource`, `@fallback_to_any`, `@optional_callbacks`,
  `@nifs`, `@vsn` and `@file`;
- `{:attr, Module, name}`: a user attribute and the code of its value. An
  attribute nobody reads cannot change a test's outcome except by failing
  the compile, which the gate's compile step catches whatever the
  selection;
- `{:docs, Module}`: the `@moduledoc`, `@doc`, `@typedoc`, `@spec`,
  `@type`, `@callback` and similar attributes of the module;
- `{:top, path}`: a file's code outside any module (an `.exs` helper);
- `{:file, path}`: a non-code file, a leaf.

A module defined in two files (two test files with the same module name)
gets one set of nodes per file; the prototype merged them, which put 7
extra files into closures that today's closure does not hold.

### Decision 2. The edges

SCR-011: the links to functions, bodies and modules come from
`build-one-dependency-graph-from-the-compiler` (`testing/FR-12202`,
`testing/FR-12204`, `testing/FR-12205`). The rules below for `@name` and for
literals that name a file stay. The others describe the parser's links, which
stand until task 2.3 of that change replaces them.

From a node's code:

- a remote call `M.f(...)`, a capture `&M.f/n` or a pipe into `M.f`
  reaches `{:fun, M, f}` when `M` defines `f`. When `M` exists but does not
  define `f` (a function generated by a macro or by `use`), it reaches all
  of `M` (below). An unknown `M` reaches all of its longest defined
  prefix, as today;
- a module used as a value (an alias not in call position, `__MODULE__`,
  an atom `Elixir.M`, `Module.concat/1` with literal parts) reaches all of
  `M`. This covers `apply/3`, behaviour callbacks, `GenServer.start_link(M, ...)`
  and every other dynamic dispatch whose module is spelled in the code;
- a struct `%M{}` reaches `{:body, M}` (the `defstruct` lives there);
- `use M` reaches `{:body, M}` and `{:fun, M, :__using__}`;
- a local call or a local capture reaches the local function; a name with
  no local definition reaches that name in each module the caller imports,
  directly or through a `use` whose `__using__` quotes an `import`. A
  plain atom that names a local function reaches it, so a
  `function_exported?`/`apply(__MODULE__, :name, ...)` style call is kept;
- a read `@name` reaches `{:attr, Module, name}`;
- a string literal that names a file, or a glob without `**`, reaches the
  matched files (Decision 4); `embed_templates` reaches its templates;
- a string literal equal to a Mix task's name reaches all of the task's
  module (SCR-007), except in a pattern: a function head, or the left side
  of `->`, `=` or `<-` (SCR-009). A guard and a default argument are not
  patterns.

"All of `M`" is `{:body, M}`, `{:docs, M}` and every public function of
`M`; when `M` is driven (Decision 3) it is every node of `M`. Every
function node reaches its module's body. A module body reaches all of
each protocol implementation for that module, and the module's
`.html.heex` sibling.

### Decision 3. Fail wide where the parser cannot decide

SCR-011: for a file with a compiler record the links decide, and the widening
of `testing/FR-12205` holds for a file without one. The rules on evaluated
files, on a file the parser cannot read and on `closure: :tree` stay.

- A module is driven when its body has a `use`, a `@before_compile`, or a
  call to `Module` (`Module.register_attribute/3`, `Module.put_attribute/3`
  and the rest). A driven module's code is rewritten at compile time, so
  anything that reaches it reaches all of it.
- A file whose code evaluates or compiles other files (`Code.require_file`,
  `Code.eval_file`, `Code.compile_file`, `Code.eval_string`,
  `Code.compile_quoted` and their kin, `Mix.Task.run`, `System.cmd` with
  `mix`, `elixir`, `iex`, `elixirc` or a command that is not a literal)
  treats the files its literals name as code: they reach their top-level
  code and all of their modules. A named file that defines no module and
  whose calls run nothing it names is data, a leaf as in the module
  closure (SCR-001, SCR-009): `.gatehouse.exs`, which names 54 modules,
  would otherwise widen every closure that reaches the settings. A call
  runs something named when it goes to a function of the repository or is
  handed a module, a variable, a capture, a function, a path or a task
  name. A named `mix.exs` is a leaf in both modes.
- A file the parser cannot read reaches, and is reached as, every node of
  that file, and `--explain` prints `unparsed: <path>`.
- A test tagged `closure: :tree` keeps every source in its closure.

### Decision 4. A file read as data is a leaf

A literal that names a file, in code that does not evaluate files
(Decision 3), reaches `{:file, path}`, which has no out-edges. The file's
bytes are in the key; the modules its text may name are not reached.
This is the sound core of option (b). The test's own literals follow the
same rule, so a test that reads a fixture keeps it in its key.

### Decision 5. The closure is the files of the reached nodes

The closure of `testing/FR-001` stays a set of files: the test file, the
files that define the nodes reached from it and from its app's helper,
the leaf files, the app's `mix.exs` and the globals. `--explain`, the
cross-check against today's closure (task 1.2) and the closure-size
measurement read it. In the prototype every file of the new closure was in
today's closure except 7 test-and-file pairs, all from Decision 1's
duplicate modules.

### Decision 6. The key and the selection over nodes

Each node has a hash: sha256 of its AST with every position and counter
stripped from the metadata, its clauses in source order. A test's key is
sha256 over the sorted `{node, hash}` of its reach, the sorted
`{path, bytes}` of its leaf files and globals, and the reached app's
`mix.exs` and `test/test_helper.exs` bytes. The test file itself is keyed
by its bytes.

Positions are stripped so that an edit above a function does not move the
keys of every test that reaches functions below it. The exception: a node
whose code names `__ENV__`, `__CALLER__`, `__STACKTRACE__` or
`Macro.Env` keeps its positions in its hash, because its behaviour reads
them.

`mix gatehouse.affected --since <ref>` selects a test when:

- its reach in the working tree holds a node whose hash differs from the
  base, or that the base did not have (an added clause, function or
  attribute; a new local function that now shadows an import is reached by
  the caller's new edge);
- its closure holds a non-code file that changed;
- its reach in the working tree holds any node of a file that lost a node
  (a removed function: the caller now resolves to all of the module, which
  lives in the same file), or it is selected by today's `removed:` seed of
  a module that is gone;
- the test file, its helper or its app's `mix.exs` changed.

The base hashes come from the base blobs of the changed `.ex` files only,
read with `git show`; no base graph is built.

### Decision 7. Way back and cost

`GATEHOUSE_CLOSURE=module` builds today's graph and keys. The switch is
read by the closure, the key and `mix gatehouse.affected` alike, so a
pass recorded under one mode is never read under the other (the mode is
part of the key).

The prototype took 6.2 s to parse and build a graph of 42671 nodes and
63.0 s to compute every closure with an Erlang `:digraph` condensation;
`Closure.build/1` on the same host took 10.7 s (MEASURED 2026-11-16, load
average 31 to 67, so the times are rough). The closure pass is the prototype's cost, not the method's:
the implementation computes reach per strongly connected component with
bit sets over files and memoizes it, and task 1.3 holds a run after
an edit of one file to 40 s on the developer Mac (until 2026-12-30 it held
the graph and every closure to 1.5 times `Closure.build/1`).

On this tree (1674 test files, 14 schedulers, the developer Mac, load
average 40 to 52, three rounds in alternating order, MEASURED
2026-11-17), `Closure.build/1` took 9.0, 9.8 and 12.2 s under the module
mode; under the node mode building the graph took 10.6, 9.9 and 6.1 s and
every closure 5.3, 6.2 and 4.3 s, so 1.77, 1.64 and 0.85 times the module
build. The load moved more than the method did, so task 1.3 stays open
for a quiet host. The node keys, which `mix gatehouse.affected` computes
on every run, took 41.3 s before each node's key entry was built once
for all tests rather than once per test that reaches it, and 18.6, 13.9
and 12.8 s after, against 1.1 to 1.4 s for the module keys. Handing each
key task the graph without its parsed sources (76 MB of 130 MB, copied
into each of 14 tasks) brought them to 7.6, 9.0 and 8.1 s at load
average 53 to 109 (MEASURED 2026-11-17). The keys are byte for byte the
same (228 sampled tests on `baf90dae`).

After SCR-009 (task 1.7), MEASURED 2026-12-29 on the developer Mac (14
schedulers, 3216 test files, load average 3 to 7, five rounds in
alternating order, `855bf95f8b` with the change): `Closure.build/1` took
4.8 to 5.8 s under the module mode; under the node mode building the
graph took 5.6 to 10.3 s and every closure 2.7 to 9.2 s, together 1.71 to
3.84 times the module build (2.87 to 4.86 before it). The host was quiet,
so the 1.5 bound is missed and task 1.3 stays open. The node keys took
28.8 to 29.4 s (64 to 79 s before), against 3.2 s for the module keys.

Half of the time of a serial sample went to sorting and hashing each
test's 8,149 entries on average. The graph is now numbered once in the
order of the entries, so a test's walk runs over integers and sorting its
ids sorts its key; the path filter runs once per file, and each task takes
every nth test. MEASURED 2026-12-29 on the same Mac (3217 test files, load
average 7 to 8, five rounds): the node keys took 10.2 to 11.1 s, against
3.5 to 3.8 s for the module keys. They are byte for byte the same (all
2890 tests at `bbf267b70a`, the full key and the test-tree key). In the
same rounds the node build and every closure took 3.32 to 4.10 times the
module build, so task 1.3 stays open.

Each source is now parsed once for both graphs, each path and glob is asked
of the file system once a build, and every closure starts from project files
looked up once for each app. MEASURED 2026-12-30 on the same Mac (3260 test
files, load average 40 to 53, one cold and three warm rounds of each code
without a cache; the medians of the warm ones are given): the node build took
14.4 s against 21.9 s before, every closure 3.6 s against 6.1 s, and the
module build 4.5 s against 7.2 s. The edges, closures and keys of both modes
are the same. The node graph and its closures are a third faster, but so is
the module build they are held to: 4.3 to 6.4 times it, against 3.6 to 4.8
before. Task 1.3 stays open.

The records and the links are no longer held whole beside the graph: each
chunk's links go into the map as they come. The guards of the tree, killed
once over the step's 4096 MB, pass under a cap of 2048 MB.

The 1.5 times bound compared two builds that both get faster, so it said
nothing about the wait. The owner replaced it on 2026-12-30 by a limit in
seconds: the graph, every closure and every key of a fresh process after an
edit of one file take at most 40 s on the developer Mac when it starts at a
load average of at most 40. The compile of the changed packages is apart, for
Mix does it for the test run anyway. MEASURED 2026-12-30 on that Mac (14
schedulers, 3260 test files, swap nearly full, `1227b56516`), a function added
to `temp_path.ex` of gatehouse or `format.ex` of `lagrange_admin_kit`, in the
order run:

| Load at the start | Edited | Compile, s | The rest, s |
| --- | --- | --- | --- |
| 25 | `temp_path.ex` | 14.8 | 25.1 |
| 24 | `format.ex` | 27.1 | 36.2 |
| 33 | `temp_path.ex` | 18.2 | 34.2 |
| 41 | `format.ex` | 37.8 | 64.4 |
| 53 | `temp_path.ex` | 22.8 | 42.3 |
| 41 | `format.ex` | 17.2 | 26.6 |

The load bound was set from these runs: above it the time follows the disk
and the swap, up to 64 s here. The limit is met with 4 s to spare.

Rejected on the same day: keeping the compiler's records once more in 16
files, so that a build opens 16 files and not 5,700. The results were the
same. With no edit a run took 33 to 35 s of processor time against 36 to 38 s.
After an edit it took 39 to 47 s against 39 to 43 s, for the edit gives every
file that depends on the edited one a new record, and most of the 16 files are
stale again.

A node build raises the least heap of its process to 7,000 words for each file
it scans, about 370 MB for this repository, and puts the old value back when it
ends. The heap no longer grows by many small collections, each of which copies
the graph so far. MEASURED 2026-12-31 on the same Mac, fresh processes in turn,
load 66 to 116: a selection after an edit of `format.ex` took 35 s of processor
time against 38 and 39 s, one with no edit 34 to 35 s against 36 to 38 s. The
links, closures and keys were the same, and so were the edges but for their
order, which no two builds share. The largest heap was no higher. A size per
file keeps a small tree's build small. Rejected: the raised heap for the whole
selection, which saved no more and held 0.4 to 0.9 GB more at its end.

### Decision 8. The targets

The selection target (under 200 for `aaee19ef` to `baf90dae`) is met by
the prototype (156). The orchestrator's first closure target, p50 under
300 files, was not met by the full closure: p50 is 610, 380 without the
globals, and 477 when each closure keeps only the migrations of the
packages it reaches (MEASURED 2026-11-16). A test's own reach, without
its helper and the globals, is p50 96. The rest is the test helpers. The helpers of `lagrange_kernel`, `lagrange_engine`,
`lagrange_storage`, `lagrange_observability`, `lagrange_model_access`
and `lagrange_billing` reach about 367 files each; the kernel's does it
through `LagrangeTestKit.start_platform/1`, which reaches kernel,
resource, storage and test kit code. `lagrange_hosting`'s helper reaches
1028 files and `admin_kit`'s 899. That reach is real: the helper
boots the platform once per test VM, and a fault in any of those
functions can fail every test of the app. No sound static rule drops it.

What the key sees is narrower than the file count: a change to a kernel
function reached only through the boot moves the keys of the apps that
boot the platform and of no other test.

Decided on 2026-11-16 by the orchestrator for the owner (standing rule
R13), from three options (own reach; 300 total after `testing/FR-1097`
and a narrower helper boot; 400 without globals): the closure target is
measured on a test's own reach, without its app's helper and without the
globals, and is p50 under 150 files (prototype 96). The p50 of the full
closure, with and without the globals, is a tracked figure with no
target: task 5.1 records it next to the target. Narrowing what a helper
boots is the follow-up `narrow-what-a-test-helper-boots` (proposal.md,
Non-Goals); the globals stay with `testing/FR-1097`.

Changed on 2026-11-17 by SCR-006 (accepted by the owner): the own reach
p50 measures how wide a key is, a cost, and no longer gates the
default. The acceptance check of task 5.2, the default, is:

- `aaee19ef` to `baf90dae` selects under 200 tests under the node mode
  (task 5.1);
- the replay of task 4.1 reports no miss: no test file that fails under
  a - the replay of task 4.1 reports no miss: no test file that fails under
  a fault is outside the node selection while the module-level closure
  selects it (within its limits of time and test files, SCR-013);
- recorded, with no target: the own reach's and the full closure's p10,
  p50, p90 and max, the full closure with and without the globals.

After the switch the safety net is the full run on `main` with the
module mode (`mix test.lanes --full` and its closure-miss line,
`testing/FR-1298`), watched by task 6.2.

Task 5.1, MEASURED 2026-11-17 on the developer Mac, the lane's
`packages/gatehouse` (`ec7b3e0`) over a scratch worktree at `baf90dae`,
through the functions behind `mix gatehouse.reach --stats` and
`mix gatehouse.affected --since aaee19ef --dry-run`:

- the node mode selects 296 of 1612 test files, the module mode 1612;
- the own reach: p10 3, p50 311, p90 911, max 1785 files over 1593 test
  files;
- the full closure: p10 257, p50 1122, p90 1403, max 2009; without the
  globals p10 26, p50 891, p90 1172, max 1778.

Both targets are missed (296 against 200, 311 against 150), and the
prototype met them (156, 96). The gap is one rule: a module with a `use`
is driven, so reaching one of its functions reaches all of it, and 217
modules open with `use Boundary`, which rewrites none of their
functions. With that `use` not driving its module (an experiment, not
committed) the selection is 175 and the own reach p50 251. SCR-005
proposes the settings list that makes it so; the own reach target stays
missed after it, so task 5.1 stays open and task 5.2 waits.

After SCR-005 (task 1.5), MEASURED 2026-11-17 on the developer Mac at
load average 31 to 34, the lane's `packages/gatehouse` over a scratch
worktree at `baf90dae` with `inert_uses: ["Boundary"]` in its settings
(the settings file left out of the diff), the same functions:

- the node mode selects 175 of 1612 test files, the module mode 1612;
- the own reach: p10 3, p50 251, p90 906, max 1765 files over 1593 test
  files;
- the full closure: p10 253, p50 1116, p90 1336, max 1990; without the
  globals p10 22, p50 885, p90 1105, max 1759.

The selection target is met (175 against 200); the own reach p50 (251)
is recorded with no target (SCR-006).

By 2026-12-29 the own reach had grown to p10 5, p50 8089, p90 8096, max
8357 files over 3197 test files, and nothing had reported it (SCR-009).
After task 1.7, MEASURED 2026-12-29 on the developer Mac at `855bf95f8b`
with the change:

- the own reach: p10 5, p50 450, p90 3730, max 6556 files; the full
  closure p50 1449, without the globals 1181;
- 24 commits of any kind, every 40th on `main`: 611 test files selected on
  average under the module mode, 452 under the node mode; every test file
  in 4 commits and in 2; the node mode selects more in 5 commits, by at
  most 19;
- 24 commits that change library code, every 23rd, before the pathspec
  edit below: 1527 and 780 on average; every test file in 9 commits and in
  none.

An edit of one `tasks.md` selected 632 test files, because the loop runs
`mix lagrange.ship` and `Ops.Ship` hands `openspec/changes/*/tasks.md` to
`git diff`. The pathspec is now `openspec/changes/**/tasks.md`, the same
paths to git and no file literal to the reach: 54 test files, 67 under the
module mode.

### Decision 9. Soundness evidence

Three checks, each a task:

- A unit suite over fixture repositories with one scenario per edge rule
  and per fail-wide rule (`testing/FR-1296`, `testing/FR-1297`).
- A mutation replay (`mix gatehouse.reach.replay`, `testing/FR-1298`):
  pick functions at random from the reached nodes of the current tree,
  inject a fault that raises in each clause body, run the tests today's
  closure selects for that file (a superset), and fail when a test that
  fails is not in the node selection. It runs on the loop host, 20
  mutants per run.
- The full run of `block-the-next-landing-on-a-red-full-run` reports a
  closure miss (`testing/FR-004`); each miss names the mode it was keyed
  under.

The prototype's fault injection, MEASURED 2026-11-16 on tree `31bce847`
(selection computed by the prototype, then the fault applied on disk and
the named tests run, then reverted):

| Fault | Changed nodes | Selected | `text_test` | Run |
|---|---|---|---|---|
| F1 private `git_files/3`, two local hops below `listed/3`: drop untracked files | `SourceRules.git_files` | 201 | selected | `text_test` 3 of 5 failed |
| F2 `Steps.defaults/1`: drop `:format` | `Steps.defaults` | 61 | not selected | `steps_test` 2 failed, it is selected |
| F3 attribute `@sniff 8000` to `0` in `text.ex` | `Text` attribute `sniff` | 61 | selected | `text_test` 1 failed |
| F4 a clause of `Glob.to_regex/1` | `Glob.to_regex` | 257 | selected | not run |
| F5 a comment above `Glob.to_regex/1` | none | 0 | not selected | not run |

Today each of the four source files selects all 1612 tests.

Runtime evidence (option (c)) is the cross-check that already found one
hole (`@behaviour`, under "Options"). Task 4.3 repeats the sample over 20
test files of different packages before the default flips. Making it a
standing gate is left to a later change.

The task 4.3 sample, MEASURED 2026-11-16 on the developer Mac at tree
`a1de2339` (load 8 to 13; the counts do not depend on load): two test
files drawn with seed 20261116 from each of `gatehouse`,
`gatehouse_openspec`, `lagrange_kernel`, `lagrange_engine`,
`lagrange_loop`, `lagrange_host`, `lagrange_web_kit`, `lagrange_test_kit`,
`lagrange_model_access` and `lagrange_billing`. Each file ran alone with
its app compiled beforehand, and an `at_exit` hook listed the loaded
modules compiled from repository files; the same run over an empty test
file in that app gave the modules its helper and Mix load. All 20 passed.

| Measure | Result |
|---|---|
| modules a test file loads beyond its helper's | 1 to 17 per file |
| of those, outside the file's node closure | 0 in all 20 |
| modules loaded by the helper or Mix, all | 10 to 1829 per file |
| of those, outside the node closure | 0 in 6 files (`gatehouse`, `lagrange_host`), 1 in 3, 248 to 886 in 11 |

The 11 are the apps whose helper starts the platform
(`LagrangeTestKit.start_platform/1`) or the test kit: the start loads
most of the VM's repository modules (833 in `lagrange_kernel`, 1829 in
`lagrange_web_kit`), among them every mix task of the packages, the test
support resources of `lagrange_kernel/test/support` and generated
`Ash.Signals` index modules. The 3 with one are `Gatehouse.MixProject`,
loaded by Mix from a dependency's `mix.exs`. A test that loads nothing
beyond its helper's set (14 of 20) shows nothing either way, so the sample
is a check of the test files' own reach only. The
helper-loaded modules are a separate risk (Decision 9): whether the platform start runs code of a module it
loads by enumeration, which would make such a module a dependency of every
test of that app that the node closure misses.

A second sample of the same method, MEASURED 2026-11-16 on the developer
Mac at tree `740ffeb91` (`GATEHOUSE_CLOSURE=node`, closures from
`Closure.closure_in/2` over the node graph, each file run alone with
`MIX_ENV=test` and an `at_exit` hook listing the loaded modules compiled
from repository files, less the same run over an empty test file of its
app): two files drawn with seed 20261117, not the five named above, from
each of ten packages. Every file passed or, for the two `lagrange_host`
files (tagged `machine_global`, excluded in this run, so their module is
loaded and no test ran), ran 0 tests.

| Package | Test files | Modules loaded beyond the empty run | Outside the node closure |
|---|---|---|---|
| `gatehouse` | `base_mirror_test`, `mix/tasks/gatehouse_githooks_test` | 4, 3 | 0, 0 |
| `gatehouse_openspec` | `claude_plugin/session_mismatch_test`, `claude_plugin/contract_guard_test` | 2, 2 | 0, 0 |
| `lagrange_billing` | `keep_paid_tenants_paid_test`, `current_periods_test` | 3, 1 | 0, 0 |
| `lagrange_engine` | `admission_concurrency_test`, `promoted/run_the_engine_without_the_builder/step_queue_test` | 1, 1 | 0, 0 |
| `lagrange_host` | `backup_before_setup_test`, `apparmor_foreign_test` | 3, 3 | 0, 0 |
| `lagrange_hosting` | `beam/launch_limit_test`, `beam/gateway_admission_test` | 1, 1 | 0, 0 |
| `lagrange_kernel` | `accounts/bound_sessions_test`, `promoted/resume_suspended_jobs_and_check_queues/resume_suspended_jobs_test` | 1, 1 | 0, 0 |
| `lagrange_loop` | `loop/accounts_test`, `host_parity_test` | 1, 1 | 0, 0 |
| `lagrange_model_access` | `engine/models/fake_conformance_test`, `engine/harness/fake_conformance_test` | 1, 1 | 0, 0 |
| `lagrange_test_kit` | `examples/committing_tenant_test`, `examples/clock_test` | 1, 1 | 0, 0 |

In all 20 files every module the file loads beyond its app's empty run is
in that file's node closure; 13 of the 20 loaded only the test file's own
module. No hole, so no scenario or rule change. Counted against the whole
loaded set, the files of the platform-starting apps (`lagrange_billing`,
`lagrange_engine`, `lagrange_hosting`, `lagrange_kernel`, `lagrange_loop`,
`lagrange_model_access`, `lagrange_test_kit`) have 224 to 917 modules
outside the closure, and `gatehouse_openspec` and `lagrange_host` one
(`packages/gatehouse/mix.exs`, loaded by Mix): the same helper-loaded
modules as in the first sample, with the same open question, a named
risk of Decision 9.

Named risk, helper-loaded modules: the samples do not show whether the
start of the platform (`LagrangeTestKit.start_platform/1`, a test kit
helper) runs code of the 224 to 917 modules it loads by enumeration that lie
outside a test's node closure. If it does, such a module is a dependency of
every test of that app and the closure misses it. A call-trace of one start
(`:dbg` or `:erlang.trace` over the repository modules, the same run over an
empty test file) would list the modules whose functions run, and each one
outside the closure would be a hole. Task 4.3 is scoped to the test files'
own reach and does not answer it.

Task 4.2, 2026-11-17: task 2.1 of
`fix-three-load-and-selection-holes-found-on-1109` has not landed (it is
open on `server/main` at the lane's fetch), so its `CredentialsTest`
case is not replayed here; the case is left to that change.

Task 4.1, MEASURED 2026-11-17 on the developer Mac under `mise exec --`
(erlang 29.1.2), tree `bfec96e3c`, from 01:49 to 08:35 (load average 14
to 30 at the start, 51 at the end, other gates running beside it):
`GATEHOUSE_CLOSURE=node mix gatehouse.reach.replay --count 20 --seed
20261116`. Of 20 functions drawn, 18 faults compiled and 2 did not
(`Lagrange.Storage.Objects.listed_parts`,
`Lagrange.Tenancy.Changes.QueueResumedJobs.change`). Test files run (the
module closure), selected by the node selection, and failed:

| function | run | selected | failed |
|---|---|---|---|
| `Lagrange.Metering.Calculations.PeriodPlatformTokens.calculate` | 1675 | 1197 | 2 |
| `LagrangeWeb.Shell.Transcript.Presenter.directive_sentence` | 23 | 22 | 0 |
| `LagrangeAdminWeb.ProductAdmin.Info.prompt_preview` | 101 | 73 | 1 |
| `Mix.Tasks.Lagrange.Loop.steer_limits` | 53 | 52 | 1 |
| `Lagrange.Engine.Changes.RecordInvocation.settled` | 1675 | 1197 | 3 |
| `Lagrange.Loop.Mcp.restore` | 53 | 51 | 7 |
| `Gatehouse.OpenSpec.AshVerify.Claims.type_matches?` | 25 | 23 | 3 |
| `Gatehouse.Tests.Risk.test_file?` | 1675 | 109 | 8 |
| `Gatehouse.OpenSpec.GraderRefs.resolve` | 1675 | 134 | 1 |
| `Lagrange.Product.Upgrade.gate` | 29 | 26 | 5 |
| `Lagrange.Loop.Runner.session_cap` | 170 | 168 | 27 |
| `Lagrange.Loop.Staging.open_step` | 170 | 166 | 4 |
| `Ops.Lanes.deps_get_env` | 1675 | 22 | 3 |
| `Lagrange.Engine.Test.Triggers.enqueue_trigger!` | 32 | 24 | 4 |
| `Gatehouse.Review.Blast.run` | 24 | 23 | 1 |
| `Gatehouse.Bookkeeping.parse_as` | 1675 | 390 | 25 |
| `Lagrange.Observability.Objectives.ratio` | 1675 | 345 | 1 |
| `Lagrange.Engine.Evals.Experiments.Guardrails.breached?` | 1675 | 206 | 4 |

It reported 11 misses and exited 1. Each was read again:

- 2 under `Ops.Lanes.deps_get_env` (`staging_test`,
  `operator_credential_test`) are a defect of the replay: `ops/lib/lanes.ex`
  is a global, so `affected_in/3` selects all 1675 test files, but
  `Closure.node_selection/2` skipped the globals rule and selected 22. It
  now selects every test file for a global (task 4.1's note).
- 1 under `Lagrange.Product.Upgrade.gate` is a real miss:
  `upgrade_removed_packages_test` runs
  `Igniter.compose_task("lagrange_kernel.upgrade", ...)`, a Mix task named
  by a string, which no edge follows; the task calls the `gate_*`
  functions, which call `gate`. The same fault over the same 8 test files
  of `lagrange_kernel` fails it again, raising the injected fault at
  `Upgrade.gate/2`. The module closure selects it, since the test reaches
  the file through `Upgrade.replace_removed_packages/1`.
- 8 did not fail again: 3 under `Gatehouse.Tests.Risk.test_file?`
  (`background_gate_test`, `gatehouse_metrics_test`, `hooks_check_test` of
  `gatehouse_openspec`), 1 under `Gatehouse.Bookkeeping.parse_as`
  (`gatehouse_base_test`) and 4 under `Guardrails.breached?`
  (`rehearse_preflight_test`, `finish_rehearsal_test`,
  `partial_markdown_test`, `transcript_pane_test`). The same mutated file
  over the same run set of each app, at load average 17 to 39, passed all
  8; no edge reaches the mutated file from any of them. The files that
  failed in those runs failed on time and load (a closed database pool,
  `assert wall < 1000` at 2233 ms, a 60 s test timeout), none on the
  injected fault. The replay counts as failed every test file that fails
  under the fault and passed the run without one, so a failure from load
  reads as a miss.

The run does not meet "no miss", so task 4.1 stays open and task 5.2 (the
node default) waits. SCR-007 proposes an edge for a Mix task named by a
string, and SCR-008 a second run of each missed test file under the
fault before it counts.

MEASURED 2026-12-29 on the developer Mac at tree `12009abe`, two checks in
a scratch copy. The first injected 24 faults into random functions and ran
the test files the module selection takes and the node selection skips:
5,081 of 5,106 pairs of a fault and a test file ran to the end, 25 did not.
The second recorded every repository function each test file called and
compared the calls with the file's node reach: 326 of 3,217 test files.

The faults found one miss, confirmed by running the file alone with and
without the fault: `host_rehearse_lock_test` skips
`Gatehouse.Seat.reservation`. The calls found 29 test files (9 percent)
that call a function outside their node reach whose file the module closure
holds. One of them was checked with a fault of its own and fails:
`one_tenants_convergence_failure_does_not_stop_another_test` skips
`Lagrange.Engine.Test.Generators.given_project`. The causes read so far:

- A call written inside a `~H` template. The scan reads a template as a
  plain string, so `Format.datetime(...)` in one makes no edge. 59 library
  files hold a template.
- A module or function that only a package's `config/config.exs` or
  `mix.exs` names, such as an engine's model port or a generator given as
  `{Module, :function}`.
- Code held in a string and run in a child process with `elixir -e`.

A prototype of the first two rules, not kept, on the same tree:

| Selection | Test files with such a call | Tests per library file, mean |
|---|---|---|
| node, as it is | 29 | 1,109 |
| node, templates read | 28 | 1,110 |
| node, templates and configuration read | 13 | 1,131 |
| module | 0 by definition | 1,818 |

Reading every string for calls was tried too. It left 12 test files and a
whole-file change then selected 2,470 tests on average over 47 library
files, against 1,632 under the module mode, since messages and documents
name functions, so a rule for code in a string has to be narrower.

"No miss" was not met, so the default stayed `module` until 2026-12-30.

MEASURED 2026-12-30 on the developer Mac at tree `1f81781777`, with the links
from the compiler (`testing/FR-12202`): `mix gatehouse.reach.replay --count 40
--seed 20261230 --minutes 22 --timeout 240000` took 27.5 minutes. One of the 40
faults did not compile (`LagrangeGen.Backend.spelled`) and 39 ran: no miss, one
timed out. The one that timed out (`Lagrange.Loop.AskStream.warn`) ran beside
another compile; its 40 test files pass under the same fault alone (219 tests).
The traced calls of `gatehouse`, `lagrange_admin_kit`, `lagrange_kernel` and
`lagrange_engine` outside the reach are 0 in the node mode, and 10, 57, 659 and
483 in the module mode.

What the replay does not show: 17 of the 39 faults had a test file to run, 352
runs in all, and at most 40 for one fault. Of the rest, 20 select every test
file, so they cannot miss. The safety net is the full run on `main` with its
closure-miss line (task 6.2).

Test files a change of one function selects, of 3,273 (98 functions drawn):

| Selection | Mean | Median |
|---|---|---|
| module | 1,911 | 3,273 |
| node, each test file has a record | 1,263 | 1,005 |
| node, 543 test files without one | 1,337 | 979 |
| node, 1,483 test files without one | 2,081 | 3,273 |

A test file loses its record when code it compiles against changes, and gets it
back when it runs. So the first run after such a change is as wide as in the
module mode, and the runs after it are narrow.

The build reads a record for each of about 6,500 files and peaks at 1,188 MB,
against 179 MB in the module mode; the built graph holds about 200 MB. A gate
step that builds it has its row in `ops/baselines/memory.tsv` at that peak.

MEASURED 2026-12-30 on RESHER `4d696a4339`, in a copy, of 4,233 test files each
with a record: a change of one function selects 3,074 files (median 3,740) in
the module mode and 3,768 (median 4,233) in the node mode, 100 functions drawn,
and the graph takes 99 s to build in place of 29 s. Two links make the
difference: `config/config.exs` names the domains, and each test links to all
that the configuration names; the text of a support module's `@moduledoc` names
a renderer, and the test helper reaches that module. Without both the node mode
selects 3,076 files on the 40 functions drawn, as many as the module mode:
RESHER's resources reach each other through their domains. RESHER therefore
keeps the module mode by `tests: [closure: :module]`, and narrower links for a
domain and its resources are a change of their own.

## Risks

- A dependency the parser does not see: a module name built from a
  variable (`Module.concat([base, name])` with a variable part), a module
  read from config, a function called through `apply/3` with a variable
  module. Today's closure misses these too, since it follows only module
  names in the code; the node graph is no narrower for them. A module
  read from application config is covered by the config globals and by
  the port wiring of `testing/FR-001`.
- Code generated at compile time from another module's functions (a DSL
  that calls the module's functions while compiling). The user of the DSL
  is driven (it has a `use`), so it reaches all of itself, and its `use`
  reaches the DSL's `__using__` and body; a DSL extension module named as
  a value reaches all of its public functions.
- The way back costs one rebuild of keys, so every test runs once after
  the switch either way.

## Migration

The first run under the node key re-keys every test once. Task 2.1 lands
the new mode behind `GATEHOUSE_CLOSURE=node`, task 5.2 makes it the
default after the replay of task 4.1 and the measurement of task 5.1
(SCR-013, 2026-12-30), and task 6.2 watches three full runs after the landing and sets it back on a
miss.
