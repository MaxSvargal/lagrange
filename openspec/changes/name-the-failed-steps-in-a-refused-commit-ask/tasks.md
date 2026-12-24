## 1. The ask shows the cause (target: 0 refused-commit asks without a failed step)

- [ ] 1.1 Test first: `coding-loop/FR-1597/S1` and `S2` in `packages/lagrange_loop/test/lagrange/loop/commit_refused_ask_test.exs`, with the repository and hook fixture of `packages/lagrange_loop/test/lagrange/loop/commit_refused_test.exs`. S1 is red on the base, whose ask holds the first five lines. Then build the ask from `Gate.parse/2` and the hook's closing lines in `refused/5` (`packages/lagrange_loop/lib/lagrange/loop/runner.ex`). Verify: `cd packages/lagrange_loop && nice -n 10 env ELIXIR_ERL_OPTIONS="+S 2" mix test test/lagrange/loop/commit_refused_ask_test.exs test/lagrange/loop/commit_refused_test.exs --max-cases 2` green. Oracle: an ask that holds `==>` fails S1. {tier: standard}
  Fault-injection: `packages/lagrange_loop/lib/lagrange/loop/runner.ex` -- take the first five lines again; S1 sees headers only.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/commit_refused_ask_test.exs` (`coding-loop/FR-1597/S1`).
  Fault-injection: `packages/lagrange_loop/lib/lagrange/loop/runner.ex` -- take the first five lines for a step-less output; S2 misses the tail.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/commit_refused_ask_test.exs` (`coding-loop/FR-1597/S2`).

## 2. Gates

- [ ] 2.1 Run `mix openspec.check`, `mix gatehouse.openspec.ids`, `openspec validate name-the-failed-steps-in-a-refused-commit-ask --strict` and one 178 `lagrange-lane-gate lagrange precommit`. Verify that each exits 0. {no-behavior: gate runs} {tier: standard}
