## Why

A loop task gate or staging prepush that the check host refuses runs on the
loop host instead (`coding-loop/FR-723/S3`, `coding-loop/FR-729/S2`). The
route (`on_seat/5`, `packages/lagrange_loop/lib/lagrange/loop/gate.ex:253-267`)
never asks whether the loop host can take it. The two hosts are not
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

MEASURED 2026-11-22 18:50 MSK, after the check host's floor was lowered to 10
(check-host-178 `346c278`, converged), read only on `dev1` (130.17.17.61,
load 66 to 106 on 16 cores) and the check host (load 2 to 5 on 32):
- Of the last 400 precommit logs in `/home/dev1/loops/_loop/gates`, 43 end
  `route: check-178 refused the run (exit 1); running here`. Every one says
  exit 1. Up to 17:00 their first line is the lane gate's exit-75 refusal
  ("below the floor of 19", "all 8 lane-gate seats of lagrange are busy"),
  but `mix gatehouse.remote` exits 1 for every refusal
  (`packages/gatehouse/lib/mix/tasks/gatehouse.remote.ex:47-49`). The
  "exit 75 with no seat line" FR-1503 keys on never reaches the check.
- The two since the converge never reached the check host. In
  `327036e3-precommit-0eade5e.log` line 163 is
  `could not touch ".../worktrees/lagrange/327036e3/_build/test/lib/ecto/ebin": not owner`
  from `Mix.Tasks.Compile.App` on a path of `dev1`'s worktree, and
  `1da55353-precommit-e3e882a.log` line 605 is a `File.CopyError` in
  `deps/phoenix`. `on_seat/5` (`packages/lagrange_loop/lib/lagrange/loop/gate.ex:253-267`)
  starts `mix gatehouse.remote` in the worktree with `MIX_ENV=test`, so Mix
  compiles the deps and the project here before the task runs; the compile
  failed, no `lane-gate: seat` line came back, and line 227 reported it as
  `refused the run (exit 1)`. The compile's cause, files a pool user left in
  the worktree, is `coding-loop/FR-514`.
- Since the converge, the routed precommits that compiled did start on the
  check host (`498d5124-precommit-dc6d578.log`, `fd4a08a9-precommit-ac76f51.log`:
  `lane-gate: seat N of resher runs`).

## What Changes

- **`coding-loop/FR-1503`: a refused remote gate does not fall back to a
  busier host.** After a remote seat refuses a run (exit 75 with no seat
  line), the check SHALL compare the five-minute load per core of the
  local seat and the refusing seat, each from its seat report (`load`
  over `cpus`). When the local figure is above the seat's, the check waits
  and asks the seat again, instead of running locally, up to a bound
  (`route_wait`, default 900 s). It then runs locally with the wait in the
  log. When the local figure is at or under the seat's, it falls back at
  once as today.
- **`coding-loop/FR-1503`: a refusal is one the seat said.** `mix
  gatehouse.remote` exits with the seat's own status on a refusal (75 for a
  busy seat), not 1. A remote command that ends with no `gatehouse.remote:`
  line from the seat failed here before it sent anything: the log says
  `route: SEAT not sent: mix gatehouse.remote failed here (exit N); running here`,
  never `refused`, and the check does not wait for the seat.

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

- `coding-loop`: FR-1503 is added.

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
- `packages/gatehouse/lib/mix/tasks/gatehouse.remote.ex` (the seat's exit status
  passed through) and its test `test/mix/tasks/gatehouse_remote_test.exs`.
- Tests: `packages/lagrange_loop/test/lagrange/loop/gate_route_wait_test.exs`
  (new); `gate_route_test.exs` S3 stays green; its FR-729 refused test now
  expects `(exit 75)`.
- No role, resource, migration change.

## Metric

- Runs that fell back to a local seat whose load per core was over the
  refusing seat's: baseline every fallback in the 2026-11-22 window; target
  0 within `route_wait`.
