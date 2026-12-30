## ADDED Requirements

### Requirement: `testing/FR-1296` - a test reaches the functions it can run, not every function of a module it names

The closure graph SHALL have one node per function name of a module (every
clause and arity together), per module body, per user attribute, per
module's docs and types, per file's code outside any module, and per
non-code file. A module's body SHALL hold its code outside definitions,
its `defstruct` and its reserved attributes other than docs and types
(`@behaviour`, the compile hooks, `@derive`, `@compile`, `@enforce_keys`,
`@external_resource` and the rest). Every function node SHALL reach its
module's body. From a node's code, the links to functions, bodies and
modules SHALL be those of `testing/FR-12202` and `testing/FR-12204`, and
those of `testing/FR-12205` for a file with no compiler record. The text
SHALL give the links to an attribute, to the docs and to a file named in a
literal, by the rules below:

- a read of `@name` SHALL reach that attribute;
- a literal that names a file, or a glob without `**`, SHALL reach each
  matched file as a leaf with no out-edges, unless the naming code
  evaluates or compiles files and the matched file, not a `mix.exs`,
  defines a module, evaluates files, has an `import` or a `use`, calls a
  function of the repository, or makes a call handed something it can
  run (a module, a variable, a capture, a function, a path or a task
  name), in which case it SHALL reach the matched files' top-level code
  and all of their modules.

All of a module SHALL be its body, its docs and its public functions, and
every node of the module when its body has a `use` of a module the
settings do not name in `tests: [inert_uses: [...]]`, a
`@before_compile` or a call to `Module`. A `use` of a named module
SHALL still reach that module's body and its `__using__`. A file the parser cannot read SHALL reach, and be
reached as, every node of that file. A module defined in two files SHALL
have its nodes per file.

A test file's own reach SHALL be the files of the nodes reached from the
test file alone, without its app's helper and without the globals.
`mix gatehouse.reach --stats` SHALL print, over every test file not
tagged `closure: :tree`, the p10, p50, p90 and max file counts of the own
reach, and of the full closure with and without the globals.

#### Scenario: a function of a reached module that the test cannot run {#testing/FR-1296/S1}
- **GIVEN** a fixture module `A` with public functions `f` and `g`, where only `g` calls `B.h`, and a test that calls `A.f`
- **WHEN** the test's closure is computed
- **THEN** it holds `A`'s file and not `B`'s

#### Scenario: a private function below a public one {#testing/FR-1296/S2}
- **GIVEN** a test that calls `A.f`, where `f` calls the private `p` and `p` calls `B.h`
- **WHEN** the test's closure is computed
- **THEN** it holds `B`'s file

#### Scenario: an attribute a reached function reads {#testing/FR-1296/S3}
- **GIVEN** a test that calls `A.f`, where `f` reads `@x` and the value of `@x` calls `C.k`, and `A`'s unread `@y` calls `D.k`
- **WHEN** the test's closure is computed
- **THEN** it holds `C`'s file and not `D`'s

#### Scenario: a module passed as a value {#testing/FR-1296/S4}
- **GIVEN** a test that passes `A` to `apply/3` with a function name in a variable, and `A`'s public `g` calls `B.h`
- **WHEN** the test's closure is computed
- **THEN** it holds `B`'s file

#### Scenario: a function the module does not define {#testing/FR-1296/S5}
- **GIVEN** a test that calls `A.gen`, where `A` defines no `gen` and its public `g` calls `B.h`
- **WHEN** the test's closure is computed
- **THEN** it holds `B`'s file

#### Scenario: a module whose compile is driven {#testing/FR-1296/S6}
- **GIVEN** a module `A` with `use D`, a private function `p` no public function calls, and `p` calling `B.h`, and a test that calls `A.f`
- **WHEN** the test's closure is computed
- **THEN** it holds `B`'s file and `D`'s file

#### Scenario: a behaviour declared in a nested module {#testing/FR-1296/S7}
- **GIVEN** a test file whose nested module declares `@behaviour G` and calls nothing in `G`
- **WHEN** the test's closure is computed
- **THEN** it holds `G`'s file

#### Scenario: an imported function {#testing/FR-1296/S8}
- **GIVEN** a test that calls `A.f`, where `A` imports `I` and `f` calls `h` with no module, defined in `I`
- **WHEN** the test's closure is computed
- **THEN** it holds `I`'s file

#### Scenario: a file read as data is a leaf {#testing/FR-1296/S9}
- **GIVEN** a test that calls `A.f`, where `f` reads `priv/rules.txt` with `File.read!/1`, and `priv/rules.txt` holds the path of a fixture module `E`'s file
- **WHEN** the test's closure is computed
- **THEN** it holds `priv/rules.txt` and not `E`'s file

