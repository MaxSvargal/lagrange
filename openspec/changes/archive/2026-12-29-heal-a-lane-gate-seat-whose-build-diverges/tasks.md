## 1. Seat log and suspect (target: a seat that disagrees on a tree is named in the run)

- [x] 1.1 Test first: in `packages/lagrange_host/test/loop_host_lane_gate_seat_health_test.exs` (`:local_play`, stub seats and a stub `mix` as `packages/lagrange_host/test/loop_host_lane_gate_test.exs` makes them) write `deployment/FR-2028/S1` to `S4`; then in `lagrange-lane-gate` append the seat log row at the entry's end and add the suspect check of design D1 and D2. Oracle: on the base S1 finds no seat log and S2, S3 find no suspect line; S4 passes on the base and must stay green. Verify: `nice -n 10 env ELIXIR_ERL_OPTIONS="+S 2" mix test packages/lagrange_host/test/loop_host_lane_gate_seat_health_test.exs --include local_play --max-cases 2` green.
  Fault-injection: `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate` -- compare the tree but not the seat in the suspect check, so a red of the same seat twice counts; `deployment/FR-2028/S4` sees a rerun.
  Caught-by: `packages/lagrange_host/test/loop_host_lane_gate_seat_health_test.exs` -- `deployment/FR-2028/S4`.
  Fault-injection: `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate` -- drop the dependency error pattern; `deployment/FR-2028/S3` sees no suspect line.
  Caught-by: `packages/lagrange_host/test/loop_host_lane_gate_seat_health_test.exs` -- `deployment/FR-2028/S3`.

## 2. Quarantine, heal, one rerun (target: no red seat stays in service past its run)

- [x] 2.1 Test first: `deployment/FR-1933/S1` to `S4` in the same file; then in `lagrange-lane-gate` keep the suspect seat's lock, remove its test builds and rerun once on another seat by design D3. Oracle: on the base S1 exits with seat 2's red and prints no seat line for a rerun; S2 finds `_build/test` kept. Verify: the same file green.
  Fault-injection: `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate` -- `rm -rf "$clone/_build"` in place of `_build/test`; `deployment/FR-1933/S2` sees `_build/dev` gone.
  Caught-by: `packages/lagrange_host/test/loop_host_lane_gate_seat_health_test.exs` -- `deployment/FR-1933/S2`.
  Fault-injection: `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate` -- release the suspect seat's lock before the heal; `deployment/FR-1933/S3` sees seat 2 taken.
  Caught-by: `packages/lagrange_host/test/loop_host_lane_gate_seat_health_test.exs` -- `deployment/FR-1933/S3`.
  Fault-injection: `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate` -- let a rerun be suspect too; `deployment/FR-1933/S4` sees a third run.
  Caught-by: `packages/lagrange_host/test/loop_host_lane_gate_seat_health_test.exs` -- `deployment/FR-1933/S4`.

## 3. Report (target: divergence events per week and minutes in service are read from one command)

- [x] 3.1 Test first: `deployment/FR-1934/S1` in the same file; then add the `seat-health` verb by design D4. Oracle: on the base the verb is refused with the usage line. Verify: the same file green.
  Fault-injection: `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate` -- count minutes to the next run of the seat in place of its heal row; `deployment/FR-1934/S1` reads a wrong minute count.
  Caught-by: `packages/lagrange_host/test/loop_host_lane_gate_seat_health_test.exs` -- `deployment/FR-1934/S1`.

## 4. Gates

- [x] 4.1 Run `mix openspec.check`, `mix gatehouse.openspec.ids`, `openspec validate heal-a-lane-gate-seat-whose-build-diverges --strict` and one 178 `lagrange-lane-gate lagrange precommit`. Verify that each exits 0. {no-behavior: gate runs} {tier: standard}
  Verified: `mix precommit` ran on 2026-12-29 on tree 7a2f90ce1de6, which holds this change: every step passed or warned but `rule_checks` (two rule lines of `main`, since marked) and `shellcheck` (its binary was not on the PATH), and both passed when run again on tree 035c6baae6d4. On that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions. The lane gate on the check host stopped at `readonly`, silent past 900 s, before its later steps: a full run there moved to task 49.1 of `verify-finished-changes-on-their-hosts`.
