## Why

On 2026-11-22 a Mac `mix prepush` ran on the Mac at load 34 over a ceiling of 14 although the CI host 217 had free seats. Three defects on the way, observed on 217:

- **The seat report compiles.** `lagrange-lane-gate lagrange heavy seat` runs `mix gatehouse.heavy seat` in the first seat's clone (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:92-106`, installed as `/usr/local/bin/lagrange-lane-gate`). After a run left that clone's `_build` stale, the report recompiled about 10 packages and took more than 90 s. `Gatehouse.HeavyRun.Remote` gives up on a report after 20 s (`GATEHOUSE_SEAT_REPORT_MS`, `packages/gatehouse/lib/gatehouse/heavy_run/remote.ex:11`), so the router printed `loop@217.194.148.240 not answering (does not answer within 20 s) -> local`. Once the clone was warm, the same report answered in 5 s.
- **The recorded-pass directory had no stores.** `/srv/git/lagrange.passes` existed without `passes durations failed skipped steady steps`. The first remote run was refused with `mkdir: cannot create directory '/srv/git/lagrange.passes/passes': Permission denied`, from the seat's `mkdir -p` (`lagrange-lane-gate:704-711`). The axonn and reelsberry `.passes` have them.
- **A tie goes local.** `local mac 2266 s ... loop@217.194.148.240 2266 s + transport 0 s = 2266 s ... -> local`. `Gatehouse.HeavyRun.Route.decide/4` orders equal finish times by `where != :local` (`packages/gatehouse/lib/gatehouse/heavy_run/route.ex:57-59`). The operator's rule (2026-11-22) is that the checks agents run in loops, precommit and prepush, run on the CI host next to the sandboxes.

## What Changes

- **The seat report answers without a project compile** (`deployment/FR-567`). For `heavy seat` and `heavy seat --json`, the entry runs `elixir -pa <clone>/_build/test/lib/gatehouse/ebin -e ...` in the clone and prints `Gatehouse.HeavyRun.Seat.report/0` as `mix gatehouse.heavy seat` does (`packages/gatehouse/lib/mix/tasks/gatehouse.heavy.ex:100-115`). The report reads the queue and the load and changes nothing (`Seat.report/2` doc), so the beams the last run left answer it: about 1.5 s measured on the Mac, no `mix`, no dependency check. Without that ebin directory, or for `--install` and the other verbs, the entry keeps today's `mix` path.
- **The role creates the stores** (`deployment/FR-568`). Both tasks that create `<repo>.passes` (`roles/loop_host/tasks/lane_gate.yml:35-41` and `prepush.yml:37-43`) also create its six subdirectories with the same owner, group and mode.
- **A tie picks the remote seat** (`testing/FR-1516`). `Route.decide/4` orders equal finish times with the remote seat first, then the most free cores. With no known duration anywhere, the local seat still wins.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: the lane-gate entry answers a seat report from the built gatehouse beams; the converge creates the recorded-pass stores.
- `testing`: routing breaks a tie toward the remote seat.

## Impact

- `lagrange_host`: `roles/loop_host/files/lagrange-lane-gate` (the `heavy` branch), `roles/loop_host/tasks/lane_gate.yml`, `roles/loop_host/tasks/prepush.yml`, tests `loop_host_lane_gate_warm_test.exs` and `loop_host_prepush_test.exs`'s neighbours.
- `gatehouse`: `lib/gatehouse/heavy_run/route.ex` and its moduledoc, `test/gatehouse/heavy_route_test.exs` (the tie test asserts the opposite today, `:164`).
- The CI host converges once to take the script and the directories.

## Non-Goals

- **Precompiling in the role.** A converge compiles once per lock file (`deployment/FR-457`); the next run that moves the checkout leaves the build stale again. Design D1 rejects it.
- **Raising the 20 s report limit.** A router that waits longer holds every heavy run behind a slow seat.
- **Changing the local-seat fallbacks.** A seat that does not answer, or has no duration, routes as before.

## Evidence

- Observed 2026-11-22 on host 217: the 90 s report, the 20 s refusal line, the `.passes` mkdir refusal and the tie line quoted above.
- `elixir -pa _build/test/lib/gatehouse/ebin -e 'IO.puts(Gatehouse.HeavyRun.Seat.text(Gatehouse.HeavyRun.Seat.report()))'` in the main checkout of this repository on 2026-11-22 printed the report in 1.4 s with no compile.
- `packages/lagrange_host/test/loop_host_lane_gate_warm_test.exs:138` asserts today's `mix do deps.loadpaths --no-deps-check + gatehouse.heavy seat` path.

## Consumers

- The router in every Mac and lane session (`Gatehouse.HeavyRun.Remote.report/1`): its report arrives within its 20 s. Cost: one shell branch. Escape hatch: no built ebin, the `mix` path.
- Axonn and Reelsberry repositories on the same host: their `.passes` already have the stores, the converge changes nothing there.