#### Scenario: a file the code evaluates {#testing/FR-1296/S10}
- **GIVEN** a test that calls `A.f`, where `f` calls `Code.require_file("support/x.exs")` and `x.exs` defines a module that calls `B.h`
- **WHEN** the test's closure is computed
- **THEN** it holds `support/x.exs` and `B`'s file

#### Scenario: a file the parser cannot read {#testing/FR-1296/S11}
- **GIVEN** a fixture source file with a syntax error that defines `A`, and a test that calls `A.f`
- **WHEN** `mix gatehouse.affected --explain` selects tests for a change to that file
- **THEN** the test is selected and its line names `unparsed:` and the file

#### Scenario: the own reach leaves out the helper and the globals {#testing/FR-1296/S12}
- **GIVEN** a fixture app whose helper calls `K.boot` and whose single test calls `A.f`, with one global file
- **WHEN** `mix gatehouse.reach --stats` runs
- **THEN** the own-reach line counts the test file and `A`'s file only, and the full-closure lines count `K`'s file and the global as well

#### Scenario: a dependency only for development and tests {#testing/FR-1296/S13}
- **GIVEN** an app `P` whose `mix.exs` names an app `G` as a path dependency with `only: [:dev, :test], runtime: false`, and a test of `P` that calls `P.f`, which calls nothing in `G`
- **WHEN** a function of `G` changes
- **THEN** the change selects no test of `P`

#### Scenario: a `use` the settings name as inert {#testing/FR-1296/S14}
- **GIVEN** a module `A` with `use D`, `D` named in `tests: [inert_uses: ["D"]]`, a private function `p` no public function calls, and `p` calling `B.h`, and a test that calls `A.f`
- **WHEN** the test's closure is computed
- **THEN** it holds `D`'s file and not `B`'s file

#### Scenario: a Mix task run by its name {#testing/FR-1296/S15}
- **GIVEN** a module `Mix.Tasks.Fx.Up` whose `run/1` calls `B.h`, and a test that calls `Mix.Task.run("fx.up", [])`
- **WHEN** the test's closure is computed
- **THEN** it holds the task's file and `B`'s file

### Requirement: `testing/FR-1297` - a key and a selection cover the nodes a test reaches

