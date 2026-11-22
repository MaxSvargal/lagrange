## Why

A loop task gate or staging prepush that the check host refuses runs on the
loop host instead (`coding-loop/FR-723/S3`, `coding-loop/FR-729/S2`). The
route never asks whether the loop host can take it. The two hosts are not
the same size: the check host has 32 vCPUs of which about half do work under
load, and the loop host has 16.

The refusal itself is the second half of a defect found 2026-11-22. The check
host's inventory set `lagrange_loop_lane_gate_floor: 19` idle cores of 32 to
stand in for the stolen CPU. At load 13 to 22 the lane gate read 18 idle
cores, refused with exit 75 ("18 idle cores of 32, below the floor of 19"),
and the run fell back to `dev1`, which was far busier. The floor half (the
check host's cores counted net of steal) is the draft
`count-a-hosts-effective-cores-in-its-load-rules`; this change is the route
half it does not cover.

## Evidence

MEASURED 2026-11-22 (figures from the operator's brief; the route log
`route-land.log` is not on this host):
- check host: load 13 to 22 on 32 vCPUs, refused with exit 75 at "18 idle
  cores of 32, below the floor of 19". With about 14 effective cores that
  load is 0.9 to 1.6 per effective core.
- `dev1`, the fallback, at 14:00Z: load 88 to 116 on 16 cores, 5.5 to 7.3 per
  core, which is 4 to 6 times the check host's.
- Runs that fell back there waited behind that load while the check host was
  under its own ceiling.

## What Changes

- **`coding-loop/FR-755`: a refused remote gate does not fall back to a
  busier host.** After a remote seat refuses a run (exit 75 with no seat
  line), the check SHALL compare the five-minute load per core of the
  local seat and the refusing seat, each from its seat report (`load`
  over `cpus`). When the local figure is above the seat's, the check waits
  and asks the seat again, instead of running locally, up to a bound
  (`route_wait`, default 900 s). It then runs locally with the wait in the
  log. When the local figure is at or under the seat's, it falls back at
  once as today.

## Non-Goals

- Counting steal. A seat's `cpus` is `GATEHOUSE_SEAT_CPUS` when the host sets
  it, which `count-a-hosts-effective-cores-in-its-load-rules` renders from
  the host's effective cores. Without that draft the comparison uses the
  vCPUs and the check host looks lighter than it is; the comparison is still
  correct for the 4 to 6 times gap measured.
- The lane gate's floor, its refusal lines and its steal sample: that draft.
- Changing the route's choice of the first seat (`testing/FR-1347`).
- Scheduler sizing of a heavy run, in
  `bound-a-heavy-runs-schedulers-by-its-budget`: it sizes `+S` and test
  lanes inside a run and says nothing of where a refused run goes.
- Verdict reuse across hosts, in `schedule-gate-work-by-measured-cost`
  (`testing/FR-1218`): it keeps a tree from being proved twice and does not
  read load.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: FR-755 is added.

## Consumers

- `Lagrange.Loop.Gate` (`packages/lagrange_loop/lib/lagrange/loop/gate.ex`,
  the `{:refused, said, reason}` path) for a task gate.
- `Lagrange.Loop.Staging` (`packages/lagrange_loop/lib/lagrange/loop/staging.ex`,
  `coding-loop/FR-729`) for a staging prepush.
  Cost: a refused run can wait up to `route_wait` before it runs locally.
  Escape hatch: `route_wait: 0` in the host profile keeps today's immediate
  fallback, and `GATEHOUSE_LOCAL_ONLY=1` never asks a seat.

## Impact

- `packages/lagrange_loop/lib/lagrange/loop/gate/route.ex` (the comparison),
  `gate.ex` and `staging.ex` (the wait before the local run),
  `packages/lagrange_loop/lib/lagrange/loop/host_profile.ex` (the key
  `route_wait`).
- Tests: `packages/lagrange_loop/test/lagrange/loop/gate_route_wait_test.exs`
  (new); `gate_route_test.exs` S3 and the FR-729 refused test stay green.
- No role, resource, migration change.

## Metric

- Runs that fell back to a local seat whose load per core was over the
  refusing seat's: baseline every fallback in the 2026-11-22 window; target
  0 within `route_wait`.
