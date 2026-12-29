# Tasks

Owner order 2026-12-18 (lane lgoverflow-1218): more product turns on 178 by moving check load off it; see proposal.md for the measurements.

## 1. A fallback seat (`testing/FR-9184`)

- [x] 1.1 A fleet check row's `fallback: true` puts it last among a loop host's check hosts and seats and marks its seats-file entry; `Gatehouse.HeavyRun.Route.decide/4` takes a fallback seat only when no other seat has room; a claim on it carries `--fallback`; `Lagrange.Loop.Gate` sends a refused gate once to the fallback seat before it runs here; the role's `heavy-seats.exs.j2` writes the flag. Verify `testing/FR-9184/S1` to `S4`: `lagrange-lane-run lagrange files:packages/gatehouse/test/gatehouse/heavy_route_fallback_test.exs,packages/lagrange_host/test/host_fleet_derive_test.exs` green. {tier: standard}
  Fault-injection: packages/gatehouse/lib/gatehouse/heavy_run/route.ex:50 -- the base rule, the seat with room and the most free cores whatever its kind
  Caught-by: packages/gatehouse/test/gatehouse/heavy_route_fallback_test.exs:28 -- a primary with room keeps the run although the fallback has more free cores
  Fault-injection: packages/lagrange_host/lib/lagrange_host/fleet.ex:344 -- the base derivation, no order and no flag for a fallback row
  Caught-by: packages/lagrange_host/test/host_fleet_derive_test.exs -- a fallback check row comes last among the seats and is marked

## 2. Only local runs count (`coding-loop/FR-10185`)

- [x] 2.1 The runner records phase `remote` while its gate runs on a remote seat (`:placed` of `Lagrange.Loop.Gate.check/4`); `Lagrange.Loop.Limits.remote_units/1` counts them in the database; the watch leaves them out of the turn limit and the memory bound and names them in the wait line. Verify `coding-loop/FR-10185/S1` and `coding-loop/FR-724/S1` to `S4`: `lagrange-lane-run lagrange files:packages/lagrange_loop/test/lagrange/loop/phase_room_test.exs` green. {tier: standard}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/watch.ex:906 -- the base room, every unit counted against the limit and the memory bound and no `remote` phase
  Caught-by: packages/lagrange_loop/test/lagrange/loop/phase_room_test.exs:61 -- a gate on a remote seat frees its turn and memory share

## 3. Product first (`coding-loop/FR-10186`)

- [x] 3.1 The watch reads each change's `level` and orders a `product` change before any other of its priority. Verify `coding-loop/FR-10186/S1` and `coding-loop/FR-492/S1` to `S4`: `lagrange-lane-run lagrange files:packages/lagrange_loop/test/lagrange/loop/watch_rank_test.exs` green. {tier: standard}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/watch.ex:1077 -- the base order, no level in the key
  Caught-by: packages/lagrange_loop/test/lagrange/loop/watch_rank_test.exs:96 -- a product change starts before a tooling change of its priority at the limit

## 4. Gates and the hosts

- [x] 4.1 Run `mix openspec.check` and the lane's precommit on a gate seat. Verify each exits 0. {no-behavior: gate runs} {tier: gate}
  Verified: the commit gate (`mix precommit`) was green on 2026-12-29 on tree d71db2f435ec, which holds this change; on that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions.
- [x] 4.2 {needs: person} After landing, the orchestrator adds 130's check row with `fallback: true` to the estate's fleet file, names it in 178's `checks`, and converges 178 and 130 (`lagrange_loop_fallback_cpu_max_pct` 85 and `lagrange_loop_mix_cpu_ceil_pct` 80 are the role's defaults). {no-behavior: a converge} {tier: mechanical} {no-behavior: moved to verify-finished-changes-on-their-hosts}
