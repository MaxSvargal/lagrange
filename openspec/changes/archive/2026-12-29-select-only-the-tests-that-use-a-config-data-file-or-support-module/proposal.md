## Why

The owner ordered on 2026-11-27 (translated): "keep optimizing and speeding up the processes". The affected selection widens
a change to the whole suite when the changed file is a `globals` entry: every global is in the closure of every test
(`packages/gatehouse/lib/gatehouse/tests/closure.ex:91`, `:259-275`, `:361`), and a changed global selects `graph.tests`, the
whole suite (`closure.ex:441-447`). A config data file that only some tests read (`config/*.txt`, `*.tsv`) and a module under
`test/support` that only some tests use are in practice treated like `mix.lock`. The consequence is the RESHER measure of lane
rs11h-1127: one `lib/resher_web` edit selects 501 of 501 test files (`~/lanes/rs11h-1127.md:7`), and the whole-suite runs
that follow end at the seat wall (`~/lanes/rs11h-1127.md:44-46`). `key-tests-over-the-lock-rows-they-reach` fixed the same
shape for `mix.lock`.

Two more gaps sit beside it: an agent that wants to run named test files on the check host has no lane-gate route
(`bound-a-focused-run-and-send-it-without-a-build` covers the bounds of a focused run, not a named-file gate kind), and
no figure says how many precommits select the whole suite.

## What Changes

- **`testing/FR-1592`: a config data file or a test support module selects only the tests that use it.** A file under `config/`
  that is not a `globals` entry and is named by a test file, or by a source file the test reaches, selects those tests. A module
  under `test/support` (and any `elixirc_paths` of `:test`) selects the tests whose closure references it. A change to a file
  that is a declared global still selects everything.
- **`testing/FR-1593`: `lagrange-lane-gate REPO files:PATH,PATH` runs the named test files** as one focused run on a seat, with
  the closure check of the named files and no static step.
- **`testing/FR-1594`: each precommit's selection share is measured.** The verdict record carries `selected: N/M` and the weekly
  figures of the delivery page print the share of precommits whose selection was 100%.

## Non-Goals

- The lane's early verdict (`end-a-lane-precommit-when-its-changed-tests-end`).
- The bounds of a focused run (`bound-a-focused-run-and-send-it-without-a-build`).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: `testing/FR-1592`, `testing/FR-1593`, `testing/FR-1594` (added); `testing/FR-1592` extends `testing/FR-003`.

## Metric

- Precommit selections of 100% of the suite: RESHER lane rs11h-1127, 4 of 4 whole-suite runs. Target: none from a config data file or support module edit; the share is printed per week.

## Impact

- `packages/gatehouse/lib/gatehouse/tests/closure.ex`, `packages/gatehouse/lib/gatehouse/tests/affected.ex`, `lagrange-lane-gate` (the `files:` gate kind), the verdict record and the delivery figures.
