## Why

Owner, 2026-12-09 (translated), on the manual tier run: "Did opus do better? How can the behaviour be improved?" and "We already have built-in mutation testing that runs anyway, don't we?"

In the run, sonnet at medium effort verified RESHER task 08/8.5 and recorded a `Fault-injection` that broke test setup, not the rule under test. The `Caught-by` test went red because a fixture failed, not because an assertion caught the broken rule. Nothing deterministic sees the difference:

- `Gatehouse.OpenSpec.TaskCommit` checks that the `Fault-injection:` and `Caught-by:` lines exist (`packages/gatehouse_openspec/lib/gatehouse/open_spec/task_commit.ex:35`). It does not check what they point at.
- Built-in mutation (`mix gatehouse.mutate`, `Gatehouse.Mutation`) runs only as a `finish: [critical:]` step. RESHER's `.gatehouse.exs` runs it at finish over `lib/**` and `tools/**`. A `standard` or `mechanical` change gets no mutation run before it lands. The full-tree run at finish is too slow to repeat per lane.

`route-each-task-by-its-tier` moves most coder turns from opus to sonnet and haiku, so the share of tests whose strength nobody checked rises with it.

## What Changes

- **`verification/FR-9149`: a `Caught-by` must point at an assertion.** The task commit refuses a ticked task when any of these is true:
  - a `Fault-injection:` path is under `test/`;
  - a `Caught-by:` test file does not contain a test tagged with the scenario it names;
  - that test's body has no `assert`, `refute`, `assert_raise`, `assert_receive` or `assert_received` call.

  The refusal names the line and says what to fix.
- **`coding-loop/FR-2177`: lanes of cheap tiers get a scoped mutation run.** Before a lane hands back, the loop runs `mix gatehouse.mutate --base <lane base>` on the `lib` files changed by tasks that last ran on `standard` or `mechanical`, plus the `lib` files their fault plans name (a verify-only lane changes none), only where the product configures mutation sources. Survivors get one repair turn on the `standard` entry. The turn may change tests only. Survivors that remain after the repair go to the existing mutation recorder as tasks, and the hand-back goes ahead (the user rule).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `spec-process`: `verification/FR-9149` (added).
- `coding-loop`: `coding-loop/FR-2177` (added).

## Non-Goals

- A new precommit step. The assertion check extends the task commit's existing check of the fault-plan lines (gate freeze, 2026-11-09).
- Mutation for `deep` tasks or `critical` changes. `deep` runs on opus, and `critical` changes already run the full mutation at finish.
- Blocking a hand-back on survivors. They are recorded as tasks and repaired later.

## Metric

- `surviving_mutants_per_cheap_task`: mutants that survive the scoped run, divided by the `standard` and `mechanical` tasks in that run.
  - Baseline: measured over the first two weeks after landing. Before this change, no cheap-tier lane runs mutation. The proxy baseline is the 2026-12-09 run, where 1 of 1 cheap-tier fault plan targeted setup.
  - Target: survivors after the repair turn fall by half between the first and the third two-week window.
  - Guards:
    - scoped mutation adds at most 10 minutes of wall time per lane at the 90th percentile;
    - repair-turn tokens stay below 25% of the lane's coder tokens;
    - the share of `Caught-by` refusals that a person overrides stays at 0.
  - Details in design.md, Observability.

## Impact

- `packages/gatehouse_openspec/lib/gatehouse/open_spec/task_commit.ex`: the assertion check.
- `packages/lagrange_loop/lib/lagrange/loop/runner.ex` and `prompt.ex`: the scoped run and the repair turn.
- `packages/gatehouse/lib/gatehouse/mutation/cli.ex`: `--file` taken more than once, if it is not already.
- Products: none has to change. A product without `mutation: [sources:]` gets no scoped run.
