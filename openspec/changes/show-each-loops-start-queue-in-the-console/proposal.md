## Why

On 2026-11-25 the owner asked: "the console shows nothing planned for the
loop, why?" Lane loopqueue found no defect: the console has no view of
what the loop would start next, and no spec asks for one (the lane's
report is `loopqueue-1125.md` section 1 in the orchestrator's reports).
The owner cannot tell, from the console, whether a loop is idle because
nothing is approved, because every change is held, because a dependency
is open, or because a lane holds the claim.

What the console is given today cannot answer it:

- The state reporter sends each change as `openspec.change` with status,
  level, depends_on, ticked and total, estimate, spent tokens,
  approved_by and status_since, and no priority, no start order and no
  reason a change waits
  (`packages/lagrange_loop/lib/lagrange/loop/state_reporter.ex:117-142`).
  Holds go out as `loop.hold` rows with target, by and lifts
  (`packages/lagrange_loop/lib/lagrange/loop/state_reporter.ex:199-212`).
- The watch alone knows the order and the reasons: it ranks by priority
  with inherited priority, then waiting count, then id
  (`packages/lagrange_loop/lib/lagrange/loop/watch.ex:633`) and its
  `decide/2` returns the start lines and a reason per waiting change
  (`packages/lagrange_loop/lib/lagrange/loop/watch.ex:385-386`).
- The console computes its own forecast: the Changes page marks every
  open change with no open dependency `ready` and starts every change at
  `now` or after its dependencies, ignoring priority and holds
  (`apps/lagrange_console/lib/lagrange_console/schedule.ex:95`,
  `apps/lagrange_console/lib/lagrange_console/schedule.ex:169`). The
  Overview loop card lists only runs that are `running`
  (`apps/lagrange_console/lib/lagrange_console/work.ex:117-118`) and holds
  appear on the Waiting page only
  (`apps/lagrange_console/lib/lagrange_console/waits.ex:8`).
- `monitoring-console/FR-003` asks for forecast order and waiting or ready
  marks, not for the loop's order
  (`openspec/changes/archive/2026-12-29-watch-the-platform-from-a-console-app/specs/monitoring-console/spec.md:60`).

## Evidence

See design.md, Evidence: the dev1 loops on 2026-11-25 (both held, RESHER
with 0 priorities, Lagrange with priorities on a diverged base) and the
console page that showed nothing.

## What Changes

- **The reporter sends each loop's start queue (`coding-loop/FR-838`).**
  Each tick the state reporter writes one `loop.queue/REPO` subject. It
  lists the open approved changes in the order the watch would start them
  (the order of `decide/2`: priority, inherited priority, then the watch's
  own order), each with its rank, its priority and whether the priority is
  its own or inherited, and one state: `startable`, `waiting` (naming the
  open dependencies), `held` (naming the hold, who set it and its text; the
  `unprioritized` hold and the `all` hold included) or `claimed` (naming
  the holder, a lane or a loop).
- **An empty queue says why (`coding-loop/FR-839`).** When no entry is
  `startable`, the subject carries `nothing_startable` with one cause
  and its detail: `all-hold`, `unprioritized-hold`, `stream-hold`,
  `no-approved-change`, `every-change-waiting` or `every-change-claimed`.
- **The console shows the queue and computes nothing
  (`monitoring-console/FR-033`).** The Overview loop card and the
  Changes page list each loop's queue in the reported order with the
  state mark and its detail. The console never sorts or ranks it.
- **The console says why it is empty (`monitoring-console/FR-034`).**
  A loop whose queue has no startable entry shows `nothing startable
  because ...` with the reported cause. A loop that reports no queue
  shows `queue not reported`, never an empty list.

## Non-Goals

- Changing the order. The watch's order, priority, holds and claims stay
  as they are; this change reports them.
- Replacing the console's forecast of `monitoring-console/FR-003`. It
  stays; the queue is a second view of what the loop will do.
- Lifting a hold or setting a priority from the console.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-838`, `coding-loop/FR-839` (added).
- `monitoring-console`: `monitoring-console/FR-033`, `monitoring-console/FR-034` (added).

## Metric

- Questions of the form "why does the loop start nothing" that need a
  shell on the loop host: 1 on 2026-11-25 (the owner's question, answered
  by a lane reading `status` and the repository). Target: 0, the console
  page answers it.
- Loops whose start queue the console shows: 0 of 2 on 2026-11-25.
  Target: every reporting loop.

## Impact

- `lagrange_loop`: `Lagrange.Loop.StateReporter` (the `loop.queue`
  subject), `Lagrange.Loop.Watch` (expose the decision it already makes
  for the reporter, without a second computation).
- `lagrange_console`: `LagrangeConsole.Work` and the Overview and
  Changes pages read and show the subject; `LagrangeConsole.Schedule`
  is not changed.
- Related, not dependencies: `watch-the-platform-from-a-console-app`
  (`monitoring-console/FR-003`, the forecast this view sits beside),
  `commit-a-steer-outside-its-database-transaction` (priorities that
  reach the base).
