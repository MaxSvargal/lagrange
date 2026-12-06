## Why

An ask stays in the inbox after its run can no longer take an answer, and the owner's answer to it is lost. A decided ask item stays open with its decision when the delivery process dies or the run returns to `waiting`, so `Lagrange.Loop.Decide` (`packages/lagrange_loop/lib/lagrange/loop/decide.ex:313`) refuses the next answer as `already decided` and the run can never be answered again. Separately, a waiting run whose task is already ticked on `main` is never withdrawn, and answering a run that is merely blocked costs an opus turn and a precommit gate (MEASURED 2026-11-22 on dev1, 16 cores).

## Evidence

- 2026-11-21, dev1: 29 answer (delivery) units failed: reaped, a merge-state error, or a loop database error (see `size-the-loop-database-by-its-run-units`). Their answers were lost: the items kept their decisions, and the runs went back to waiting with no way to answer them.
- The watch already counts a started delivery whose owner unit is gone as failed, but only while the run reads `waiting` (`packages/lagrange_loop/lib/lagrange/loop/watch.ex:1915`); while the run reads `running` the delivery counts as nothing (`packages/lagrange_loop/lib/lagrange/loop/watch.ex:1912`). A run left `running` by a killed delivery unit, and a run that went back to `waiting` with a new ask while the item still holds the decision of the old one, both keep the item decided, so `decide` refuses the next answer as `already decided`. Which of these paths the 29 took is not yet measured; task 1.1 reproduces it on dev1 before the fix.
- An ask item whose run has failed cannot be closed: `Decide.find_item/2` (`packages/lagrange_loop/lib/lagrange/loop/decide.ex:313`) skips every item that has a `target`, so `decide ITEM` does not find it, and `decide RUN` refuses a run that is not waiting. Item `bfcafa00` on dev1 is one.
- `same_ask` items stayed open after their runs moved on. `lift-holds-and-restart-failed-loops-on-their-own` (`coding-loop/FR-717`, approved, not landed) closes a `same_ask` item once fewer than 3 of its runs still wait; this draft does not specify it again and adds this as its evidence.
- `Inbox.withdraw/2` (`packages/lagrange_loop/lib/lagrange/loop/inbox.ex:351`, `coding-loop/FR-248`) withdraws only a waiting run whose task is open and skipped by the picker. A run whose task is ticked on `main`, or whose change is archived there, stays waiting. `status` calls it with the checkout itself as the tree (`packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex:1547`), not `main`, and no CLI command withdraws one run.
- A loop that is stopped (its watch not running) leaves its waiting runs as asks in the inbox; nothing withdraws them until a watch ticks again.
- Answering a run that only waits for something outside it (another change to land, a person step) resumes the coder: one opus turn and one precommit gate to learn the block still holds.
- Measured by the orchestrator on 2026-12-06: three change requests of RESHER change 12 (SCR-003 twice, SCR-020) waited on a person though RESHER main had already decided them (f8ad17846, 7b535c687) and their tasks were ticked on main. `coding-loop/FR-738` withdraws such a run, and `coding-loop/FR-737` closes its `change_request` item, which `Lagrange.Loop.Inbox` lists as an ask kind (`packages/lagrange_loop/lib/lagrange/loop/inbox.ex:332`).

## What Changes

- **A decided ask never outlives the ask it answered** (`coding-loop/FR-736`). At each tick the watch reads every open decided ask item against its run: a run back at `waiting` with an ask newer than the decision gets the item revised to the new ask with its decision cleared; a run reading `running` with neither its delivery unit nor a loop unit alive counts as a failed delivery, so the three-tries rule of `coding-loop/FR-462` applies, and after the last try the run ends `failed` and the picker takes the task again.
- **An ask item of a run that cannot wait is closed** (`coding-loop/FR-737`). `decide ITEM` finds an item by id whatever its target. An open ask item whose run is failed (withdrawn included), converged, stalled, refused or gone is closed by the watch at its next tick with the run's state as the reason, and `decide` on it closes it.
- **A waiting run whose task is done on `main` is withdrawn** (`coding-loop/FR-738`). At each tick, and in `status` and `inbox`, the loop reads tasks from the mirror's `main` and withdraws a waiting run whose task is ticked there or whose change is archived there, with the reason `done on main at SHA`.
- **`mix lagrange.loop withdraw RUN [--reason TEXT]`** (`coding-loop/FR-739`) withdraws one waiting run, as `Inbox.withdraw_run/3` does, and closes its ask item.
- **A stopped loop's waiting runs leave the inbox** (`coding-loop/FR-739`). When a loop is stopped, its waiting runs are withdrawn with the reason `loop stopped`; starting the loop again picks their tasks afresh.
- **A blocked run's answer needs no coder turn** (`coding-loop/FR-740`). An answer to a run whose ask names a block outside the run (`waits for X to land`, a person step) withdraws it instead of resuming the coder; the picker takes the task again once the block clears.

## Non-Goals

- How a `same_ask` hold lifts; `coding-loop/FR-717` covers it.
- Retrying a delivery on another host or slot.
- Changing who may decide an item.

## Capabilities

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-736`, `FR-737` and `FR-740`, the delivery of a decided ask, the item lookup of `Lagrange.Loop.Decide` and the answer to a blocked run.
- `loop-watch`: `coding-loop/FR-738` and `FR-739`, a run done on `main`, the `withdraw` command and a stopped loop's asks.

## Decisions

Each answer below is the orchestrator's pick under the person's standing grant 13, 2026-11-22.

- **A stopped loop withdraws its waiting runs at once.** There is no grace period; a loop started again picks the tasks afresh, and the withdrawn runs keep their asks in their history.
- **A block outside the run is named by the picker and the runner, not by matching free text.** An ask counts as a block when its text is one of the picker's skip reasons (`Lagrange.Loop.Tasks.pick/2`) or the runner wrote it as a person step; any other ask resumes the coder as now.

## Metric

- Answers lost on dev1 on 2026-11-21: 29 (MEASURED 2026-11-22). Target 0: every decided ask is delivered, or its ask is open again for a new answer within one tick of the fault.
- Open ask items of runs that are not waiting: at least 1 on dev1 on 2026-11-22 (`bfcafa00`). Target 0 after one tick.
- Waiting runs whose task is ticked on `main`: counted by task 1.1. Target 0 after one tick.

## Impact

- `lagrange_loop`: `Lagrange.Loop.Delivery` and `Lagrange.Loop.Watch.deliveries/3` (the decided-ask read), `Lagrange.Loop.Decide.find_item/2`, `Lagrange.Loop.Inbox.withdraw/2` and `withdraw_run/3`, `Lagrange.Loop.Stop` (the stopped loop's runs), `Lagrange.Loop.Runner.answer/4` (the blocked run), `mix lagrange.loop` `withdraw`, `status` and `inbox`.
