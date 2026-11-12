## Why

On 2026-11-06 the RESHER product ran its mutation record step (`mix mutants.check`, the `prepush` step) over the diff of one change: three modules. It took 4 h 18 min 44 s (`MEASURED 2026-11-06`, RESHER `docs/agents/measurements.md`, line 68; machine loaded by other lanes, load average 45-260). Almost all of it was the coverage phase: `mix test <file> --cover` once per test file, 279 files, 40 s to 13 min each, to learn which tests cover a mutated module. Only 8 mutants ran (2 killed, 1 survived, 5 invalid). No ceiling was set, so nothing stopped it.

The platform already has the answer for the selection. `mix gatehouse.mutate` picks a mutated file's tests from the closure graph (`Gatehouse.Tests.Closure.affected_in/3`, `verification/FR-023`, `testing/FR-001`) and runs no coverage. The product step is a separate copy that predates it. `keep-one-copy-of-the-tooling` moves `mutants.check` into `gatehouse_openspec`; if it moves as is, the slow selection becomes the platform's.

## What Changes

- **One selection.** The record step's test choice for a mutated module is the closure graph's, the same call `mix gatehouse.mutate` makes. Its per-test-file coverage phase is deleted, not made optional.
- **An optional narrowing, cached by tree.** One covered run of the picked tests, keyed by tree, may drop picked tests that never execute the module. Off by default.
- **A ceiling on the step's wall time,** with a recorded measurement behind its default.
- **A fallback** for a module the graph cannot place, that is neither a coverage run nor the whole suite.

| Practice | State | Where |
|---|---|---|
| tests of a mutated file from the closure graph | exists in `mix gatehouse.mutate` | `verification/FR-023`; extended by `verification/FR-1204` to the record step |
| no per-test-file coverage run | new | `verification/FR-1204` |
| one covered run, cached by tree | new | `verification/FR-1205` |
| ceiling on the step's wall time | new | `verification/FR-1206` |
| unplaced module | extends `verification/FR-023/S3` (`uncovered`) | `verification/FR-1207` |

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: how the mutation record step selects tests, and how long it may run.

## Overlap checked

- `keep-one-copy-of-the-tooling` (approved, moves `mutants.check` into `gatehouse_openspec`): this change depends on it and edits the moved task, so it lands after the move. It adds no requirement about where the task lives (`testing/FR-927`, `deployment/FR-124` untouched).
- `schedule-gate-work-by-measured-cost` (draft, branch `draft/gate-schedule`, `testing/FR-1217` to `FR-1222`): no mutation or wall-ceiling requirement. Its `FR-1219` orders steps by failure rate over duration; the ceiling here bounds one step and does not conflict. Its `FR-1217` makes a pass a fact about a tree; `verification/FR-1205` keys its cache the same way and reuses that key, not a second one.
- `verification/FR-020` to `FR-025` (mutation testing): `FR-023` already selects by closure; kept as is. `FR-020` (never run by a gate) is about `mix mutate`; the record step is a different task, and this change does not make `mix mutate` a gate step.
- No other open change names mutants in its specs (searched `openspec/changes` and every `draft/*` branch).

## Non-Goals

- Changing the operators (`verification/FR-022`), the outcomes of `mix mutate` or what makes a task's record valid (`verification/FR-025`).
- Running mutants in `precommit`, or making a mutant result fail a gate for time alone.
- Selecting by line coverage as the primary method. Coverage is only an optional narrowing of the graph's choice.

## Impact

- `gatehouse_openspec`: the moved `mutants.check` task calls `Gatehouse.Mutation.Runner` selection; its coverage phase is removed.
- `gatehouse`: `Gatehouse.Mutation.Runner` gains the ceiling, the unplaced fallback and the optional narrowing cache.
- RESHER (consumer): deletes its own coverage phase when it takes the pin; sets the ceiling in `.gatehouse.exs`.
- Metric: wall time of the record step on the 2026-11-06 diff (4 h 18 min 44 s) and the number of `--cover` test processes it starts (279). Target: 0 coverage processes by default, and a step wall time under the ceiling. Each measurement task records `MEASURED <date>`.

## Consumers

- RESHER.
  Cost: its `mutants.check` coverage code is deleted; a diff that touched a module no closure holds now reports `unplaced` instead of waiting hours.
  Escape hatch: `--narrow` for the one covered run; the ceiling is a setting.
- Axonn.
  Cost: nothing changes in selection; it already runs the same task from its tree until the move.
  Escape hatch: not needed.
