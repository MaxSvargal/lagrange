## Evidence

MEASURED 2026-12-29 on a Mac, tree `326de77acc`, with a throwaway compiler
tracer and graph builder of about 190 lines. "Missed" counts calls into the
repository that a traced test file made and its closure did not hold. "Parser"
is the function-level closure with its two latest rules, not committed.

| package | files traced | calls | compiler missed | parser missed | module missed |
|---|---|---|---|---|---|
| gatehouse, shared run | 312 of 483 | 29,433 | 168 | 4 | 8 |
| `lagrange_admin_kit` | 57 of 57 | 14,782 | 0 | 94 | 57 |
| `lagrange_kernel`, held out | 227 of 287 | 28,331 | 7 | 14 | 512 |
| `lagrange_engine`, held out | 151 of 226 | 44,351 | 168 | 179 | 397 |

The 80 gatehouse files with a miss were run again one file at a time: 9,220
calls, none missed by the compiler graph. A shared run gives a test file calls
that another file made. The held-out packages were not run again that way, so
their figures are upper bounds.

Mean number of test files selected per changed library file:

| package | compiler | parser | module |
|---|---|---|---|
| gatehouse | 106.3 | 298.5 | 233.9 |
| `lagrange_admin_kit` | 37.4 | 36.6 | 39.9 |
| `lagrange_kernel` | 135.8 | 140.1 | 177.2 |
| `lagrange_engine` | 137.9 | 139.6 | 158.3 |

In gatehouse the module closure has the lower median, 15 against 125 for the
compiler graph and 483 for the parser. Most of that median is one table: with
no link for a task's name the compiler graph has a mean of 79.4 and a median
of 6, and its misses in the shared run rise from 168 to 268.

- **The parser over the whole repository.** 3,137 of 3,217 test files were
  traced with one test module at a time, 1,019,315 calls. 19 of 331 groups hit
  a time limit of 10 minutes and count in part. With its two latest rules the
  parser misses a call in 118 files; in 56 of them the module closure holds
  it. The compiler graph was not compared on this trace.
- **What engine missed.** 152 of the 168 are listeners and triggers found by
  listing the loaded modules
  (`packages/lagrange_kernel/lib/lagrange/platform_application.ex:448`, and
  the like in the test kit). A simulated declaration left 16, but it linked
  every domain and extension and raised the mean to 162.5. The 16 are modules
  a test builds from text.
- **What kernel missed.** All 7 are `Lagrange.Product.Installer`, which only a
  generator's template calls
  (`packages/lagrange_kernel/priv/templates/extension/lib/mix/tasks/__app__.install.ex`).
- **A wide fallback does not pay.** Giving every function that evaluates text
  the module links of its file raised the gatehouse mean from 87.6 to 158.7,
  both without the rule for module names in test strings.
- **Time.** Tracing adds about 5 s to a full compile of gatehouse of about
  13 s. Building the graph took 3 to 7 s for gatehouse and 7 to 12 s for the
  others. The parser graph takes 45 s and the module graph 17 s for the whole
  repository, which is not the same work. Compiling and loading every test
  file from nothing takes 56 s in gatehouse, 96 s in kernel and 123 s in
  engine.
- **Not measured.** The whole repository in one graph, the other packages, a
  replay with injected faults, and the graph with file and attribute links
  added. The prototype had links between code only.

## Reuse record

- `Gatehouse.PackageSurface.Callers`: its reader of `debug_info` covers calls,
  captures, `{M, :f, args}` tuples, Ash builder actions, lines and arity. Its
  walk becomes the bytecode half of the record; the module keeps its answers.
- `Gatehouse.UiReachability.Calls`: the same walk with a stop at `Ash.can?`.
  Moves to the record and keeps that stop as its own.
- `Gatehouse.Doctests`: a third walk, over Erlang forms. Moves.
- `Gatehouse.CompileConnected`: runs `mix xref`. The events give the same
  edges; it moves last, and stays if the answers differ.
- `Gatehouse.Tests.Reach`: keeps node hashes, attributes, docs and files named
  in strings. Its rules for calls, imports, `use` and names go.
