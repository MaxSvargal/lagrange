## Why

A loop's task gate always runs on the loop host, however loaded it is.
`Lagrange.Loop.Gate.check/4`
(`packages/lagrange_loop/lib/lagrange/loop/gate.ex:105`) runs `mix
gatehouse.run GATE --base BASE --json` in the worktree there.
`Gatehouse.HeavyRun.Route.decide/4` and `Gatehouse.HeavyRun.Remote` pick and
reach a faster seat, but only the heavy queue calls them
(`packages/gatehouse/lib/gatehouse/heavy_run/queue.ex:996`): a prepush and
`mix gatehouse.heavy`. A precommit is a light run, so it never gets routed.
The only way a loop precommit leaves the host is `Gatehouse.Gates.Overload`
(`packages/gatehouse/lib/gatehouse/gates/overload.ex:257`), and that happens
after a red at a load over the ceiling, once the run has already spent its
time. The measurements are under `## Evidence`.

## Evidence

MEASURED 2026-11-21 20:10 MSK by the orchestrator:

- dev1 (130.17.17.61, 16 cores) was at load 47 to 63, over its ceiling of 24
  (1.5 per CPU).
- The loop placed the hold `load:/home/dev1/loops/_loop/turns  waiting: load
  47.9 over 32`. It started no new Claude turns, so 4 of 12 turns were busy
  and the dev1 and dev2 accounts sat idle.
- The load came from the loop's own per-task gates. Each one runs RESHER's
  `mix precommit`, about 5240 tests, on dev1.
- Gate log `dev1:~/loops/_loop/gates/0db9e9ea-precommit-2d8cd46.log`: the first
  run on 379867.fornex.cloud took 5556 s at load 40.29 over ceiling 24. The
  overload rerun (`Gatehouse.Gates.Overload`) then went to `check-178` and
  took another 7339 s.
- At the same time the check host 178.172.172.255 (32 cores, seat `check-178`
  in `dev1:/etc/lagrange/heavy-seats.exs` for `lagrange`, `resher` and
  `ash_sdui`) was at load about 14, under its ceiling of 48.

## What Changes

- **A loop task gate runs on the seat that finishes first
  (`coding-loop/FR-723`).** Before a `precommit` gate that has no
  `verify_host`, the check reads the seats (`Remote.seats/1`) and their
  reports and decides with `Route.decide/4` for the kind `mix precommit`.
  - The local report carries the loop's own measured precommit duration.
  - When the local seat is at or over its ceiling and no seat knows a
    duration, the check takes the remote seat under its ceiling with the most
    free cores.
  - A run sent to a remote seat goes through `mix gatehouse.remote precommit
    --seat NAME` in the worktree. That command bundles the tree as
    `Gatehouse.GateSlot.Offload` does. Its output and exit status are read the
    way a local run's are (`coding-loop/FR-003`, `coding-loop/FR-525`).
  - The gate log starts with the route line and names the seat.
  - A green run on the check's own tree records the tree's `precommit`
    verdict, naming the seat.
  - If the seat refuses the run, or loses the connection after it started,
    the check runs locally and the log keeps the reason.
  - With `GATEHOUSE_LOCAL_ONLY=1`, or with no seats, nothing changes.
- A local precommit records its seconds in the seat history as `mix
  precommit`, so the next decision has a duration.

## Capabilities

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-723`.

## Impact

- `packages/lagrange_loop`: `Lagrange.Loop.Gate` (a route step before the
  run, and the remote run through `mix gatehouse.remote`), plus a new
  `Lagrange.Loop.Gate.Route` that holds the decision inputs.
- No change to `packages/gatehouse`, to `lagrange-lane-gate` or to any host.
  The heavy queue keeps its own routing.
- A product's loop gets this once its pin of Lagrange includes this change
  (`lagrange_loop`) and `mix gatehouse.remote` (`testing/FR-1446`).

## Depends on

- `route-heavy-runs-to-the-seat-that-finishes-first`: the decision
  `testing/FR-1347` and the seat reports `deployment/FR-422` are reused as
  they stand.
- `run-loop-checks-on-a-check-host`: the host seats file `testing/FR-1437`
  names `check-178` for each product on dev1, and a seat with no duration
  takes the local one (`testing/FR-1438`).

## Consumers

- Lagrange: `packages/lagrange_loop/lib/lagrange/loop/gate.ex` runs every
  loop task gate on the loop host today, for RESHER's loop on dev1 too.
- Lagrange and ash_sdui: their loops on dev1 share the same host and the same
  check host seat.

Cost: one module in `lagrange_loop` and one branch in `Gate.check/4`.
Escape hatch: `GATEHOUSE_LOCAL_ONLY=1` in the loop's environment keeps every
gate local.

## Non-Goals

- Routing prepush or a step: those already go through `mix gatehouse.heavy`.
- Findings with file and line from a remote run. `lagrange-lane-gate` runs a
  plain `mix precommit`, so its findings come from the summary line and the
  printed step blocks (`coding-loop/FR-525`). A JSON remote run would need a
  `lagrange-lane-gate` change and a converge of every check host.
- Choosing a seat by anything but the route's expected finish, apart from
  the over-ceiling fallback above.
