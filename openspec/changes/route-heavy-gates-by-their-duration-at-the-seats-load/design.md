## Context

The route of `testing/FR-1347` already compares seats by expected finish
time, and the queue already holds heavy runs to a seat count and a load
ceiling (`testing/FR-1348`, `testing/FR-1526`). Two figures are missing: a
duration read at the seat's load, and a measure of what one more concurrent
run does to the lanes already running. Both can be read from the seat
history, which already stores `load_max` per run
(`packages/gatehouse/lib/gatehouse/heavy_run/seat.ex:196-205`).

## Evidence

MEASURED 2026-11-23 on 178 (`gate@178.172.172.255`, 32 vCPU), the RESHER
tree of `land/person-1123a` as an attached lane-gate prepush, log
`~/orch/prepush-person-1123a3.log` on 130.17.17.61:
- lines 700 to 715: lanes `test-1of8` to `test-8of8` took 933 to 1367 s;
  line 716: `lane test: 8 partitions, 5257 tests, 19 failures, 0 stopped, sum
  8767 s, slowest test-4of8 1367 s, fastest test-5of8 933 s`;
- lines 689 to 693: `held by load 49.09 over ceiling 48` to `load 52.57`
  while the lanes ran;
- lines 717 to 744: every failed test `passes alone 3 times, failed under
  load`.

MEASURED 2026-11-23 by the orchestrator (its log is not on this host): the
same tree's prepush test lanes on the workstation seat took 56 to 112 s, sum
669 s, about 6.5 minutes wall; the 178 run took about 70 minutes with the
alone reruns, at five-minute load 34 to 53 with 3 heavy seats per repository.

An earlier 178 run of the same branch (tree `4975e077`, same 8 partitions
and 5257 tests), `~/orch/prepush-person-1123a2.log` line 813: `sum 6950 s,
slowest test-4of8 994 s, fastest test-8of8 776 s`, 17 failures. The load
beside it was not recorded, which is the gap FR-1530 closes.

## Goals / Non-Goals

Goals: route by the time a seat takes at its load now, and stop the queue
from adding a run that slows every running lane past a bound. Non-goals in
the proposal.

## Decisions

### D1. Bands of load per CPU, with a scaled fallback (`testing/FR-1529`)

Four bands keep enough samples per band at five rows each; the fallback
uses the factor of `testing/FR-1361`, so the two stores scale the same way.
Alternative: always scale by the factor (rejected: the 178 lanes were about 13
times slower than the workstation's at a load factor of 1.1 to 1.7, far more
than load over CPUs predicts, so a measured band beats a linear model when
it exists).

### D2. Record the lane median and the concurrency (`testing/FR-1530`)

`Queue` already records each run's row at its end (`lagrange@a7591eb54:packages/gatehouse/lib/gatehouse/heavy_run/queue.ex:1048`). The
runner counts the seats held at admission, and the run's lane lines are
read from its log at the end. Two fields are added to the TSV row; old rows
without them count as unknown.

### D3. Bound the third run, not the second (`testing/FR-1530`)

The first two runs keep today's admission, so a seat with two seats never
changes. The bound compares a seat with itself (alone versus at N), so CPU
speed between hosts does not matter. Alternative: an absolute lane time
(rejected: it differs per product and per tree size).

## Risks / Trade-offs

- A seat with no alone rows is never bounded. 178 runs alone at night, so
  rows come within a day.
- Fewer runs at once on 178 means more queue wait there; the route of
  FR-1529 then sends the next run to the faster seat.

## Forward review

### Related changes
- Approved `record-test-durations-with-the-host-load` (`testing/FR-1361`):
  its factor is reused (depends_on).
- Approved `stop-the-route-fallbacks-a-ready-seat-does-not-need`
  (`coding-loop/FR-772`): a seat answers its own estimate; FR-1529 makes that
  estimate load-aware.
- Approved `compare-both-seats-load-per-core-before-a-refused-gate-falls-back`
  (`coding-loop/FR-1503`) and `admit-every-heavy-ticket-on-the-recorded-seat-count`
  (`testing/FR-1526`).

### Options
Bands with scaling (chosen); linear scaling only (rejected, D1); a fixed
lower seat count on 178 (rejected: it is right only at today's load).

### Load and time budget
One history read per report, as today.

### Complexity
About 80 lines in Gatehouse.

### Resource bounds
History rows stay capped at 200 per kind.

### Recursion and re-entry
None.

### Failure and degraded mode
Missing fields fall back to today's median and admission.

### Security and tenancy
None.

### Public interface
Two report fields, a route line format, two settings.

### Observability
The route line names band and samples; the ticket names the lane bound.

### Second and third step
Feed the same bands to the loop's route of `coding-loop/FR-723`.