- `Gatehouse.Tests.Closure`: the walk, the key and the selection stay.
- `Gatehouse.Tests.Recorder.attach/0`: already runs in each test VM before the
  test files load, so it can start the tracer.
- `Gatehouse.Tests.Store`: holds the records beside the passes.
- `Gatehouse.Graph` and `mix gatehouse.graph`: layers and contexts, another
  question. Not extended. The new modules are `Gatehouse.CodeLinks` and its
  parts, and the command is the existing `mix gatehouse.reach`.
- `mix xref` and `mix test --stale`: file-level only, and neither says which
  function was called.

## Decisions

### D1. One record per source file, written by whoever compiles it

`Gatehouse.CodeLinks.Tracer` is a compiler tracer. It keeps the events the
bytecode does not hold (macros, calls in a module's body, struct expansions,
module names) and reads each finished module's definitions from its bytecode.
`Gatehouse.CodeLinks.Record` joins both into one record per file. Library and
support files are recorded by the compile step, and test files by the run that
loads them, so nothing is compiled a second time for the graph.

The tracer is one file with no dependency. The compile command loads it with
`elixir -r`, since gatehouse itself is among the compiled packages.

The record's key covers the file, the files it depends on at compile time, and
the lock, whole until `LockSlice` of `key-tests-over-the-lock-rows-they-reach`
lands and by reached rows after it. Configuration is kept as module names;
every other value is dropped before the write (`testing/FR-12202/S2`).

### D2. What stays with the source text

The hash of a node, the attributes, the docs and the files named in a string
come from the text. The bytecode holds an attribute's value and not its name,
so without the text a changed attribute would count as a changed module body.

### D3. A link is `{from, to, sources}`

Nodes are those of `testing/FR-1296`. The closure walk ignores the sources and
`--explain` prints them.

- A struct or a `rescue` links to the module's body only.
- A pattern links to no function.
- A module named in a module's body is a link only when something in that body
  can use it, or when all of the module is reached.
- A protocol's implementation hangs on the body of the type it is for.

### D4. Finders declare by their call

`Lagrange.Discovery.modules(behaviour: B)` and `modules(exports: {name, arity})`
are the declaration: the compiler records the literal, and the record of each
module says which behaviours and functions it has. There is no second list to
keep. A module marks itself as a finder with a persisted attribute, so
gatehouse names no package.

The first callers to move are `platform_application.ex` and the places in
`lagrange_test_kit` that look for modules by what they are. Places that list
an application's modules to load or count them are not finders. They stay and
are listed by `--unresolved`.

A test that lists every module of a rule keeps its own treatment
(`Gatehouse.Tests.RuleTests`).

### D5. Fall back for a file, list the rest

A file with no record takes the module links for itself. A function that
evaluates text or lists modules is listed and widens nothing, because widening
it cost 71 tests per changed file (Evidence) and the module closure misses the
same links. The recorded runs find what such a place reaches.

This is narrower than "everything unresolved falls back". The list keeps it
visible, and `--stats` prints its length.

### D6. Recorded runs only add

`--against-runs` reads the coverage record of `testing/FR-1381`. It treats a
module as evidence only after the file ran alone, since a shared run gave 168
false misses in gatehouse. A confirmed miss is one row in
`ops/baselines/recorded_links.tsv` (test file, module, date); a product moves
it with `tests: [recorded_links:]`. The row protects the selection at once and is the
miss a later rule names. When a rule gives the link, the row is deleted.

### D7. The size limit

Five per cent of a package's mean, per rule. A rule that needs more is a
declaration that names too little, as the simulated one was. The limit is read
in the task that adds the rule. It is no gate step.

### D8. The order of the moves

1. The node closure. The default mode does not change, so a fault here
   reaches no landing. The replaced rules of `reach.ex` go in the same
   commit.
2. `PackageSurface.Callers`.
3. `UiReachability.Calls`.
4. `Doctests`.
5. `CompileConnected`.

Each move compares both answers on this repository first. The two that a
product also runs, 2 and 3, compare on a product's build too.

