## 1. The agent CLI is found before a turn

- [ ] 1.1 Resolve the first program of a turn in `Agent.Cli.turn/2`
  and return the harness fault `Agent.Cli.missing/1` when it is not
  found. Verify: `coding-loop/FR-250/S1` in `cli_tier_test.exs` passes
  and fails with the check removed.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/agent/cli.ex -- started the port with the unresolved program when `System.find_executable/1` found none
  Caught-by: packages/lagrange_loop/test/lagrange/loop/cli_tier_test.exs -- a CLI not on PATH is a harness fault naming it, not an agent exit

## 2. An answer that cannot start keeps its run waiting

- [ ] 2.1 Park the run of an answer back on a harness fault of its
  first turn, with its branch head, ask, ref and session as before,
  and return the error from `Runner.answer/4`. Verify:
  `coding-loop/FR-250/S2`, `S3` and `S4` in `answer_fault_test.exs`
  pass and fail with the park-back removed.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- matched `nil` instead of `a[:answer]` in `attempt/4`, so every fault ends the run failed
  Caught-by: packages/lagrange_loop/test/lagrange/loop/answer_fault_test.exs -- an answer the agent CLI cannot take leaves the run waiting as it was

## 3. Gates

- [ ] 3.1 Run `mix precommit` and `mix openspec.check`. Verify each
  exits 0. {no-behavior: gate runs; no logic}
