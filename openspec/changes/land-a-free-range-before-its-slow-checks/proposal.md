# Land a free range before its slow checks

## Why
A RESHER landing waits for its Ash sections, static and OpenSpec checks in front of the push (`packages/gatehouse/lib/gatehouse/hotfix_land.ex:45`). On 31.12.2026 the batch started at 08:34 was at `static` at 10:43. Its first branch had landed at 10:11 through the steward, which proved the same commits a second time in 55 minutes. In the 24 hours before, `packages/lagrange_loop/lib/lagrange/loop/task_gate.ex` took three seats per task turn, one per guard, and `task_ledger` was red 13 times of 13: RESHER lists no such step, so no tick was judged.

## What Changes
- A project may name the paths that keep every check in front of the push. A range that changes none of them lands on its merge, build, guards and tests; the proof of the landed `main` meets the rest.
- A landing refuses only the test failures the remote's `main` does not have.
- The steward leaves a branch alone while a recent batch branch holds it.
- The guards of a task run in one seat, and `task_ledger` runs by name in a project that lists no such step.

## Non-Goals
- A project without the setting lands as before.
- No guard is left out or put off: removed tests and protected files are judged in front of every push.

## Capabilities
### Modified Capabilities
- `landing`: `landing/FR-015`, `landing/FR-016`.
- `coding-loop`: `coding-loop/FR-12492`, `coding-loop/FR-12493`.

## Impact
`Gatehouse.HotfixLand`, `Gatehouse.Landing`, `Gatehouse.StepRun`, `Lagrange.Loop.TaskGate`, `Lagrange.Loop.Steward.HandbackLand`; one setting, `land: [checks_after: [unless: GLOBS]]`.

## Consumers
- RESHER, Axonn and Reelsberry land through it. Cost: the pin raise, and one line of settings for the faster landing. Escape hatch: leave the setting out.

## Metric
| metric | now | target | where read |
|---|---|---|---|
| landing_hours | over 2.1 h for the batch of 31.12.2026 08:34, unfinished | under 1 h for a range without a held path | `last-landing-REPO.log` |
