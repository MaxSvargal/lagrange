## Why

The systemic review of 2026-12-19 (holds-watch report, defects D1-D4, D8,
D12, and the landing report's D5) found that the watch tick, the health
pass and several waits have no exit:

- The tick runs about sixty steps with no rescue
  (`packages/lagrange_loop/lib/lagrange/loop/watch.ex:194`, `ticked/3`), and
  `Train.intake` matches only two outcomes
  (`packages/lagrange_loop/lib/lagrange/loop/train.ex:40`). One
  raising step, such as `Train.intake`'s `CaseClauseError` on an outcome
  other than landed or failed, kills every later step and crash-loops the
  watch, and the liveness row is stamped for held ticks too.
- `HealthPass.findings/1` concatenates about thirty checks; one raise kills
  the pass, including the `ticks` check that is the only detector of a dead
  tick (`packages/lagrange_loop/lib/lagrange/loop/health_pass.ex:238`).
- `Hold.until` is optional and nothing reads it generically. A limit hold
  keeps its reset only in the `lifts` text and is lifted only when its
  account is tried; `LimitHold.latest/1` raises `MatchError` on any other
  `lifts` (`packages/lagrange_loop/lib/lagrange/loop/limit_hold.ex:31`).
- A limit refusal while an answer is delivered counts as a failed try; at
  the third, within about three minutes, the recorded decision is cleared
  (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:3762`,
  `packages/lagrange_loop/lib/lagrange/loop/delivery.ex:79`).
- `Reap.gone/2` treats every run answered on another host as live forever
  (`packages/lagrange_loop/lib/lagrange/loop/reap.ex:96`).

## What Changes

- **`coding-loop/FR-10324`: each watch tick step runs isolated; a raising
  step opens one critical `tick-step:` item naming it, the rest run, and
  only a complete, unheld tick stamps liveness.**
- **`coding-loop/FR-10325`: each health check runs isolated; a raising check
  is one critical `health-check:` finding naming it, the rest run.**
- **`coding-loop/FR-10326`: every hold carries an `until`; a limit hold
  carries its reset there, and the code places no hold whose `lifts` no
  lifter reads.**
- **`coding-loop/FR-10327`: a watch step lifts every self-lifting hold past
  its `until` and turns every other expired hold into one critical person
  item.**
- **`coding-loop/FR-10328`: a usage limit or egress refusal during a
  delivery is a wait that counts toward no try and keeps the decision.**
- **`coding-loop/FR-10329`: an answer process is live only on its host and
  boot, or while its host holds a live key of the loop.**

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: coding-loop/FR-10324 to coding-loop/FR-10329 (added).

## Non-Goals

- Deadlines on every task run wait (`wait_until` on park, review F2), a
  keeper that renews only on runner progress (F4), and stopping units with a
  hung child (D6): later changes.
- Bounding a parked loop's keys (`loop_move.ex` park, D16).
- A required severity on `Inbox.alert` in place of the critical prefix list.

## Metric

- Watch stalls without a critical item: every incident of class 16 in the
  review's month. Target: 0; each raise is an item within one tick.

## Consumers

- Every loop host's watch and health pass, through `Lagrange.Loop.Watch`,
  `Lagrange.Loop.HealthPass` and `Lagrange.Loop.HoldExpiry`.

Generic: no product is named; holds, items and runs are the loop store's.

Cost: one step wrapper, one change module, one watch step, one migration.
Escape hatch: a hold placed again with a later `until` closes its item.

## Impact

- `lagrange_loop`: `Lagrange.Loop.Watch`, `Lagrange.Loop.HealthPass`,
  `Lagrange.Loop.HoldExpiry`, `Lagrange.Loop.Store.Hold` and
  `Lagrange.Loop.Store.Hold.Bound`, `Lagrange.Loop.LimitHold`,
  `Lagrange.Loop.Reap`, `Lagrange.Loop.Runner`, `Lagrange.Loop.Delivery`,
  `Lagrange.Loop.Train`, `Lagrange.Loop.Pin`, `Lagrange.Loop.Store.Item`,
  `mix lagrange.loop watch`; migration `require_a_bound_on_every_hold`.
