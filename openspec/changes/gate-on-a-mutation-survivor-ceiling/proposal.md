## Why

RESHER keeps a second mutation engine because Lagrange's has no gate. Its `tools/gates/mutants.ex`, `mutants_muex.ex` and the tasks `mutants.check`, `mutants.full` and `mutants.records` (about 620 lines) drive the `muex` package to do four things `mix gatehouse.mutate` does not:

- **Fail over a ceiling.** `mix gatehouse.mutate` exits 0 with survivors (`Gatehouse.Mutation.CLI`: "a survivor is not" a usage error) and is no gate step (`verification/FR-020`). RESHER's `mutants.check` computes the survivor share, compares it with `docs/agents/ceilings/mutants-survived.ceiling` and exits 1 above it, listing `file:line: operator`.
- **Scope to the diff.** Lagrange already does (`verification/FR-021`).
- **Give mutants their own test database.** RESHER appends `_mutants` to `MIX_TEST_PARTITION` and caps the pool and concurrency, so mutant runs do not share a database with the tree's tests. Lagrange has a static `env:` list and `--jobs`, nothing derived from the caller's partition.
- **Check the `Fault-injection:` and `Caught-by:` records.** Audited: `Gatehouse.OpenSpec.TaskLedger` with `openspec: [tick_requires: ["Fault-injection:", "Caught-by:"]]` already blocks an agent's diff that ticks a task without both lines, and requires each line to read `<path>[:line] -- <what>` with the path in the working tree (`verification/FR-1004`). RESHER needs configuration for that, not code.

Checked against approved and draft changes: none gates on a survivor share. `turn-each-fixed-failure-into-a-guard` (its `gates/FR-020` is the failure report, unrelated) and `make-the-test-kits-catch-a-products-faults` do not mention mutation. `give-every-ratchet-an-owner-and-an-end` rewrites `testing/FR-059` and is not touched here (design D4).

## What Changes

- **A gate step `mutation_ceiling` (`verification/FR-1214`).** Opt-in: no preset lists it. It mutates the diff's clauses against the base, computes the survivor share, and fails above the row of the ceiling file named by `mutation: [ceiling: PATH]`, listing each survivor. At or under the row it passes. No ceiling file: it ends `warned` with the measured share and the command that writes a row. A mutant that could not run ends the step `warned`, never `ok`.
- **The ceiling falls (`verification/FR-1215`).** `mix gatehouse.mutate --all --write-ceiling` mutates every clause of every file `sources:` matches and writes the share, rounded up to three decimals, only when it is below the row or there is no row. It never raises a row and refuses to write over mutants that did not run.
- **One engine for the diff and the nightly (`verification/FR-1216`).** `--all` is the whole-tree scope; the step is the diff scope. New `mutation:` settings `partition_suffix:` and `jobs:` give mutant runs the caller's `MIX_TEST_PARTITION` plus a suffix, and a job count.
- **`verification/FR-020` allows exactly this step.** The rule that no gate runs mutation testing gains the one opt-in exception; the task itself still never fails a gate.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: `verification/FR-020` (modified); `verification/FR-1214` to `verification/FR-1216` (added).

## Impact

- `packages/gatehouse`: `Gatehouse.Mutation` (settings, share), `Gatehouse.Mutation.CLI` (`--check`, `--all`, `--write-ceiling`), new `Gatehouse.Mutation.Ceiling` (verdict, write), `Gatehouse.Steps` (`:mutation_ceiling`).
- No change to `gatehouse_openspec`: the recorder and `TaskLedger` stay as they are.

## Non-Goals

- Replacing `muex`'s operators or its Ash preset. The step grades what Lagrange's operators (`verification/FR-022`) find; RESHER measures its first share with them (task 3.1) and takes its row from that run.
- Adding the step to a preset. A product lists it.
- Checking `Fault-injection:` paths across archived changes. See Q1.

## Metric

- Hand-written mutation tooling lines in a product: 620 in RESHER; target 0 after it takes the pin.

## Consumers

- `tools/gates/mutants.ex` in RESHER (with `mutants_muex.ex` and the tasks `mutants.check`, `mutants.full`, `mutants.records`): its product lists `:mutation_ceiling` under its `prepush` gate, sets `mutation: [ceiling: "docs/agents/ceilings/mutants-survived.ceiling", partition_suffix: "_mutants", jobs: 4]` and `openspec: [tick_requires: ["Fault-injection:", "Caught-by:"]]`, runs the nightly as `mix gatehouse.mutate --all --check`, then deletes the five files. 
  Cost: its first share under Lagrange's operators differs from `muex`'s, so the row is re-measured once (task 3.1).
  Escape hatch: the step is opt-in and RESHER's tasks stay until it lists the step.
- Axonn and Reelsberry: nothing changes unless they list the step.

## Risks and decided questions

- **Q1. RESHER's `mutants.records` also sweeps every `tasks.md`, archive included, weekly, and accepts a `Caught-by:` path found in the platform coverage map's removed files.** `TaskLedger` checks only lines ticked in an agent's diff. Pick: drop the sweep. A path that rots after the tick is found by the test that was deleted or renamed failing, and the removed-file exemption is RESHER-specific. If the owner wants the sweep, it is a separate change.
- **Q2. Share over the diff is noisy for a diff of one function.** Pick: keep RESHER's rule (share strictly over the row fails) and leave the row to the nightly full run; a small diff with one survivor in two mutants fails, which RESHER lives with today.
