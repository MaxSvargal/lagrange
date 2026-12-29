## Context

`Lagrange.Loop.Seat.settings/2` gives `lanes: nil` when neither the host profile nor `loop:` sets `lanes`; then
`Seat.next/4` gives no target and the watch skips the tick record, the refill and both seat items. The watch already
computes the run limit it obeys (`Lagrange.Loop.Limits.limit/1`, the set limit, else the cores and the run slice's
memory) before it reads the seat.

## Decisions

- **D1. The run limit is the fallback.** The watch never runs more than its limit, so the limit is the seat's slot
  count on a host that names none. *Alternative:* the `loop_host` role writes `lanes` into every profile it renders,
  from the row or from a role default. Rejected: the role would repeat the limit's arithmetic in Jinja, and a host
  without the role (a workstation, a fresh server) would stay silent. Setting `lanes` in 178's row stays possible and
  wins over the fallback.
- **D2. No narrowing on the fallback.** `lanes_min` equals the limit; the load bound still holds new turns through
  `Lagrange.Loop.LoadAdmission`.
- **D3. The source is recorded.** The tick record's `lanes_from` (`profile`, `loop` or `limit`) lets `metrics` and a
  reader of the store tell a configured seat from a counted one.

## Evidence

MEASURED 2026-12-11 by the orchestrator on 178: 0 `seat_tick` events in `lagrange_loop_gate.events`, 2026-11-13 to
2026-12-10. MEASURED 2026-12-11 by lane lgseat-1211 at `6ca1cba48e`: `packages/lagrange_loop/lib/lagrange/loop/seat.ex:49-50` and `packages/lagrange_loop/lib/lagrange/loop/watch.ex:411` as quoted in
the proposal.

## Forward review

### Related changes

- Builds on `keep-each-seat-full-of-coding-sessions` (`coding-loop/FR-561` to `FR-564`); unblocks the measurement of
  `alert-a-seat-under-ninety-percent-busy` (its SCR-001).
- Related, unchanged: `size-the-warm-slot-pool-from-the-host` (the pool reads the profile's `slots` or `lanes`, not
  the seat settings).

### Options

Two-way door: dropping the fallback returns the watch of today.

### Load and time budget

One tick record per watch tick on hosts that recorded none; the limit is already computed.

### Complexity

O(1) per tick.

### Resource bounds

One tick row per tick and seat, as on hosts with `lanes`.

### Recursion and re-entry

n/a.

### Failure and degraded mode

The limit is a positive integer by its spec; the fallback never gives `nil` while the watch runs.

### Security and tenancy

n/a.

### Public interface

The tick record gains `lanes_from`.

### Observability

`metrics` shows the share for such a host; `lanes_from` names the source.

### Second and third step

`status` prints the seat's lanes beside their source.
