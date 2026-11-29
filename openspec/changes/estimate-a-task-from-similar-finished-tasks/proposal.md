## Why

A task's token estimate is the `{tokens: N}` its author typed, or the
session's mean when there is none
(`openspec/specs/coder-sessions/spec.md:178`). The author guesses: task
1.1 of `declare` was marked 40000 and ran well over, and the session
rotated mid-task. The loop already records each task's estimate and its
actual size (`openspec/specs/coder-sessions/spec.md:181`), so the history
to predict from exists and nothing reads it. The readiness check only
warns that an estimate is missing
(`openspec/specs/verification/spec.md:1299`).

## What Changes

- **A prediction from similar finished tasks (`coding-loop/FR-660`).**
  `mix lagrange.loop estimate CHANGE` predicts each open task's tokens as
  the median actual size of the most similar finished tasks: same kind
  (behaviour, no-behavior, person, measurement), nearest count of files
  the task names, same package of its first file. It prints the
  prediction beside the declared estimate, with the neighbours used.
  With fewer than five neighbours it prints none.
- **A task predicted over budget is split or rotated (`coding-loop/FR-661`).**
  The readiness check and approval print a `warning` for a task whose
  prediction exceeds half of `session_tokens`, naming the figures and
  "split this task". The runner takes the larger of the declared estimate
  and the prediction when it decides to rotate before a task.

## Non-Goals

- Choosing the model per task (`route-each-task-to-the-cheapest-model-that-passes`).
- Weekly cost reporting (`report-cost-speed-and-quality-each-week`).
- Splitting a task automatically: the warning asks the author.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coder-sessions`: `coding-loop/FR-660` and `coding-loop/FR-661` (added).

## Impact

- `packages/lagrange_loop/lib/`: a predictor over the task run events; `estimate` subcommand; the rotation input.
- `packages/gatehouse_openspec/lib/`: the readiness warning reads the prediction when the loop store is reachable.

## Metric

`task_estimate_error`, lower: the median of |estimate - actual| / actual
over tasks closed in a week, estimate being what the runner used. Falsified
if after four weeks it is not below the same figure for typed estimates.
