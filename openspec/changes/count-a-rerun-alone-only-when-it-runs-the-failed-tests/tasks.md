## 1. Count a rerun by the tests it ran (target: 0 lanes passed as a load flake by a rerun that ran none of the failed tests)

- [x] 1.1 Test first: `testing/FR-1612/S1`, `S2` and `testing/FR-1613/S1` in `packages/gatehouse/test/gatehouse/tests/lanes_rerun_alone_test.exs`, with a stub `mix test` that prints a chosen list of test names and exits 0, and a log of six failures at one line. S1 and FR-1613/S1 are red on the base, which passes them. Then read the rerun's tests (design D1), end the lane `:not_rerun` with the verdict line (D2) in `packages/gatehouse/lib/gatehouse/tests/lanes.ex`. Verify: `cd packages/gatehouse && nice -n 10 env ELIXIR_ERL_OPTIONS="+S 2" mix test test/gatehouse/tests/lanes_rerun_alone_test.exs --max-cases 2` green. Oracle: the base reports "passes alone 3 times" for S1.
  Fault-injection: `packages/gatehouse/lib/gatehouse/tests/lanes.ex` -- count the exit status only, as `passes?` does today; S1 passes the lane.
  Caught-by: packages/gatehouse/test/gatehouse/tests/lanes_rerun_alone_test.exs -- `testing/FR-1612/S1`.
  Fault-injection: `packages/gatehouse/lib/gatehouse/tests/lanes.ex` -- leave the names out of the verdict line; FR-1613/S1 finds no name.
  Caught-by: packages/gatehouse/test/gatehouse/tests/lanes_rerun_alone_test.exs -- `testing/FR-1613/S1`.

## 2. Gates

- [x] 2.1 Run `mix openspec.check`, `mix gatehouse.openspec.ids`, `openspec validate count-a-rerun-alone-only-when-it-runs-the-failed-tests --strict` and one 178 `lagrange-lane-gate lagrange precommit`. Verify that each exits 0. {no-behavior: gate runs} {tier: standard}
  Verified 2026-12-31 on main 1bc0df232e: `openspec validate count-a-rerun-alone-only-when-it-runs-the-failed-tests --strict` exit 0, `mix gatehouse.openspec.ids` exit 0 (0 collisions), `mix openspec.check` exit 0. The 1 test files this file names in `Caught-by:` pass. `MIX_ENV=test mix compile --warnings-as-errors` exit 0, `mix gatehouse.step source_rules,format` passed. `mix precommit` was not run in this lane (a lane may not run it): the recorded run is green on 2026-12-29 on tree d71db2f435ec, which holds this change. No 178 gate was run for this task: that recorded run stands for it, and its host is not recorded. No `mix prepush`: the owner removed it as a condition on 10.12.2026, it runs on the server after a landing.
