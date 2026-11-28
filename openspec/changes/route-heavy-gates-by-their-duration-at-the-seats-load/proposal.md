## Why

A heavy gate goes to the seat with the lowest expected finish time
(`packages/gatehouse/lib/gatehouse/heavy_run/route.ex:1-14`,
`testing/FR-1347`). The run's own part of that time is the seat's duration
for the kind: the median of its last five green runs
(`packages/gatehouse/lib/gatehouse/heavy_run/seat.ex:255-273`). Each run's
row already carries the highest load it saw
(`packages/gatehouse/lib/gatehouse/heavy_run/seat.ex:196-205`), but the
median ignores it, so a seat that ran its last five gates at load 10 promises
those times at load 50. And the queue admits another heavy run whenever a
seat is free and the load is under the ceiling
(`packages/gatehouse/lib/gatehouse/heavy_run/queue.ex:741-770`), whatever
that run does to the lanes already running.

MEASURED 2026-11-23, the same RESHER tree's prepush test lanes summed 8767 s
on 178 (lanes 933 to 1367 s, five-minute load 34 to 53, 3 heavy seats per
repository, about 70 minutes with the alone reruns) and 669 s on the
workstation seat (lanes 56 to 112 s, about 6.5 minutes). Per lane, 178 was
about 13 times slower, and its tests failed under load and passed alone
(19 failures). Each extra heavy seat on 178 made every lane slower; the third
one made the whole gate slower than running them in turn. design.md,
`## Evidence`, has the figures.

## What Changes

- **`testing/FR-1529`: a seat's duration is read at its current load.** The
  duration a seat reports for a kind is the median of its last green runs
  whose load per CPU lay in the same band as the seat's load now (bands under
  0.5, 0.5 to 1, 1 to 1.5, 1.5 and over). With fewer than three runs in that
  band it is the median of all its green runs scaled by the load factor of
  `testing/FR-1361` (now over theirs). The report and the route line name the
  band and the sample count, so the route sends the run to the seat whose
  recorded time at its load is lowest.
- **`testing/FR-1530`: a seat stops admitting more heavy runs when its lanes
  slow past a bound.** Each run's row records its median test lane time and
  how many heavy runs the seat held when it started. The queue does not admit
  a third or later concurrent heavy run while the median lane time of the
  seat's last runs at that concurrency is over `heavy: [lane_slowdown_max:]`
  (default 3) times the seat's median lane time of runs started alone. The
  ticket's waiting text names both figures.

## Non-Goals

- Load per core after a refusal: approved
  `compare-both-seats-load-per-core-before-a-refused-gate-falls-back`
  (`coding-loop/FR-1503`, branch `draft/route-178-1122`).
- One seat count for every ticket: approved
  `admit-every-heavy-ticket-on-the-recorded-seat-count`
  (`testing/FR-1526`, same branch). FR-1530 works within that count.
- A seat's own estimate for `mix precommit` and ties against a borrowed
  figure: approved `stop-the-route-fallbacks-a-ready-seat-does-not-need`
  (`coding-loop/FR-772`, branch `draft/perf-platform-1123`).
- The test duration store's load factor: approved
  `record-test-durations-with-the-host-load` (`testing/FR-1361`, same
  branch), whose Non-Goals leave the heavy-run history to a later change.
  This is that change.
- An attached heavy gate refused at the door for load:
  `let-an-attached-heavy-gate-wait-in-the-heavy-queue` (draft, this branch).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: `testing/FR-1529` and `testing/FR-1530` (added). They extend
  `testing/FR-1347` and `testing/FR-1348` without modifying them.

## Impact

- `packages/gatehouse/lib/gatehouse/heavy_run/seat.ex` (row fields,
  `duration/3` with a load), `route.ex` (route line),
  `queue.ex` (`admit_local/3`).
- `packages/gatehouse/test/gatehouse/heavy_seat_load_band_test.exs` and
  `heavy_queue_lane_bound_test.exs` (new).

## Consumers

- Lagrange and RESHER gates routed between the workstation, the loop host
  and 178. Cost: none. Escape hatch: `heavy: [load_bands: false]` and
  `heavy: [lane_slowdown_max: 0]`.

## Metric

| Item | Baseline | Target |
|---|---|---|
| RESHER prepush test lane sum on 178 | 8767 s at load 34 to 53, 3 seats (MEASURED 2026-11-23) | under 3 times the alone sum |
| Heavy gates routed to the slower seat by a load-blind median | not counted | 0, named on the route line |