Each code node SHALL have a hash over its AST with positions and counters
stripped from the metadata, except a node whose code names `__ENV__`,
`__CALLER__`, `__STACKTRACE__` or `Macro.Env`, whose hash SHALL keep its
positions. A test file's key SHALL cover the sorted node and hash of each
node it reaches (`testing/FR-1296`), the paths and bytes of the non-code
files and globals in its closure (`testing/FR-001`), the bytes of the test
file, of its app's `test/test_helper.exs` and `mix.exs`, and the closure
mode. For a diff from a base, a test file SHALL be selected when its reach
in the working tree holds a node whose hash differs from the base or that
the base lacks, or any node of a file that lost a node; when its closure
holds a changed non-code file; when the test file, its helper or its
app's `mix.exs` changed; or when the `removed:` seed of a module that is
gone selects it. With `--explain`, a selection by a node SHALL print it as
`<path>: <Module>.<name>`, `<path>: @<name>`, `<path>: @doc` (the
module's docs and types) or `<path>: body`.

#### Scenario: a comment or format change {#testing/FR-1297/S1}
- **GIVEN** a fixture test that calls `A.f`
- **WHEN** a comment is added above `A.f` and `A`'s file is reformatted
- **THEN** the test's key is the same and `mix gatehouse.affected` selects nothing

#### Scenario: a reached function changes {#testing/FR-1297/S2}
- **GIVEN** a test that calls `A.f`, where `f` calls the private `p`
- **WHEN** the body of `p` changes
- **THEN** the key is different, the test is selected, and `--explain` names `<path>: A.p`

#### Scenario: an unreached function of the same file changes {#testing/FR-1297/S3}
- **GIVEN** the fixture of `testing/FR-1296/S1`
- **WHEN** the body of `A.g` changes
- **THEN** the test's key is the same and it is not selected

#### Scenario: a new function shadows an import {#testing/FR-1297/S4}
- **GIVEN** the fixture of `testing/FR-1296/S8`
- **WHEN** `A` gains its own function `h`
- **THEN** the test is selected

#### Scenario: a removed function {#testing/FR-1297/S5}
- **GIVEN** a test that calls `A.f`
- **WHEN** `A.f` is deleted
- **THEN** the test is selected

#### Scenario: a node that reads its position {#testing/FR-1297/S6}
- **GIVEN** a test that calls `A.f`, where `f` returns `__ENV__.line`
- **WHEN** a blank line is added above `f`
- **THEN** the test's key is different

#### Scenario: a non-code file the test reads {#testing/FR-1297/S7}
- **GIVEN** the fixture of `testing/FR-1296/S9`
- **WHEN** `priv/rules.txt` changes
- **THEN** the test is selected and `--explain` names `priv/rules.txt`

### Requirement: `testing/FR-1298` - the narrower reach is checked against injected faults and has a way back

The function-level reach of `testing/FR-1296` SHALL be the default, and
`GATEHOUSE_CLOSURE=module` SHALL make the closure, the key and
`mix gatehouse.affected` use the module-level reach of `testing/FR-001`.
A project SHALL be able to name its own default in `.gatehouse.exs`, `tests:
[closure: :module]` or `[closure: :node]`; the variable SHALL win over it.
`mix gatehouse.reach.replay --count N --seed S` SHALL pick `N` function
nodes at random from the nodes the tests reach, and for each one inject a
fault that raises at the start of every clause and run the test files that
the module-level closure selects for that file and the node selection does
not, at most `--tests K` of them (40), drawn with the seed. Those that fail
SHALL run again without the fault: one that fails there too SHALL be named as
broken and SHALL run under no later fault. The others SHALL run again under
the same fault. The replay SHALL report every one that failed twice under the
fault and passed without it, naming the function and the test file. No fault
SHALL start once `--minutes M` (25) have passed, and the report SHALL say how
many functions it tried. A test file that passes its second run under the
fault SHALL be named as not repeated and SHALL NOT count as a miss. The
replay SHALL exit non-zero when it reports a miss,
and SHALL restore every file it changed whatever the outcome. A closure
miss that `mix test.lanes --full` reports (`testing/FR-004`) SHALL name the
mode the stale pass was keyed under.

#### Scenario: a replay where every failure is selected {#testing/FR-1298/S1}
- **GIVEN** a fixture repository whose tests reach its functions only through calls the graph sees
- **WHEN** `mix gatehouse.reach.replay --count 3 --seed 1` runs
- **THEN** it reports no miss, exits 0, and the fixture's files are unchanged

#### Scenario: a replay that finds a miss {#testing/FR-1298/S2}
- **GIVEN** a fixture whose test calls a module through a name built from a variable, which the graph cannot see
- **WHEN** the replay mutates a function of that module
- **THEN** it reports the function and the test file, exits non-zero, and the fixture's files are unchanged

#### Scenario: the way back {#testing/FR-1298/S3}
- **GIVEN** the fixture of `testing/FR-1297/S3`
- **WHEN** `A.g` changes and `GATEHOUSE_CLOSURE=module` is set
- **THEN** the test is selected

#### Scenario: a miss names its mode {#testing/FR-1298/S4}
- **GIVEN** a stale pass recorded under the node key
- **WHEN** a full run fails that test file
- **THEN** the closure miss line names the file and the mode `node`

#### Scenario: a failure that does not repeat {#testing/FR-1298/S5}
- **GIVEN** a fixture whose unselected test file fails under a fault on its first run and passes on its second
- **WHEN** the replay runs
- **THEN** it names the function and the test file as not repeated, reports no miss and exits 0

## MODIFIED Requirements

### Requirement: `testing/FR-001` — a test file's closure is what can change its outcome

Every test file under `apps/*/test` and `packages/*/test` SHALL have a
closure: the set of repository files whose change can change the file's
outcome. The closure SHALL hold the test file, its app's
`test/test_helper.exs` and `mix.exs`, every file that defines a node the
test file or its helper reaches (`testing/FR-1296`), test support
included, and every non-code file a reached node names. A reference to a
port listed in `ops/ports.exs` SHALL add the port's file and the file of
the implementation the test environment configures for it, and SHALL NOT
add the port's other implementations. Every closure SHALL hold
`mix.lock`, every file under `config/`, every migration, the lane table,
the tier registry and the `tests:` settings of the gate configuration.
With `GATEHOUSE_CLOSURE=module` (`testing/FR-1298`), the closure SHALL
instead hold every source file defining a module the test file or its
helper references and, transitively, every source file defining a module
those reference, with the same ports and globals.

#### Scenario: the closure follows references {#testing/FR-001/S1}
- **WHEN** a test calls a function of module A, that function calls a function of B, and nothing references C
- **THEN** the test's closure holds A's and B's files and not C's

#### Scenario: a port is crossed only to its configured implementation {#testing/FR-001/S2}
- **WHEN** a test references a port whose test-environment implementation is F, and the port has another implementation R
- **THEN** the closure holds the port's file and F's file, and not R's

#### Scenario: configuration and migrations are in every closure {#testing/FR-001/S3}
- **WHEN** any test's closure is computed
- **THEN** it holds `mix.lock`, every file under `config/` and every migration

#### Scenario: a module the helper calls {#testing/FR-001/S4}
- **GIVEN** an app whose `test/test_helper.exs` calls a test kit module that none of its test files references, and a second app whose helper does not call it
- **WHEN** that module's file changes
- **THEN** every test file of the first app is selected, and no test file of the second app is selected for it

#### Scenario: the lane table and tier registry {#testing/FR-001/S5}
- **WHEN** `ops/lib/lanes.ex`, `packages/lagrange_test_kit/lib/lagrange_test_kit/lanes.ex` or `ops/tiers.exs` changes
- **THEN** every test file is selected

#### Scenario: the gate configuration {#testing/FR-001/S6}
- **WHEN** `.gatehouse.exs` changes outside its `tests:` settings
- **THEN** a test file is selected only when its closure holds `.gatehouse.exs` through a reference of its own

#### Scenario: the module-level closure {#testing/FR-001/S7}
- **GIVEN** a test that calls `A.f`, and `A`'s other public function `g` calls `B.h`
- **WHEN** the closure is computed with `GATEHOUSE_CLOSURE=module`
- **THEN** it holds `B`'s file

### Requirement: `testing/FR-002` — the affected run is the tests whose closure changed

`mix test.affected --since <ref>` SHALL run exactly the test files that
the change between `<ref>` and the working tree selects under
`testing/FR-1297`, each in its own app, in the lanes `mix test.lanes` uses.
A changed file that is in no closure SHALL select nothing. With
`--explain`, the task SHALL print, for each selected file, one changed
node or changed file that selected it. With `--dry-run`, it SHALL print
the selection and run nothing.

#### Scenario: a platform change selects only what loads it {#testing/FR-002/S1}
- **WHEN** the only changed file defines a platform module that one test references and another does not
- **THEN** the first test is selected and the second is not

#### Scenario: a configuration change selects everything {#testing/FR-002/S2}
- **WHEN** a file under `config/` changed
- **THEN** every test file is selected

#### Scenario: a file no closure holds selects nothing {#testing/FR-002/S3}
- **WHEN** the only changed file is a document under `docs/`
- **THEN** no test file is selected

#### Scenario: the explanation names the cause {#testing/FR-002/S4}
- **WHEN** a test is selected with `--explain`
- **THEN** its line names a changed node the test reaches or a changed file in its closure

### Requirement: `testing/FR-003` — a pass is recorded under the closure's content

A test file's key SHALL be the hash `testing/FR-1297` defines over the
nodes the file reaches and the files of its closure. When a test file
passes with no failure, its key SHALL be recorded in a store under the
repository's git common directory, shared by every worktree. A
`machine_global` file SHALL be recorded the same way. A failure, a skip of
the whole file and an interrupted run SHALL NOT be recorded as a pass. A
file every test of which the run excluded or skipped SHALL be recorded as
a skip instead. `mix test.affected` with no `--since` SHALL run every test
file whose key has neither a recorded pass nor a recorded skip.
`mix prepush`'s suite step SHALL run that selection.

#### Scenario: a recorded pass is not rerun {#testing/FR-003/S1}
- **WHEN** a test file passed and nothing in its closure changed since
- **THEN** `mix test.affected` does not select it

#### Scenario: a change outside the closure keeps the pass {#testing/FR-003/S2}
- **WHEN** a test file passed and a file outside its closure changed
- **THEN** its key is unchanged and it is not selected

#### Scenario: a failure is never recorded {#testing/FR-003/S3}
- **WHEN** a test file fails
- **THEN** no pass is recorded under its key and it is selected again

#### Scenario: another worktree's pass counts {#testing/FR-003/S4}
- **WHEN** a test file passed in one worktree and a second worktree holds the same closure contents
- **THEN** the second worktree does not select it

#### Scenario: a machine-global pass is not rerun {#testing/FR-003/S5}
- **WHEN** a `machine_global` test file passed and nothing in its closure changed since
- **THEN** `mix test.affected` does not select it

#### Scenario: a change to an unreached function keeps the pass {#testing/FR-003/S6}
- **GIVEN** a test file that passed and reaches `A.f` but not `A.g`
- **WHEN** the body of `A.g` changes
- **THEN** its key is unchanged and `mix test.affected` does not select it
