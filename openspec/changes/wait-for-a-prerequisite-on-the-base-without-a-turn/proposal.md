## Why

A product loop starts tasks whose prerequisites are not on its base, and
each such start costs a turn and ends as a failed or stalled run. The
task picker (`packages/lagrange_loop/lib/lagrange/loop/tasks.ex:44`) reads
the "after `NAME` lands" phrase and `depends_on`, but it judges a
prerequisite against whatever tree the change came from, not against the
loop's base, and it reads no task of another change and no approval that
exists only on a train branch.

## Evidence

Measured 2026-11-21 on dev1 from the loop database `lagrange_loop_dev1`
(tables `task_runs`, `holds`) and the watch journals:

- RESHER, last 72 h: 59 task runs, 1 converged, 25 failed, 10 stalled,
  4 refused, 15 waiting. Lagrange over the same window: 139 runs, 76
  converged.
- 19 of the 35 RESHER failed or stalled runs were started and then
  withdrawn because a prerequisite had not landed:
  - change 184, tasks 2.3, 3.3, 4.3 and 6.1: "waits for 151 to land";
  - change 154, tasks 5.2 to 6.5: "waits only on change 151 task 1.5";
  - change 203, tasks 1.2 to 6.3: "contract.yaml approved in a train,
    not landed".
- Change 15 holds 12 parked asks "task X waits for tasks 1.1, 2.1 to land
  in task order".
- RESHER runs its loop on its Lagrange pin `f9c5b90d`, 112 commits
  behind Lagrange main, so even the approved task-order rules below reach
  it only when the pin is raised
  (`raise-a-lagging-product-pin-from-the-steward`).

## What Changes

- **A task waits on the base for every prerequisite, without a run
  (`coding-loop/FR-713`).** Before it starts a task, the picker reads its
  prerequisites against the loop's base head: the predecessors of
  `coding-loop/FR-465`; each change in `depends_on`, each
  `{after: NAME}` (`verification/FR-1386`) and each "after `NAME` lands"
  phrase, met only when NAME is archived on the base; a task of another
  change, written `{after: NAME#ID}`, met when that task is ticked on the
  base; and the change's own approval, met only when its
  `.openspec.yaml` and `contract.yaml` read `approved` on the base. A task
  with an unmet prerequisite is `queued`: no run row, no turn, no park,
  no ask, no breaker count. A product's change named by its leading
  number (`151`) resolves to the change directory with that number.
- **A run that names an unmet prerequisite is withdrawn, not failed
  (`coding-loop/FR-714`).** When a running task's park or closing note
  names a prerequisite of another change or an approval that the base
  does not hold, the loop records the cause `dependency`, withdraws the
  run as `coding-loop/FR-467` withdraws a same-change wait, opens no ask,
  and queues the task. `status` and the wait line name the prerequisite
  and the base sha it was read on.

## Non-Goals

- Ordering inside one change: `coding-loop/FR-465` to `FR-467`
  (`run-a-task-after-the-tasks-it-builds-on`, approved) own it; this
  change adds the cross-change and approval cases and reads all of them
  on the base.
- Making authors write markers: `refuse-task-dependencies-the-picker-cannot-read`
  (approved, on `lane/loop-idle-1121`) refuses free-text dependencies at
  approval.
- Raising a product's pin; see `raise-a-lagging-product-pin-from-the-steward`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-713` and `coding-loop/FR-714` (added).

## Metric

- Runs started and then withdrawn for an unmet prerequisite, per 72 h:
  19 on RESHER on 2026-11-21. Target 0 started; the same tasks appear as
  `queued` with no turn spent.
- RESHER converged share of task runs, per 72 h: 1 of 59 on 2026-11-21.

## Impact

- `lagrange_loop`: `Lagrange.Loop.Tasks` (the base read),
  `Lagrange.Loop.Schedule` (`{after: NAME#ID}`), `Lagrange.Loop.Watch`
  (the wait line), `Lagrange.Loop.Runner` (the withdrawal).
- `gatehouse_openspec`: `Gatehouse.OpenSpec.Ready` reads the marker form.
- Products: no setting; a numbered change name resolves by its number.