Enforcement: `reach_test.exs` and `closure_mode_test.exs` for the closure, the
rule check of `testing/FR-12207/S1` as an ordinary test, and
`testing/FR-12208/S2` for a second reader. The size limit is read by the task
that adds a rule. No new gate step.

## Risks

- **A record from another tree.** A key that leaves out a compile-time
  dependency gives an old link. S4 of `testing/FR-12202` grades it, and the
  replay of `testing/FR-1298` runs on records written by the normal compile.
- **Compiler internals.** The shape of `debug_info` and of the events belongs
  to Elixir. The key holds its version, and the example fixtures fail on an
  upgrade that changes the shape. The two present readers carry the same risk.
- **Fewer tests with a file missing.** A lane that has not compiled has no
  record for the changed file. It takes the module links for that file, as
  today.
- **The gain is uneven.** The size gain is in gatehouse. The other three
  packages gain mostly fewer misses.

## Forward review

### Related changes

- `select-tests-by-the-functions-they-reach` defines the nodes, the key, the
  replay and the way back. It keeps them. Its links between code come from
  here, and its tasks 1.3, 4.1, 5.2 and 6.1 wait for task 2.3
  (its `scr/011`, proposed).
- `select-tests-by-what-they-cover` uses recorded runs to choose tests. This
  change needs its recorder and not its selection (its `scr/001`, proposed).
  Tasks 3.1 and 3.2 here wait for its task 1.4. If the SCR is refused, both
  can stand: the recorder serves both.
- `key-tests-over-the-lock-rows-they-reach` takes the packages of a test from
  the files in its closure, so it follows the graph with no edit. It reads
  `mix.exs` and the lock, which the compiler does not record. No SCR.
- `check-ui-reachability-on-the-platform`,
  `prove-each-action-reachable-by-a-person` and
  `count-ash-builder-calls-in-the-package-surface` own the two readers of
  bytecode. Their answers do not change.

### Options

Two-way door: `GATEHOUSE_CLOSURE=module` is the default and stays the way
back, and each reader moves in its own commit.

- Chosen: the compiler's record, declarations for the rest, runs as a check.
- Go on adding rules to the parser: rejected. The last two rules left 94
  misses in one package, and in gatehouse the parser selects more than the
  module closure.
- Recorded runs as the base: rejected. A run shows what happened once; a
  branch not taken is not seen, and a shared run blames the wrong file.
- Bytecode with no tracer: rejected for the selection. It lacks macros and
  module bodies. It is enough for the other readers.

### Load and time budget

- Tracing: at most 40 % on a full compile, measured 5 s on 13 s; nothing when
  no file is compiled.
- The graph of the whole repository with stored records: at most 1.5 times
  the module graph on the same host, the budget the function-level change
  already has.
- `--against-runs`: one VM per test file with a suspected miss. It runs on
  the loop host after the nightly coverage run.

### Complexity

Building is linear in definitions and events. The prototype had 14,577 nodes
and 52,082 links for gatehouse. The closure walk is that of the function-level
change.

### Resource bounds

One record per source file in the store, dropped with the passes by the
store's own age limit. The events of one compile are held in one table until
the compile ends.

### Recursion and re-entry

Cycles between functions are normal; the walk visits a node once. The tracer
does not trace its own file.

### Failure and degraded mode

A missing or unreadable record widens one file and is printed. A tracer that
fails logs the file and lets the compile go on. With no coverage record,
`--against-runs` says so and exits 0. No failure here stops a selection or a
commit.

### Security and tenancy

Evaluated configuration holds secrets in a developer's shell. Only module
names are kept, and a test puts a secret beside one. No tenant data.

### Public interface

`mix gatehouse.reach` gets `--unresolved`, `--against-runs`, `--write` and
`--base`. `Lagrange.Discovery.modules/1` is new. `tests: [recorded_links:]` is
new. `Callers` and the reachability check keep their return values.

### Observability

`--explain` prints the source of each link. `--stats` prints the size per
package, the files with no record and the unresolved places.

### Second and third step

Next: task 5.2 of the function-level change turns the mode on when its replay
reports no miss. After that: `mix gatehouse.reach` can answer "what calls this
function" for a person or an agent from the same links. At ten times the code
the records still change by file.
