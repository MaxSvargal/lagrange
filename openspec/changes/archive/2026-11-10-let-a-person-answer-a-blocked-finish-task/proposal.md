## Why

On the server loop a finish repair task (`finish-1`, made by the finish
after `land_red`) parked as blocked: its run waited on a person and the
loop ended `waiting`. `mix lagrange.loop answer RUN TEXT` then moved the
run to `running` and looked the task up in the change's `tasks.md`,
where a finish repair task never is. The lookup crashed, the run stayed
`running` with its old ask, and every later answer was refused as "not
waiting on a person". A person cannot answer a blocked finish task.

## What Changes

- The `finish_repair` event records the repair task's text.
- `answer` finds the run's task before it resumes the run: in
  `tasks.md`, else from the loop's `finish_repair` event of that task.
  A task found in neither returns an error and leaves the run waiting
  (`coding-loop/FR-005`, new scenario S3).
- The two park helpers of the runner share one transition to `waiting`.

## Non-Goals

- Repairing a run already left `running` by the old answer.
- Resuming the landing after the answered repair converges; the next
  `mix lagrange.loop run` of the change finishes it as before.

## Impact

- `packages/lagrange_loop/lib/lagrange/loop/runner.ex`,
  `packages/lagrange_loop/lib/lagrange/loop/finish.ex` and
  `packages/lagrange_loop/test/lagrange/loop/finish_test.exs`.
- Capability: `coding-loop`.

## Consumers

- `mix lagrange.loop answer`. Cost: one read of the loop's events when
  the task is not in `tasks.md`.
