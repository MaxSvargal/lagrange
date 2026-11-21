## Why

The loop has a fixed number of turns per account
(`Lagrange.Loop.Accounts`,
`packages/lagrange_loop/lib/lagrange/loop/accounts.ex:4`), and nobody is
told when most of them sit idle while approved work waits. The approved
`keep-each-seat-full-of-coding-sessions` (`coding-loop/FR-562`,
`FR-564`, no task ticked) measures a seat's coding share against its lane
target and raises an item after 30 minutes below target. A seat is a
host; turns are spent per account, and two accounts can share one host
or spread over two. This change measures what the subscriptions pay for:
busy turns against each account's turns, raised from the steward, which
runs on Lagrange main and not on a product's pin.

## Evidence

Measured 2026-11-21 on dev1 from the loop database `lagrange_loop_dev1`
(tables `task_runs`, `holds`) and the watch journals:

- Capacity: 12 turns, account dev1 6 and account dev2 6. At 19:45 MSK
  7 RESHER runs were active and 4 turns were busy (a third of capacity).
- RESHER, last 72 h: 59 task runs, 1 converged, 25 failed, 10 stalled,
  4 refused, 15 waiting. Lagrange: 139 runs, 76 converged.
- The idle turns had causes the loop already records: 19 runs withdrawn
  for an unlanded prerequisite, 6 Lagrange streams and 1 RESHER stream
  held by `park_ceiling`, same-ask holds outliving their runs on 151, 152
  and 174, and 433 "Waiting for lock on the build directory" lines in
  48 h (fixed in code by `lane/loop-build-lock`).

## What Changes

- **Busy turns per account are measured (`coding-loop/FR-719`).** Each
  steward pass samples, per account, the turns running and the account's
  `turns` from the host profiles that name it, and gives each idle turn
  one cause: `no_work`, `dependency`, `hold`, `ask`, `load`, `gate_wait`,
  `lock_wait`, `limit` or `claim`. It appends one `utilization` event per
  account. `mix lagrange.loop metrics` shows per account and day the busy
  share (busy turn-minutes over capacity turn-minutes) and the idle
  turn-minutes by cause.
- **A low share raises one item with its top cause
  (`coding-loop/FR-720`).** When an account's busy share stays under
  `utilization_floor` (default 0.6) for `utilization_minutes` (default
  30) while approved open tasks exist, the steward opens one orchestrator
  item per account, keyed `utilization:<account>`, naming the share, the
  top idle cause with its turn-minutes, and the change that holds the
  most idle turns under it. The item closes after 10 minutes at or over
  the floor.

## Non-Goals

- Refilling turns; `coding-loop/FR-563` refills a seat by policy.
- Per-seat figures; `coding-loop/FR-562` keeps them.
- Changing how turns are assigned to accounts (`coding-loop/FR-240`).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-719` and `coding-loop/FR-720` (added).

## Metric

- Busy share of turns over all accounts: 4 of 12 at 19:45 MSK on
  2026-11-21 (one sample). Target: at or over 0.6 while approved work is
  open; task 3.1 records a full day.
- Minutes per day under the floor with no open item: target 0.

## Impact

- `lagrange_loop`: `Lagrange.Loop.Steward` (the sample and the item),
  `Lagrange.Loop.Steward.Metrics` (the columns), `Lagrange.Loop.Accounts`
  (capacity per account), `Lagrange.Loop.Config`
  (`utilization_floor`, `utilization_minutes`).
