# Check a loop task by its own tests

## Why
Each task commit of a loop under the default `task_gate: :async` starts a full gate (`packages/lagrange_loop/lib/lagrange/loop/config.ex:143`). In the seven days before 31.12.2026 RESHER had 79 of them with a median of 68 minutes, 8 of them green, and the runs of its four slots waited on their verdicts. The owner's rule of 31.12.2026: a session runs the tests of its own tasks only, the tests a change reaches run at the landing, and the next task starts at once. The mode for it is there, `task_gate: :end` (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:4555`), and no host can turn it on for its loops. Its check reads only `mix test` commands after the word Verify (`packages/lagrange_loop/lib/lagrange/loop/task_verify.ex:10`): a RESHER task names its test files after other words, in 366 lines, and would pass with nothing run.

## What Changes
- A host profile may hold `task_gate: :end`; it stands where the repository keeps the default.
- A task without a Verify command is checked by the test files it names and the ones its turn changed.
- A run for want of a seat is no red of the task.

## Non-Goals
- The finish gate and the checks of a landing stay as they are: a head without a green verdict does not land.
- The default of the platform stays `:async`; a repository that names another mode keeps it.
- The guards of a task (protected files, removed tests, the task ledger) run in front of each commit as before.

## Capabilities
### Modified Capabilities
- `coding-loop`: `coding-loop/FR-12494`, `coding-loop/FR-12495`.

## Impact
`Lagrange.Loop.HostProfile`, `Lagrange.Loop.Config`, `Lagrange.Loop.TaskVerify`; the `loop_host` role writes the row's `task_gate`.

## Consumers
- The loops of RESHER, Lagrange, Axonn and Reelsberry. Cost: one line in the inventory of a host and a converge, after its loops run this version. Escape hatch: leave the line out, or name `task_gate: :sync` in the repository.

## Metric
| metric | now | target | where read |
|---|---|---|---|
| task_gate_minutes | median 68 in RESHER, 79 gates in seven days | under 10 per task, one full gate per run | `events` of the loop's store, `gates/*.log` |
