## Why

MEASURED 2026-11-14 on the owner's Mac. The local gate seat is one loopback
port. `Gatehouse.HeavyRun.hold/3` (`packages/gatehouse/lib/gatehouse/heavy_run.ex`)
is what `mix gatehouse.run`, `mix precommit`, `mix prepush` and the test lanes
call (`gates.ex:501`, `tests/lanes.ex:156`). Each waiter retries binding the
port on its own timer, so the waiter that retries first after a release wins,
not the one that came first.

- A waiter queued since 00:17 lost the seat to three runs that arrived after it.
- One local `mix precommit` waited about 2.5 hours for the single workstation
  seat while later runs passed it.
- The workstation ran at load 45 to 94 on 14 cores through the day, so a
  waiter's one-second retry slips by seconds and the order is a lottery.

The approved change `queue-heavy-runs-and-wait-on-them-by-id`
(`testing/FR-1239` to `FR-1241`) puts a first-come queue in front of the seats,
but its door is `mix gatehouse.heavy enqueue` and `mix gatehouse.heavy -- CMD`.
The gates above still call `hold/3` directly, so they never enter that queue.

## What Changes

- **Gates take a ticket** (`testing/FR-1277`). `hold/3` takes a ticket in the
  heavy-run queue and binds a seat only when its ticket is the oldest
  admissible one. A gate run that waits is therefore served in arrival order,
  and a waiter whose holder died keeps its place: the next seat goes to the
  oldest ticket, not to the fastest retry.
- **A dead waiter leaves the queue** (`testing/FR-1277`). A ticket whose
  process is gone is dropped by the next admitter, so it does not block those
  behind it.

## Non-Goals

- The queue itself, `enqueue`, `wait` and `status`: `queue-heavy-runs-and-wait-on-them-by-id`.
- The wait line naming a stale holder, holder liveness and one run per
  worktree: draft `keep-the-gate-seat-honest` (branch `lane/seat-liveness`,
  `testing/FR-935/S21` to `S24`). The measured point "the waits line names the
  first holder even after it died" (2026-11-14) is evidence for that draft and
  is not duplicated here; this change composes with it (a waiter reprints the
  holder of the oldest running ticket).
- The number of seats and their sizing.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: adds `testing/FR-1277`.

## Consumers

- Lagrange: `Gatehouse.HeavyRun.hold/3` callers (`Gatehouse.Gates`, `Gatehouse.Tests.Lanes`).
- Axonn, Reelsberry, RESHER: no edit; their gate runs wait in order.

Cost: none for a consumer.
Escape hatch: none needed; an unwritable queue path falls back to the port retry.

## Impact

`packages/gatehouse`: `Gatehouse.HeavyRun.hold/3` and `Gatehouse.HeavyRun.Queue`.
Depends on the queue of `queue-heavy-runs-and-wait-on-them-by-id`, which is
approved and in `main`.

## Metric

Waiters served out of arrival order, from the `wait` events of
`mix gatehouse.events`: target 0 per week, from at least 3 on 2026-11-14.
