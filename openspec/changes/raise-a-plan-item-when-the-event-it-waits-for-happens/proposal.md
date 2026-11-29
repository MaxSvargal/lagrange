## Why

The owner asked on 2026-11-25 for proposals to move the orchestrator's routine into the platform and hand it to the steward. The orchestrator keeps its plan as a hand file, `~/orch/stewardize-in/plan-items.tsv`, which its waiter checks every cycle for items past their due time (`~/orch/stewardize-in/plancheck.sh`). MEASURED 2026-11-25: 10 of the file's 64 items carry no time at all but an event: `after-deps` ("13 waits on 08, 12, 15 landing; launch when they are on main"), `after-train33x` ("on train33x LANDED: converge ... retire reapgw"), `after-23`, `after-wake`, `after-train34`. The waiter cannot see those; the orchestrator rereads them by eye. Its holds register holds more of the same form ("On rs08 DONE: launch rs17 on dev1", "On KITPIN2-DONE: launch rs207"). Since 2026-11-22 the orchestrator logged 20 plan and priority rows (lane stewardize-1125, `~/orch/stewardize-1125.md`).

The orchestrator ledger already has a `plan` kind with an open and a `done` state (`packages/lagrange_loop/lib/lagrange/loop/orchestrator.ex:127`, `packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex:54`). The draft keep-the-orchestrators-plan-in-the-loop (on lane plandraft-1125, not on main) gives a plan item a due time the watch raises; an item due on an event is not in it. This lane's draft `lift-a-hold-on-the-event-its-lift-condition-names` defines the event kinds and the steward's read of them.

## What Changes

- **`coding-loop/FR-910`: a plan entry may be due on an event, and the steward raises it when the event happens.** `ledger put plan KEY TEXT` takes `--due-on EVENT` with the events of `coding-loop/FR-906`, and optionally `--brief PATH --host HOST --model MODEL` naming the lane the item starts. Each pass the steward reads the open plan entries with an event, and when one happened it moves the entry to state `raised` and opens one item `plan:KEY` for the orchestrator naming the event and the value read (kind `plan_raise`, `coding-loop/FR-904`). An entry that names a brief is started by the steward's lane start (this lane's draft `start-a-due-lane-on-an-account-with-headroom-and-move-it-on-a-limit`) when a grant covers `lane_start`; the item then says it started. An event entry whose event names a ref, a change or a lane that does not exist is named in the steward's daily digest.

## Non-Goals

- Plan items due at a time: the plan draft on lane plandraft-1125 keeps them.
- Choosing what to plan: the orchestrator writes the entries.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: ADDED `coding-loop/FR-910`.

## Impact

- `packages/lagrange_loop/lib/lagrange/loop/orchestrator.ex`: the `raised` state and the event of a plan entry (in its `data`).
- `packages/lagrange_loop/lib/lagrange/loop/steward.ex`: the plan pass, reusing `HoldEvents` of `coding-loop/FR-907`.
- `packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex`: `--due-on`, `--brief`, `--host`, `--model` of `ledger put`.
- Tests: `packages/lagrange_loop/test/lagrange/loop/steward_plan_events_test.exs` (new).

The app touched is `lagrange_loop`; the modules are `Orchestrator` and `Steward`.

## Consumers

- The orchestrator session, through `packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex`.
  Cost: it writes an event plan entry instead of a line in its plan file.
  Escape hatch: an entry with no event stays as today.
- The steward on the loop host, through `packages/lagrange_loop/lib/lagrange/loop/steward.ex`.
  Cost: one event read per open plan entry per pass.
  Escape hatch: without a `plan_raise` grant it raises nothing and the orchestrator reads the ledger by hand.

## Metric

| Item | Baseline (MEASURED 2026-11-25) | Target |
|---|---|---|
| Plan items due on an event kept outside the platform | 10 of 64 | 0 |
| Minutes from the event to the raised item | one orchestrator cycle, unbounded overnight | one steward pass (5) |
