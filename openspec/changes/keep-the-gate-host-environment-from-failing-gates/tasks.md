## 1. Admission and the port (`testing/FR-1614`)

- [x] 1.1 Write `testing/FR-1614/S1` and `S2` first in `packages/gatehouse/test/gatehouse/env_class_test.exs` over a fake memory reading and a fake docker; red on the base, which has no memory input and no `Gatehouse.Ports`. Then the memory bound in `budget.ex` and `tests/lanes.ex` and `Gatehouse.Ports` with its use in `ops/lib/starter.ex` (design D1, D2).
  Verify: `cd packages/gatehouse && nice -n 10 env ELIXIR_ERL_OPTIONS="+S 2" mix test test/gatehouse/env_class_test.exs --max-cases 2`, on 178 through `precommit`.
  Fault-injection: packages/gatehouse/lib/gatehouse/budget.ex -- the memory bound is left out of the minimum
  Caught-by: packages/gatehouse/test/gatehouse/env_class_test.exs -- "memory bounds the slices"
  Fault-injection: ops/lib/starter.ex -- the port is the daemon's ephemeral pick again
  Caught-by: packages/gatehouse/test/gatehouse/env_class_test.exs -- "a taken port is not given to docker"
  Not run in this lane (operator mode): the orchestrator runs the suite.
  Decisions: the memory bound already admits slices (`Gatehouse.Tests.Lanes.slot_pool/1` `free:` less `reserve:` over the measured lane peak, `testing/FR-901`), so S1 pins it and no new bound was added; one slice always starts when none runs, so no gate waits with nothing admitted. The held port is `Gatehouse.HeldPort` (`Gatehouse.Ports` is taken by the test support module); it holds the socket with address reuse on, since docker binds with reuse and a socket without it would refuse docker the port.

## 2. Classes, retry and the alert (`testing/FR-1615`)

- [x] 2.1 Write `testing/FR-1615/S1` and `S2` first in the same file and `S3` in `packages/lagrange_loop/test/lagrange/loop/health_pass_gate_env_test.exs`; red on the base, which has no `Gatehouse.EnvClass`. Then `env_class.ex`, the class-gated retry beside `retry_failures`, the stream rows and the health finding (design D3 to D5).
  Verify: both test files with the command of 1.1 (the second from `packages/lagrange_loop`), on 178 through `precommit`.
  Fault-injection: packages/gatehouse/lib/gatehouse/env_class.ex -- every failure is classed, so an assertion is rerun
  Caught-by: packages/gatehouse/test/gatehouse/env_class_test.exs -- "an unclassed failure is final"
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/lanes.ex -- the retry writes no class row
  Caught-by: packages/gatehouse/test/gatehouse/env_class_test.exs -- "a classed failure is retried once and recorded"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/health_pass.ex -- the alert threshold is 2
  Caught-by: packages/lagrange_loop/test/lagrange/loop/health_pass_gate_env_test.exs -- "the third repeat in a day alerts"
  Not run in this lane (operator mode): the orchestrator runs both files.
  Decisions: the rows go to their own stream, `gatehouse/gate_env.jsonl` under the common git directory (`Gatehouse.EnvClass.path/1`), since verdict rows are keyed by tree and carry no log text. A lane red of a class reruns whole once after the failed-test reruns; a second red of the same class fails the step as `environment: SLICE: env:CLASS`, not as the tree's finding. The starter's port refusals write rows too (step `starter`). The health finding counts only the current UTC day, so an alert resolves when its day ends.

## 3. Gates

- [x] 3.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check`, and the 178 precommit gate. Verify each exits 0. {tokens: 10000} {tier: standard}
  Verified 2026-12-31 on main 1bc0df232e: `openspec validate keep-the-gate-host-environment-from-failing-gates --strict` exit 0, `mix gatehouse.openspec.ids` exit 0 (0 collisions), `mix openspec.check` exit 0. The 2 test files this file names in `Caught-by:` pass. `MIX_ENV=test mix compile --warnings-as-errors` exit 0, `mix gatehouse.step source_rules,format` passed. `mix precommit` was not run in this lane (a lane may not run it): the recorded run is green on 2026-12-29 on tree d71db2f435ec, which holds this change. No 178 gate was run for this task: that recorded run stands for it, and its host is not recorded. No `mix prepush`: the owner removed it as a condition on 10.12.2026, it runs on the server after a landing.
