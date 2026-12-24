## 1. The seat report leaves seat 1 to the runs (target: 0 refusals naming the seat report)

- [ ] 1.1 First count, in the loop host's gate logs, the precommit refusals that name seat 1's holder as the seat report (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:225-243`); with none, drop `coding-loop/FR-1634` from the proposal, spec, contract and this task instead. Then write `coding-loop/FR-1634/S1` first in `packages/lagrange_host/test/loop_host_lane_gate_seat_move_test.exs` (`:local_play`, stub mix and a two-seat fixture as in `loop_host_lane_gate_warm_test.exs`), red on the base, which takes seat 1's lock whatever the other seats hold. Then guard the move with the free-seat test (design D1). Verify S1 on a host that runs `:local_play` (see the draft `run-the-local-play-tests-of-a-lane-diff-in-the-lane-gate`). Oracle: a script that moves with seat 2 held fails S1. {tier: standard}
  Fault-injection: `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate` -- the free-seat test always succeeds; S1 finds seat 1's lock taken.
  Caught-by: `packages/lagrange_host/test/loop_host_lane_gate_seat_move_test.exs` (`coding-loop/FR-1634/S1`).

## 2. A borrowed tie is capped and counted (target: no run over 60 s of dropped transport)

- [ ] 2.1 First count, in the loop host's gate logs, the routed runs whose remote figure was borrowed and whose wall exceeded the local estimate; with none, drop `coding-loop/FR-1635`. Then write `coding-loop/FR-1635/S1` and `S2` first in `packages/gatehouse/test/gatehouse/heavy_route_test.exs`, red on the base, which drops the whole transport and prints no wall. Then cap the drop and print the wall (design D2). Verify on 178: `lagrange-lane-gate lagrange precommit-step:affected --commit=SHA` green. Oracle: a route that drops 300 s fails S1. {tier: standard}
  Fault-injection: `packages/gatehouse/lib/gatehouse/heavy_run/route.ex` -- the cap is removed; S1 sends the run to the slower seat.
  Caught-by: `packages/gatehouse/test/gatehouse/heavy_route_test.exs` (`coding-loop/FR-1635/S1`).
  Fault-injection: `packages/gatehouse/lib/gatehouse/heavy_run/route.ex` -- the end line omits the wall; S2 finds no 900 s.
  Caught-by: `packages/gatehouse/test/gatehouse/heavy_route_test.exs` (`coding-loop/FR-1635/S2`).

## 3. An alias of this host is the local seat (target: 0 alias self-asks)

- [ ] 3.1 First find a hand-back row by an alias in any host's `.gatehouse.exs` or settings; with none a row by alias is only a possible case, and the task still builds the rule, as it is cheap. Write `coding-loop/FR-1636/S1` first in `packages/gatehouse/test/gatehouse/heavy_host_seats_test.exs` with a stub `ssh` on the path that prints a `hostname` line for `-G`. S1 is red on the base, which keeps the alias row. Then read the alias in `Remote.seats/2` (design D3). Verify as in 2.1. Oracle: a seat list that holds the alias row fails S1. {tier: standard}
  Fault-injection: `packages/gatehouse/lib/gatehouse/heavy_run/remote.ex` -- the alias read is skipped; S1 keeps the row.
  Caught-by: `packages/gatehouse/test/gatehouse/heavy_host_seats_test.exs` (`coding-loop/FR-1636/S1`).

## 4. Gates

- [ ] 4.1 Run `mix openspec.check`, `mix gatehouse.openspec.ids`, `openspec validate settle-the-lane-gate-route-follow-ups --strict` and one 178 `lagrange-lane-gate lagrange precommit`. Verify that each exits 0. {no-behavior: gate runs} {tier: standard}
