## Context

A decided ask is delivered by the watch (`Watch.deliveries/3`,
`packages/lagrange_loop/lib/lagrange/loop/watch.ex:1873`) through
`Lagrange.Loop.Delivery`, which closes the item when `Runner.answer/4`
returns and records `delivery_failed` on an error or a dead owner
while the run waits; three failures clear the decision
(`coding-loop/FR-462`). A run reading `running` makes the delivery
count as nothing, so an item can stay decided forever.
`Decide.find_item/2` reads only items without a target
(`packages/lagrange_loop/lib/lagrange/loop/decide.ex:313`), so an ask
item cannot be found by its id. `Inbox.withdraw/2`
(`packages/lagrange_loop/lib/lagrange/loop/inbox.ex:300`) withdraws a
run whose task the picker skips in the tree it is given; a withdrawn
run is a `failed` run with the ask `withdrawn: REASON`.

## Goals / Non-Goals

**Goals:** no decided ask outlives its ask; no ask item outlives a run
that can take it; a run done on `main` leaves the inbox; one run can be
withdrawn by command; an answer to a blocked run costs no coder turn.

**Non-Goals:** the same-ask hold (`coding-loop/FR-717`); delivery on
another host; who may decide.

## Decisions

- **D1. Reproduce first.** Task 1.1 reads dev1's events for the 29
  lost answers of 2026-11-21 and classes each by the path it took
  (killed while `running`, parked again, run ended). The tests of
  `coding-loop/FR-736` are built from the classes found; a path found
  that the requirement does not name becomes an SCR before code.
- **D2. Compare by park, not by text.** A decided item is stale when
  its run has a `parked` event after `decided_at`. *Alternative:*
  compare the ask text. Rejected: a coder that asks the same words twice
  is asking again.
- **D3. Liveness from units the watch already reads.** A `running` run
  is orphaned when the delivery owner is not alive (`alive?/2`, as now)
  and `in_flight/2` lists no loop unit of its loop.
- **D4. Main from the mirror.** `withdraw/2` takes the tree of the
  mirror's `main` (`git show main:openspec/changes/...`), read once per
  tick through `Lagrange.Loop.Git`; `status` and `inbox` pass the same
  tree instead of the checkout.
- **D5. Blocks are named, not matched.** A block is an ask whose text
  equals a skip reason the picker returns for that task now, or an ask
  the runner wrote for a person-red check (`coding-loop/FR-524`, the
  `person-red:` key). The decision of 2026-11-22.
- **D6. A stopped loop withdraws at once.** `Lagrange.Loop.Stop` calls
  `withdraw_run/3` for each waiting run of the loop after it ends the
  loop. The decision of 2026-11-22.

## Risks / Trade-offs

- [A slow delivery is read as dead] -> D3 needs both the owner and the
  loop unit gone; a live unit is never failed.
- [The mirror's `main` lags the server] -> the withdraw only fires on
  a tick found there, so a lag delays it and never withdraws early.
- [A withdrawn blocked run loses the coder's context] -> the run's
  history and worktree stay; the next run of the task starts from the
  branch, as any picked task does.

## Migration Plan

At the first tick after landing, stale decided items are revised,
items of ended runs close, and runs done on `main` are withdrawn; each
is logged. Rollback: revert; the closed items stay closed and their
runs stay as they are.

## Open Questions

None; both were decided on 2026-11-22 (proposal, Decisions).

## Reuse record

- `Lagrange.Loop.Delivery.failed/3`, `last/2`, `recorded/1`
  (`coding-loop/FR-462`).
- `Lagrange.Loop.Watch` `alive?/2`, `in_flight/2`.
- `Lagrange.Loop.Inbox.withdraw/2`, `withdraw_run/3`, `waiting/1`
  (`coding-loop/FR-248`, `coding-loop/FR-524`).
- `Lagrange.Loop.Tasks.pick/2` for skip reasons and ticked tasks.
- `Lagrange.Loop.Decide.undecide/2` and the item actions `close` and
  `revise`.
- `Lagrange.Loop.Stop` for the stop path; `Lagrange.Loop.Git` for the
  read of `main`.

## Forward review

### Related changes

- `hand-an-answer-back-to-the-watch`: `coding-loop/FR-462`, which this
  extends.
- `lift-holds-and-restart-failed-loops-on-their-own`: `coding-loop/FR-717`,
  the same-ask items; not specified again.
- `size-the-loop-database-by-its-run-units`: the database faults behind
  some lost deliveries.

### Options

No new setting. A `--reason` flag on the new command.

### Load and time budget

One read of open decided items per tick (indexed by `repo_root` and
`closed_at`), one `git show` of the changes' task files on `main` per
tick.

### Complexity

O(open decided items + waiting runs) per tick.

### Resource bounds

Bounded by the open items; three tries per decision, as now.

### Recursion and re-entry

A revised item is a fresh ask; its delivery starts from zero failures
because the events are keyed by `decided_at`.

### Failure and degraded mode

When `main` cannot be read the tick withdraws nothing and logs once;
the other rules still run.

### Security and tenancy

n/a; one repository root per read, as now.

### Public interface

New command `mix lagrange.loop withdraw RUN [--reason TEXT]`; new
reasons on items and runs. Compatible.

### Observability

Each revise, close and withdraw is an event with its reason; `status`
and `inbox` show them.

### Second and third step

Once the database waits (`size-the-loop-database-by-its-run-units`),
the faults that killed deliveries drop and `FR-736`'s second case
becomes rare; its count is a metric to watch.

### Grounding

`packages/lagrange_loop/lib/lagrange/loop/watch.ex:1890-1910`,
`packages/lagrange_loop/lib/lagrange/loop/delivery.ex:80`,
`packages/lagrange_loop/lib/lagrange/loop/decide.ex:313`,
`packages/lagrange_loop/lib/lagrange/loop/inbox.ex:300-347`,
`packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex:1396`.
