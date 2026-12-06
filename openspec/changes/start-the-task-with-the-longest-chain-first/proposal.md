## Why

RESHER (orchestrator, 2026-12-06): 79% of task time waits on a dependency and the longest chain is 18 tasks. The time
to finish all work is at least the length of that chain, yet nothing starts it first:

- The watch orders changes by priority, then by how many changes wait on each (`coding-loop/FR-492`), a count of
  changes, not the length of the task chain behind a task.
- The runner picks a change's next task by affinity within its order (`coding-loop/FR-348`).
- A loop turn, a gate run and a lane start wait in three places with three orders: the turn's room rule
  (`coding-loop/FR-1922` of the draft `start-work-by-server-load-only`), the heavy-run queue and the lane-gate
  seats. A gate run that ten tasks wait on can sit behind a new turn nothing waits on.

Gate time on 2026-12-05: 77% not green; `red_agent` held 13.7 hours.

The figures and where they were read are in design.md, Evidence.

## What Changes

- **Critical path first (`coding-loop/FR-2062`).** Each open task gets a priority: the number of tasks on the
  longest chain of open tasks that wait on it through `{after:}` edges, in any change (`spec-process/FR-003`). The
  watch starts, and the runner takes, the ready task with the highest priority first; `coding-loop/FR-492`'s count
  and the task order break ties.
- **One admission queue (`coding-loop/FR-2063`).** Every waiting loop turn, gate run and lane start on a host waits
  in one queue ordered by that priority, older first on a tie, and every ten minutes of waiting adds one. The room
  rule of `coding-loop/FR-1922` admits the head whenever there is room; the queue only orders.

## Non-Goals

- How much may run: `start-work-by-server-load-only` keeps the room rule.
- Gate off the turn and the shared build lock: lanes lgasyncgate-1206 and lgprepfast-1206.
- File-level edges and batching: lane lgtaskpar-1206; this change only orders what is ready.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-2062`, `coding-loop/FR-2063` (added).

## Metric

- Wall time from the approval of a set of changes to the last landing, against its longest chain times the median
  task time. Baseline to measure in task 3.1; RESHER waiting share 79% (2026-12-06). Target: waiting share under 40%.

## Impact

- `packages/lagrange_loop/lib/lagrange/loop/schedule.ex`, `watch.ex`, `runner.ex`, `load_admission.ex`;
  `packages/gatehouse/lib/gatehouse/heavy_run/queue.ex` through a priority callback the loop supplies.
