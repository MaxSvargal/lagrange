## 1. Admission and the port (`testing/FR-1614`)

- [ ] 1.1 Write `testing/FR-1614/S1` and `S2` first in `packages/gatehouse/test/gatehouse/env_class_test.exs` over a fake memory reading and a fake docker; red on the base, which has no memory input and no `Gatehouse.Ports`. Then the memory bound in `budget.ex` and `tests/lanes.ex` and `Gatehouse.Ports` with its use in `ops/lib/starter.ex` (design D1, D2).
  Verify: `cd packages/gatehouse && nice -n 10 env ELIXIR_ERL_OPTIONS="+S 2" mix test test/gatehouse/env_class_test.exs --max-cases 2`, on 178 through `precommit`.
  Fault-injection: packages/gatehouse/lib/gatehouse/budget.ex -- the memory bound is left out of the minimum
  Caught-by: packages/gatehouse/test/gatehouse/env_class_test.exs -- "memory bounds the slices"
  Fault-injection: ops/lib/starter.ex -- the port is the daemon's ephemeral pick again
  Caught-by: packages/gatehouse/test/gatehouse/env_class_test.exs -- "a taken port is not given to docker"

## 2. Classes, retry and the alert (`testing/FR-1615`)

- [ ] 2.1 Write `testing/FR-1615/S1` and `S2` first in the same file and `S3` in `packages/lagrange_loop/test/lagrange/loop/health_pass_gate_env_test.exs`; red on the base, which has no `Gatehouse.EnvClass`. Then `env_class.ex`, the class-gated retry beside `retry_failures`, the stream rows and the health finding (design D3 to D5).
  Verify: both test files with the command of 1.1 (the second from `packages/lagrange_loop`), on 178 through `precommit`.
  Fault-injection: packages/gatehouse/lib/gatehouse/env_class.ex -- every failure is classed, so an assertion is rerun
  Caught-by: packages/gatehouse/test/gatehouse/env_class_test.exs -- "an unclassed failure is final"
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/lanes.ex -- the retry writes no class row
  Caught-by: packages/gatehouse/test/gatehouse/env_class_test.exs -- "a classed failure is retried once and recorded"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/health_pass.ex -- the alert threshold is 2
  Caught-by: packages/lagrange_loop/test/lagrange/loop/health_pass_gate_env_test.exs -- "the third repeat in a day alerts"

## 3. Gates

- [ ] 3.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check`, and the 178 precommit gate. Verify each exits 0. {tokens: 10000}
