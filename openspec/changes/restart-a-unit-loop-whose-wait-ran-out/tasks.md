## 1. The unit exit

- [ ] 1.1 Write `coding-loop/FR-670/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/unit_wait_ran_out_test.exs`, through `Watch.run_started/3` with a `:runner` seam; S1 red while `guarded` records every exit as a crash. Then let `guarded` rethrow `{:shutdown, 75}` when `run_started/3` calls it. Verify with `cd packages/lagrange_loop && mix test test/lagrange/loop/unit_wait_ran_out_test.exs test/lagrange/loop/platform_crash_test.exs test/lagrange/loop/watch_unit_test.exs`. Fault-injection plan: drop the new catch clause; S1 catches no exit. Oracle: rethrow every `{:shutdown, _}`; S2 records no crash. {tokens: 20000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/unit_wait_ran_out_test.exs test/lagrange/loop/platform_crash_test.exs test/lagrange/loop/watch_unit_test.exs` gives 17 passed; before the change S1 was red, catching no exit.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/watch.ex -- `guarded` without the clause that rethrows `{:shutdown, 75}` when `unit?`; oracle mutant: it rethrows every `{:shutdown, _}`
  Caught-by: packages/lagrange_loop/test/lagrange/loop/unit_wait_ran_out_test.exs -- coding-loop/FR-670/S1 catches no exit under the first; coding-loop/FR-670/S2 records no crash under the oracle mutant

## 2. Gates

- [ ] 2.1 Run `mix precommit` and `openspec validate restart-a-unit-loop-whose-wait-ran-out --strict`. Verify each exits 0. {no-behavior: gate runs; no logic}
  Verify: `mix precommit` green on tree 8dcb95594d0a; `openspec validate restart-a-unit-loop-whose-wait-ran-out --strict` valid; `GATEHOUSE_BASE=server/main MIX_ENV=test mix gatehouse.openspec.check` exits 0 after the approval.
