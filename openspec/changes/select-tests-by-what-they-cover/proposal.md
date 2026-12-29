## Why

The affected selection reads only what a test could reach by its source.
`mix gatehouse.affected --since-base` (`testing/FR-1374`) selects every test
whose closure (`testing/FR-001`) holds a file the diff from the fork changed,
and `select-tests-by-the-functions-they-reach` narrows that closure to
functions (`testing/FR-1296`). A link that neither the source nor the compiler
shows is missed, and nothing reports it: the recorder keeps passes, durations
and closure misses only (`packages/gatehouse/lib/gatehouse/tests/recorder.ex:2`),
and there is no record of what a test executed.

The owner asked on 2026-11-19 to select by coverage as well as by the fork.
On 2026-12-29 the owner accepted SCR-001: the record chooses no test, since it
shows what a test did once. It names the links the graph lacks
(`testing/FR-12206`).

## What Changes

- **A coverage run records which modules each test file executed
  (`testing/FR-1381`).** A run of the suite with coverage on writes, per
  test file, the repository modules whose code ran while that file's
  modules ran, plus one set per app for what ran outside any test module
  (helper, load, application start). The map is stored in git under one ref,
  keyed by the commit it ran on, so a mirror carries it to every clone.
- **The loop host records the map each night (`deployment/FR-430`).** After
  the nightly whole proof of `deployment/FR-295` passes, the prepush account
  runs the coverage run on the proven commit and moves the map ref in the
  mirror; the lane-gate seats fetch that ref with the branches.

## Non-Goals

- Selecting tests by the map (SCR-001). Every selection stays with the closure.
- Finding the missing links. `mix gatehouse.reach --against-runs` of
  `build-one-dependency-graph-from-the-compiler` reads the map for that.
- Function-level coverage. The map is per module.

## Metric

- Missing links confirmed from the recorded map (`testing/FR-12206`), counted
  by `build-one-dependency-graph-from-the-compiler`. No count exists before the
  first recorded map.
- The coverage run's duration and the map's size, measured by task 4.2.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: adds `testing/FR-1381` (the coverage map and its ref).
- `deployment`: adds `deployment/FR-430` (the loop host records the map
  each night after the whole proof).

## Impact

- gatehouse: a new `Gatehouse.Tests.Coverage` (the map, its attribution and
  its ref), a coverage formatter beside `Gatehouse.Tests.Recorder` and the task
  `mix gatehouse.coverage.record`.
- lagrange_host: the `loop_host` role's `lagrange-green` (record after a
  passed whole proof) and `lagrange-lane-gate` (fetch the map ref).
- Products: RESHER's change 215 waits for the withdrawn `--by coverage` in its
  task 2.1 and needs an edit there.
