## 1. A base red is merged and rerun

- [ ] 1.1 Test first: `coding-loop/FR-1608/S1` and `S2` in `packages/lagrange_loop/test/lagrange/loop/gate_base_red_rerun_test.exs`, with a gate fixture that prints the base-branch text. Then read the text in `Lagrange.Loop.Gate` and rerun once after the base merge in the runner (`packages/lagrange_loop/lib/lagrange/loop/gate.ex`, `runner.ex`). Verify: `cd packages/lagrange_loop && nice -n 10 env ELIXIR_ERL_OPTIONS="+S 2" mix test test/lagrange/loop/gate_base_red_rerun_test.exs --max-cases 2` green. Oracle: the gate fixture is called exactly twice in S1 and S2. {tier: standard}
  Fault-injection: `packages/lagrange_loop/lib/lagrange/loop/runner.ex` -- park at the first red as the base does; S1 sees an ask.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/gate_base_red_rerun_test.exs` (`coding-loop/FR-1608/S1`).
  Fault-injection: `packages/lagrange_loop/lib/lagrange/loop/runner.ex` -- rerun without a limit; S2 sees a third call.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/gate_base_red_rerun_test.exs` (`coding-loop/FR-1608/S2`).

## 2. A connection red is rerun after a wait

- [ ] 2.1 Test first: `coding-loop/FR-1609/S1` in the same file. Then match the connection text in `Lagrange.Loop.Gate` and wait and rerun in the runner. Verify: the same `mix test` command green. {tier: standard}
  Fault-injection: `packages/lagrange_loop/lib/lagrange/loop/gate.ex` -- stop matching the connection text; S1 parks.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/gate_base_red_rerun_test.exs` (`coding-loop/FR-1609/S1`).

## 3. Gates

- [ ] 3.1 Run `mix openspec.check`, `mix gatehouse.openspec.ids`, `openspec validate rerun-a-loop-gate-red-that-belongs-to-the-base-or-the-database --strict` and one 178 `lagrange-lane-gate lagrange precommit`. Verify that each exits 0. {no-behavior: gate runs} {tier: standard}
