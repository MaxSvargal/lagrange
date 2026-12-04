## Why

The owner's requirement of 2026-12-04, asked for the tenth time (translated): checks are fully asynchronous to
development and never get in each other's way; checks never slow the work that follows; when tasks finish and join a
train, their places are taken at once by the next tasks, even when those depend on unchecked ones; zero idle between a
task and the next.

The approved `keep-coding-while-the-train-proves` ends a loop at the enqueue (`coding-loop/FR-556`) and starts a
dependent on a *queued* dependency (`coding-loop/FR-558`). Four gaps remain, measured on the RESHER conveyor on 130
over 2026-12-02T14:21Z to 2026-12-04T14:21Z (review `/home/dev1/lanes/rs1202/review-async-1204.md`, design.md
Evidence):

- The slot is refilled at the watch's next tick, not at the hand-back. On the conveyor the next start came a median
  0 min, p90 51 min and at most 118 min after a hand-back; every hand-back waits a pass (~6 min apart) to be seen.
- A dependency counts as met only once its tasks are ticked on the base (`Gatehouse.OpenSpec.DependencyMet`,
  `packages/gatehouse_openspec/lib/gatehouse/open_spec/dependency_met.ex:1`), and `FR-558` widens that only to a
  queued entry. A handed-back branch that is not queued yet (a review block, a conflict, a held queue) still blocks:
  112 of 291 `closed=none` hand-backs named an unlanded dependency; only 30 hand-backs worked stacked.
- Nothing moves a stacked branch when its dependency lands, turns red or is replaced, so a dependent either rebuilds
  on a stale base or waits.
- A session that ends without a hand-back (its launcher's unit killed it, a usage limit) spends a restart: on the
  conveyor 106 of 122 runner-started dev2 sessions died within seconds in the cgroup of the oneshot pass that started
  them, and 117 changes with 2102 open tasks reached the generation cap, 96 of their 702 generations dead at start.

## What Changes

- **A slot is refilled at hand-back (`coding-loop/FR-2019`).** A loop's end (any outcome) starts the watch's start
  pass at once, not at the next tick. Nothing about a check makes a startable change wait: not a running, red or held
  landing, not a red base, not a dependency's unchecked state.
- **A dependent stacks on any unchecked branch (`coding-loop/FR-2020`).** A dependency that has a pushed branch with a
  hand-back (queued or not, red or not) counts as met for the start; the dependent starts from the merge of those
  heads onto the base and records them as `stacked_on`. `coding-loop/FR-558` stays the rule for a queued dependency.
- **A stacked branch moves forward with its dependency (`coding-loop/FR-2021`).** When a dependency lands, its
  dependents' branches get the new base merged in; when it turns red, they keep their stack and get the dependency's
  repaired head merged in when it comes; when it is replaced or dropped, they are re-cut on the base with their own
  commits. A conflict becomes a repair task on the dependent, never a hold.
- **A session's own end costs nothing (`coding-loop/FR-2022`).** Every agent session the loop or a lane launcher
  starts runs in its own unit, never in the cgroup of the pass that started it. A session that ends without a
  hand-back (killed, refused, a usage limit) is resumed or restarted at once and spends no restart of the change's
  budget; only a hand-back that closed nothing for the change's own reason counts.
- **A finished change hands off at its last task (`coding-loop/FR-2030`).** The loop pushes, enqueues and ends when
  the last task closes; the finish gate and its rehearsal run in the lander, and a red finish becomes a fix task
  (`coding-loop/FR-2024`). On the Lagrange loop on 217 the finish gate held a slot 42,049 s in 24 h before
  2026-12-04 14:40 (11 prepushes in the slot, `packages/lagrange_loop/lib/lagrange/loop/runner.ex:889`), and the
  enqueue of `coding-loop/FR-556` is opt-in (`loop: [land: [enqueue: true]]`, default false), so no loop uses it.
  This replaces the in-slot finish of `coding-loop/FR-640`, `FR-641` and `FR-729`; the opt-in key of the approved
  `keep-coding-while-the-train-proves` needs an SCR on that change after approval.

## Non-Goals

- The train, its batches and its proof: `keep-checks-from-holding-anyone` and the approved landing changes.
- The account and load rules for a start: `start-work-by-server-load-only`.
- Choosing which change starts first: `coding-loop/FR-492` stays.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-2019` to `coding-loop/FR-2022` and `coding-loop/FR-2030` (added).

## Metric

- Hand-back to next start, per day, p90 (`coding-loop/FR-2019`). Baseline: the conveyor's 51 min of 2026-12-02/04
  (review F1). Target: under 1 min. Falsified by one hand-back with a startable change and a free slot and no start
  within 60 s.
- Share of hand-backs that closed nothing and name an unlanded dependency. Baseline 112 of 451 (25%). Target 0 for a
  dependency with a pushed branch.
- Sessions ended without a hand-back that spent a restart. Baseline 96 of 702 generations of the stranded changes.
  Target 0.
- Slot seconds after a change's last closed task (`coding-loop/FR-2030`). Baseline: 42,049 s over 11 finishes on
  217 in 24 h before 2026-12-04 14:40. Target: under 60 s per change.

## Impact

- `lagrange_loop`: `Lagrange.Loop.Watch` (start pass on a loop's end, stacked starts), `Lagrange.Loop.Runner` (the
  `stacked_on` record, the forward step), the session launcher (own unit), the restart budget;
  `Lagrange.Loop.Land` and the lander (the finish gate off the slot).
- `gatehouse_openspec`: `Gatehouse.OpenSpec.DependencyMet` (a pushed, handed-back branch as met for a start).
- Depends on `keep-coding-while-the-train-proves` (`coding-loop/FR-556`, `FR-558`).

## Consumers

- The Lagrange loop on 130 and every product loop on its pin, through `mix lagrange.loop`.
  - Cost: none; the start pass runs on events the loop already writes.
  - Escape hatch: `mix lagrange.loop pause --change` holds one change by hand; a stack that does not merge becomes
    a repair task, never a silent wait.
- The RESHER conveyor (`~dev2/orch/rswave`), which bridges these rules by hand until it moves onto the loop
  (review, plan lanes 1 to 3 and 9).
