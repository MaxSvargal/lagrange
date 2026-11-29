## Why

The affected selection reads only what a test could reach by its source.
`mix gatehouse.affected --since-base` (`testing/FR-1374`,
`packages/gatehouse/lib/gatehouse/tests/affected.ex:287`) selects every
test whose closure (`testing/FR-001`) holds a file the diff from the fork
changed, and `select-tests-by-the-functions-they-reach` narrows that closure
to functions (`testing/FR-1296`). Both are static: a test that names a
module through a helper, a behaviour or a platform start reaches code it
never runs, and the whole platform start of `LagrangeTestKit.start_platform/1`
sits in every closure of eleven apps
(`select-tests-by-the-functions-they-reach`, design.md, task 4.3 sample).
Nothing records what a test actually executed: the recorder keeps passes,
durations and closure misses only
(`packages/gatehouse/lib/gatehouse/tests/recorder.ex:2`), there is no
per-test coverage map, and the owner asked on 2026-11-19 to select by coverage as
well as by the fork.

Runtime evidence alone is not sound (the same design.md, option (c)): code
run at compile time, files read as data and code run before recording
starts leave no trace. This change uses the map where it knows and the
static selection where it does not.

## What Changes

- **A coverage run records which modules each test file executed
  (`testing/FR-1381`).** A run of the suite with coverage on writes, per
  test file, the repository modules whose code ran while that file's
  modules ran, plus one set per app for what ran outside any test module
  (helper, load, application start), and the compile-time edges between
  repository files. The map is stored in git under one ref, keyed by the
  commit it ran on, so a mirror carries it to every clone.
- **`mix gatehouse.affected --since-base --by coverage` selects by the map
  (`testing/FR-1382`).** It selects a test whose recorded modules, or its
  app's load set, hold a module the diff from the fork recompiles: a module
  of a changed or removed code file, or of a file that depends on one at
  compile time. A test file whose own source names such a module is
  selected. A changed file that is not compiled code (a data file, an
  `.exs`, a global) and a test whose coverage the map does not know (a new
  or changed test file, or one whose recorded modules changed between the
  map's commit and the fork) are decided by the static selection of
  `testing/FR-1374`. `--explain` names the module or the static cause.
- **No map, a stale map: the whole suite (`testing/FR-1383`).** When the
  ref is missing or unreadable, its version is not the reader's, its commit
  is not an ancestor of the fork, or more than `max_behind` commits
  separate them, the task prints `coverage: <reason>` and selects every
  test, as a missing fork does (`testing/FR-1375`).
- **A full run counts the coverage selection's misses
  (`testing/FR-1384`).** A full run with a map in reach prints
  `coverage miss: <file>` for each failing test file the coverage selection
  from the map's commit would not have selected, and appends one row per
  run (date, tree, map commit, failing files, missed files) to a ledger
  beside the pass store; `mix gatehouse.coverage.misses` prints the miss
  rate over the ledger.
- **The loop host records the map each night (`deployment/FR-430`).** After
  the nightly whole proof of `deployment/FR-295` passes, the prepush account
  runs the coverage run on the proven commit and moves the map ref in the
  mirror; the lane-gate seats fetch that ref with the branches.

## Non-Goals

- Changing the default selection. `--since-base` without `--by`, `--since`
  and the pass-store selection behave as today; a product opts in by
  passing `--by coverage` (RESHER change 203 is the first caller).
- Changing the prepush step `:"test.affected"`, which selects by the pass
  store, not by a diff.
- Function-level coverage. The map is per module; a function-level map
  over the node graph of `testing/FR-1296` is a later change once the
  module map's miss rate is known.
- Replacing the static reach. The coverage selection defers to it for every
  case the map cannot see; `select-tests-by-the-functions-they-reach` keeps
  its targets and its default switch.
- Making the miss rate a gate. It is a measurement until the ledger holds
  enough runs to set a target.

## Metric

- Tests selected on the `aaee19ef` to `baf90dae` diff: 175 of 1612 with
  the node closure (`select-tests-by-the-functions-they-reach`, MEASURED
  2026-11-17). The coverage selection's count on the same diff is measured
  by task 5.1 on the first recorded map; no target is set before it.
- Miss rate: missed failing files over failing files in the ledger,
  target 0 over the first 14 nightly runs; any miss names its file and is
  read by task 5.2.
- Lines added: about 600 of library code; read from `git diff --stat` of
  the landing.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: adds `testing/FR-1381` (the coverage map and its ref),
  `testing/FR-1382` (selection by the map), `testing/FR-1383` (a missing
  or stale map selects every test) and `testing/FR-1384` (a full run counts
  the coverage misses).
- `deployment`: adds `deployment/FR-430` (the loop host records the map
  each night after the whole proof).

## Impact

- gatehouse: a new `Gatehouse.Tests.Coverage` (the map, its attribution,
  its ref and the selection), a coverage formatter beside
  `Gatehouse.Tests.Recorder`, `Gatehouse.Tests.Affected` (`--by`),
  `Gatehouse.CompileConnected` (direct compile edges), new tasks
  `mix gatehouse.coverage.record` and `mix gatehouse.coverage.misses`.
- lagrange_host: the `loop_host` role's `lagrange-green` (record after a
  passed whole proof) and `lagrange-lane-gate` (fetch the map ref).
- Products: RESHER's change 203 passes `--by coverage` once its Lagrange
  pin holds this change.
