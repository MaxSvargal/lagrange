## Why

An ask stays in the inbox after its run can no longer take an answer, and the owner's answer to it is lost. A decided ask item stays open with its decision when the delivery process dies or the run returns to `waiting`, so `Lagrange.Loop.Decide` (`packages/lagrange_loop/lib/lagrange/loop/decide.ex:313`) refuses the next answer as `already decided` and the run can never be answered again. Separately, a waiting run whose task is already ticked on `main` is never withdrawn, and answering a run that is merely blocked costs an opus turn and a precommit gate (MEASURED 2026-11-22 on dev1, 16 cores).

## Evidence

- 2026-11-21, dev1: 29 answer (delivery) units failed: reaped, a merge-state error, or a loop database error (see `size-the-loop-database-by-its-run-units`). Their answers were lost: the items kept their decisions, and the runs went back to waiting with no way to answer them.
- `Lagrange.Loop.Delivery` (`packages/lagrange_loop/lib/lagrange/loop/delivery.ex:80`) records `delivery_failed` only when `Runner.answer/4` returns an error. A delivery whose process is killed or reaped records nothing, so the three-tries rule of `coding-loop/FR-462` never clears the decision.
- An ask item whose run has failed cannot be closed: `Decide.find_item/2` (`packages/lagrange_loop/lib/lagrange/loop/decide.ex:313`) skips every item that has a `target`, so `decide ITEM` does not find it, and `decide RUN` refuses a run that is not waiting. Item `bfcafa00` on dev1 is one.
- `same_ask` items stayed open after their runs moved on. `lift-holds-and-restart-failed-loops-on-their-own` (`coding-loop/FR-717`, approved, not landed) closes a `same_ask` item once fewer than 3 of its runs still wait; this draft does not specify it again and adds this as its evidence.
- `Inbox.withdraw/2` (`packages/lagrange_loop/lib/lagrange/loop/inbox.ex:300`, `coding-loop/FR-248`) withdraws only a waiting run whose task is open and skipped by the picker. A run whose task is ticked on `main`, or whose change is archived there, stays waiting. `status` calls it with the checkout itself as the tree (`packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex:1396`), not `main`, and no CLI command withdraws one run.
- A loop that is stopped (its watch not running) leaves its waiting runs as asks in the inbox; nothing withdraws them until a watch ticks again.
- Answering a run that only waits for something outside it (another change to land, a person step) resumes the coder: one opus turn and one precommit gate to learn the block still holds.

## What Changes

- **A delivery that ends without moving the run gives the decision back.** The watch reads a delivery whose owner unit or process is gone while its run still waits, and a run that returned to `waiting` after a delivery, as a failed delivery: it records `delivery_failed` with the cause it can see (reaped, exit status, the unit's last line), so the three-tries rule of `coding-loop/FR-462` applies; after the last try the decision is cleared and the ask takes a new answer.
- **An ask item of a run that cannot wait is closed.** `decide ITEM` finds an item by id whatever its target. An open ask item whose run is failed, withdrawn, converged or gone is closed by the watch at its next tick with the run's state as the reason, and `decide` on it closes it.
- **A waiting run whose task is done on `main` is withdrawn.** At each tick, and in `status` and `inbox`, the loop reads tasks from the mirror's `main` and withdraws a waiting run whose task is ticked there or whose change is archived there, with the reason `done on main at SHA`.
- **`mix lagrange.loop withdraw RUN [--reason TEXT]`** withdraws one waiting run, as `Inbox.withdraw_run/3` does, and closes its ask item.
- **A stopped loop's waiting runs leave the inbox.** When a loop is stopped, its waiting runs are withdrawn with the reason `loop stopped`; starting the loop again picks their tasks afresh.
- **A blocked run's answer needs no coder turn.** An answer to a run whose ask names a block outside the run (`waits for X to land`, a person step) withdraws it instead of resuming the coder; the picker takes the task again once the block clears.

## Non-Goals

- How a `same_ask` hold lifts; `coding-loop/FR-717` covers it.
- Retrying a delivery on another host or slot.
- Changing who may decide an item.

## Capabilities

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-462` (delivery failures include a dead delivery), the item lookup of `Lagrange.Loop.Decide`.
- `loop-watch`: `coding-loop/FR-248` (withdraw a run done on `main`), a new `withdraw` command, a stopped loop's asks.

## Open questions for the person

- Should a stopped loop withdraw its waiting runs at once, or keep them for a grace period in case it is restarted soon? Assumed: at once; the task is picked again on restart.
- Which ask texts count as a block outside the run? Assumed: the picker's own skip reasons and asks the runner wrote as a person step.

## Impact

`packages/lagrange_loop` (`Lagrange.Loop.Delivery`, `Lagrange.Loop.Decide`, `Lagrange.Loop.Inbox`, `Lagrange.Loop.Watch` tick, `mix lagrange.loop` `withdraw`, `status` and `inbox`).

## Consumers

- The RESHER and Lagrange loops on dev1, which lost 29 answers on 2026-11-21: a lost delivery comes back as an answerable ask (`packages/lagrange_loop/lib/lagrange/loop/delivery.ex`).
  Cost: one more read of units per tick.
  Escape hatch: `mix lagrange.loop decide` as now, which now finds every item.
- The orchestrator's inbox on dev1: asks of runs whose tasks landed on `main` leave it without a turn (`packages/lagrange_loop/lib/lagrange/loop/inbox.ex`).
  Cost: one read of `main`'s task files per tick.
  Escape hatch: `mix lagrange.loop withdraw RUN`.
