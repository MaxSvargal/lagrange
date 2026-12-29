## 1. A lane's :local_play files are run or named (target: 0 unnamed unrun files)

- [ ] 1.1 Test first: `coding-loop/FR-1637/S1` and `S2` in `packages/gatehouse/test/gatehouse/lane_local_play_test.exs`, with a fixture repository whose diff adds a `:local_play` file and stub seats (one that runs a play, one that refuses). S1 and S2 are red on the base, whose affected step excludes the tag and names nothing. Then add the diff's `:local_play` files to the affected step and the capable-seat answer to the seat report (design D1, D2) and name the unrun files (D3). Verify on 178: `lagrange-lane-gate lagrange precommit-step:affected --commit=SHA` green. Oracle: a step that runs the file with the tag excluded fails S1; a step that counts an unrun file as passed fails S2. {tier: standard}
  Fault-injection: `packages/gatehouse/lib/gatehouse/tests/affected.ex` -- the `:local_play` files are dropped from the run; S1 finds no run.
  Caught-by: `packages/gatehouse/test/gatehouse/lane_local_play_test.exs` (`coding-loop/FR-1637/S1`).
  Fault-injection: `packages/gatehouse/lib/gatehouse/tests/affected.ex` -- an unrun file is counted as passed; S2 finds it in the passed list.
  Caught-by: `packages/gatehouse/test/gatehouse/lane_local_play_test.exs` (`coding-loop/FR-1637/S2`).
- [ ] 1.2 Run the unrun `:local_play` scenarios of landed lanes through the new route and tick them: `coding-loop/FR-771/S1` and `S2` in `packages/lagrange_host/test/loop_host_lane_gate_warm_test.exs` (task 2.1 of `stop-the-route-fallbacks-a-ready-seat-does-not-need`). Verify that the Result of the 178 step lists them as passed. Oracle: a Result that names them `local_play not run` leaves 2.1 unticked. {tier: standard}
  Fault-injection: `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate` -- the seat branch skips the move; `loop_host_lane_gate_warm_test.exs` fails.
  Caught-by: `packages/lagrange_host/test/loop_host_lane_gate_warm_test.exs:210` (`coding-loop/FR-771/S1`).

- [ ] 1.3 Test first: `deployment/FR-1621/S1` and `S2` in `packages/lagrange_host/test/loop_host_lane_gate_local_play_seat_test.exs` (`:local_play`; a fixture marker file under a scratch root and stub seats), red on the base, whose seat report says nothing about local plays. Then add the container seat and the `local_play:` field of the seat report (design D5). Verify on that seat: `deployment/FR-457/S1` of `packages/lagrange_host/test/loop_host_lane_gate_warm_test.exs` run as it is; on a red, the two-converge run with no copy between and the `stat` diff of design D5, written into this task's verify line. Oracle: a report that says `yes` for a seat with the marker fails S1. {tier: standard}
  Fault-injection: `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate` -- the marker test is skipped; S1 finds `local_play: yes` on the converged seat.
  Caught-by: `packages/lagrange_host/test/loop_host_lane_gate_local_play_seat_test.exs` (`deployment/FR-1621/S1`).
  Fault-injection: `packages/gatehouse/lib/gatehouse/tests/affected.ex` -- `:local_play` files go to any seat; S2 finds a run on the converged seat.
  Caught-by: `packages/lagrange_host/test/loop_host_lane_gate_local_play_seat_test.exs` (`deployment/FR-1621/S2`).

## 2. Gates

- [ ] 2.1 Run `mix openspec.check`, `mix gatehouse.openspec.ids`, `openspec validate run-the-local-play-tests-of-a-lane-diff-in-the-lane-gate --strict` and one 178 `lagrange-lane-gate lagrange precommit`. Verify that each exits 0. {no-behavior: gate runs} {tier: standard}

## 3. The whole tier each night (from run-the-local-play-tier-in-a-container-on-a-converged-host)

- [ ] 3.1 The nightly `mix test.tiers` of a converged loop host runs each `:local_play` lane in the container of 1.3 instead of dropping it, and reports a lane without a container engine as skipped with its reason, never as passed. Test first in `packages/lagrange_test_kit/test`, with a stub probe that holds the converged marker. {tokens: 20000} {tier: standard}
- [ ] 3.2 Bring main's own `:local_play` reds to zero or to quarantine rows with an owner and a date. Verify the next nightly run names no red outside those rows. {no-behavior: test repairs and rows} {tokens: 40000} {tier: standard}
