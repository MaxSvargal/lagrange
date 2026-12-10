## Why

The orchestrator, 2026-12-11 (MEASURED 2026-12-11 on 178, store `lagrange_loop_gate`): the table `events` holds no
`seat_tick` event from 2026-11-13 to 2026-12-10, beside `gate_run` and `turn_waiting` events of the same days. The
watch records a tick only when the seat has lanes
(`packages/lagrange_loop/lib/lagrange/loop/watch.ex:411`, `if seat.lanes`), and `Lagrange.Loop.Seat.settings/2` takes
them from the host profile or from `loop: [lanes:]` only (`packages/lagrange_loop/lib/lagrange/loop/seat.ex:49-50`).
Neither is set for the loops on 178: neither the RESHER nor the Lagrange `.gatehouse.exs` sets `loop: [lanes:]`, and
the host profile 178's `loop_host` role writes holds `lanes` only when the inventory row sets it
(`packages/lagrange_host/priv/ansible/roles/loop_host/templates/host_profile.exs.j2:7-11`), which 178's row does not.

So on the main loop host the coding share and idle causes (`coding-loop/FR-562`), the refill (`coding-loop/FR-563`)
and both seat items (`coding-loop/FR-564`, `coding-loop/FR-2132`) never fire, silently, and the measurement task 2.1 of
`alert-a-seat-under-ninety-percent-busy` has no data.

The gap: `keep-each-seat-full-of-coding-sessions` assumes every seat has `lanes` (its proposal: "the server's sets
`lanes` to its slots"; its design, Migration Plan: "the server keeps `lanes`"), and no requirement says what a host
without `lanes` records. `coding-loop/FR-140/S2` makes a host with no profile run on defaults, and the default of
`lanes` is none.

## What Changes

- **A host with no `lanes` counts its seat at the run limit (`coding-loop/FR-2257`).** When neither the profile nor
  `loop:` sets `lanes`, the seat's lanes and `lanes_min` are the run limit the watch obeys at that tick
  (`Lagrange.Loop.Limits.limit/1`), and each tick record names where its lanes came from.

## Non-Goals

- A new default for the profile's `lanes` key or a value in 178's inventory row: the row may still set `lanes`, and
  then the profile value wins.
- Narrowing under load on such a host: `lanes_min` equals the limit, so the target never steps down
  (`coding-loop/FR-561` keeps its meaning where `lanes_min` is set).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-2257` (added).

## Metric

- `seat_tick` rows per hour in 178's loop store: 0 from 2026-11-13 to 2026-12-10. Target: one per watch tick and seat.

## Impact

- `packages/lagrange_loop/lib/lagrange/loop/seat.ex` (`settings`), `watch.ex` (passes the limit).
