# SCR-003: package_repeat diffs against origin/main and waits with no bound

Status: accepted

Accepted 2026-11-24 by person (owner: apply all proposals)

## Trigger

Signature: repeat-gap
Criterion: tasks.md section 3 (gatehouse flakes)
Iterations affected: 1
Cost to date on this criterion: $0.00

## Current text

> Section 3 of `tasks.md` names the seed repeat in tasks 3.7 and 3.8. No
> task names the base `Gatehouse.Tests.Repeat` diffs against, or a bound on
> how long a repeat step may run.

## Why the loop cannot satisfy it

The orchestrator reported on 2026-11-06, from the `kit-harvest` lane's
`mix prepush` (pid 91001):

- `Gatehouse.Tests.Repeat.packages/4` takes its base from `opts[:base]`,
  else the literal `"origin/main"`, and ignores `Gatehouse.Base.ref/1`.
  `Ops.Gates.Runs.package_repeat/1` passes no `:base`.
  `Gatehouse.Tests.Repeat.product/3` diffs against `"origin/main"` too. On
  a lane 839 commits ahead of `origin/main`, the repeat picked about 29
  packages, about 87 seeded runs, while the `affected` step picked 12
  lanes.
- `Gatehouse.ChangedFiles.list/1` runs `git diff --name-only <base>`
  in the working directory, so it also lists what the base gained after
  the lane left it, which the lane did not change.
- Nothing bounds the step. Each package and each seed runs under
  `Task.async_stream/3` with `timeout: :infinity`, and
  `Gatehouse.Tests.Lanes.with_slot/3` waits for its slot in a `receive`
  with no `after`. A slot that is never freed holds the machine-wide gate
  lock for as long as the push runs.

No task of this change covers it, so its fix and its oracles have no task
to be recorded under.

What this lane did, test first:

- Red on the base: the three new tests in `repeat_pool_test.exs` failed.
  (a) repeated no fixture package, since `ChangedFiles.list/1` read the
  working directory's repository; (b) and (c) hit ExUnit's 60 s timeout.
- Fix: `Repeat.packages/4` and `Repeat.product/3` take `:base`, else
  `Gatehouse.Base.ref/1`, and read paths from `Gatehouse.Base.changes/2`
  at `root`. `Lanes.with_slot/4` takes a wait; past it the caller
  withdraws from the pool, hands back a slot given meanwhile, and raises.
  `SuiteChecks.seeded_runs/3` takes `:deadline`; past it the seed's process
  tree is killed and the seed reports `stopped at its N s deadline` with
  its output's tail. `Repeat.packages/4` names the package in each such
  line. Both repeats default to a 30 minute deadline.
- Verify: the 4 tests of `repeat_pool_test.exs` pass, and with
  `repeat_test.exs`, `suite_checks_test.exs` and `lanes_test.exs` 42 of 42.
- Fault-injection: packages/gatehouse/lib/gatehouse/tests/repeat.ex --
  changed_paths/2 defaulted the base to `"origin/main"` again
- Caught-by: packages/gatehouse/test/gatehouse/tests/repeat_pool_test.exs:85
  -- "a lane far ahead of origin/main repeats only what it changed since it
  left the base" (`["p1", "p3", "p4"]` against `["p3", "p4"]`; the other
  three pass)
- Fault-injection: packages/gatehouse/lib/gatehouse/tests/lanes.ex --
  with_slot/4 waited for its slot with no `after`
- Caught-by: packages/gatehouse/test/gatehouse/tests/repeat_pool_test.exs:119
  -- "a slot that is never freed fails the step within its deadline,
  naming the package" (the other three pass)
- Fault-injection: packages/gatehouse/lib/gatehouse/tests/suite_checks.ex --
  run_once/6 ran each seed with no deadline
- Caught-by: packages/gatehouse/test/gatehouse/tests/repeat_pool_test.exs:141
  -- "a seeded run past its deadline is stopped, named with its seed, and
  leaves no process" (the other three pass)
- Fault-injection: packages/gatehouse/lib/gatehouse/tests/suite_checks.ex --
  collect/3 killed only the seed's own process, not its tree
- Caught-by: packages/gatehouse/test/gatehouse/tests/repeat_pool_test.exs:141
  -- the same test, on the `sleep` child still alive

## Fault layer

Plan

The change's task list lacks this defect. The code fix itself is Code
layer and is done.

## Proposed replacement

> - [ ] 3.12 Make `package_repeat` and `product_repeat` diff against the gate's base and bound their waits. Write the tests first in `packages/gatehouse/test/gatehouse/tests/repeat_pool_test.exs`: (a) in a fixture repository whose `origin/main` is behind `main`, whose `main` moved on after the lane left it, and whose lane changed one package and edits another, `Repeat.packages/4` with no `:base` repeats only the lane's two packages; (b) with the node's only slot held by a process that never frees it, `Repeat.packages/4` raises within its deadline and names the waiting package; (c) a seeded run that never ends is stopped at its deadline, named with its package and seed, and leaves no process. Red on the base: (a) repeats no fixture package, (b) and (c) never return. Then take the base from `Gatehouse.Base.ref/1` and the paths from `Gatehouse.Base.changes/2`, which diff from where HEAD left the base, in both `packages/4` and `product/3`; give `Lanes.with_slot/4` a wait that withdraws from the pool and raises; and give each seeded run a deadline past which its process tree is killed. Oracle: restoring `"origin/main"` fails (a) and passes (b) and (c); dropping the slot wait's `after` fails (b) only.

## Behavior change?

**YES**

`package_repeat` repeats the packages the lane changed since it left the
base, not since `origin/main`, and a repeat step that waits past its
deadline fails, naming the package, where it waited without end.

## Blast radius

contained
Capabilities affected: testing

## Downstream regeneration required

- [ ] contract.yaml
- [ ] specs/testing/spec.md
- [x] tasks.md (add 3.12 as above)
- [x] tests for task 3.12, in `repeat_pool_test.exs`

## Alternatives considered

- Pass `base: Gatehouse.Base.ref()` from `Ops.Gates.Runs.package_repeat/1`
  only: rejected, because every other caller keeps the wrong default and
  `product/3` takes no `:base`.
- A deadline on the whole step through `Task.async_stream/3`'s `timeout:`:
  rejected, because killing the task leaves its `mix test` processes
  running and its slots held until the pool sees them exit.

## Decision

By: person (owner)
Date: 2026-11-24
Rationale: accept as recommended; no task names the repeat's base or its bound, and the fix is on main (repeat.ex reads Gatehouse.Base.ref/1 and Base.changes/2, with_slot takes a wait, seeds have a 30 minute deadline), so task 3.12 records it with its evidence and stays open for a rerun on the current base.
