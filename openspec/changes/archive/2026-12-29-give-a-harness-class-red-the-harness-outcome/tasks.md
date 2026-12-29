## 1. Behaviour (`coding-loop/FR-527`, `coding-loop/FR-2256`)

- [x] 1.1 Write `coding-loop/FR-527/S4` first in `packages/lagrange_loop/test/lagrange/loop/runner_outcome_test.exs`; red on the base, where `Runner.outcome/2` gives `red_agent` for a class `harness` run with no environment kind. Then read the `coding-loop/FR-1925` class in `Lagrange.Loop.Runner.outcome/2` (design D1). {tokens: 20000} {tier: standard}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/runner_outcome_test.exs` green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- dropped the class clause in `outcome/3`
  Caught-by: packages/lagrange_loop/test/lagrange/loop/runner_outcome_test.exs -- "a harness-class red is a harness outcome in the spend and the gate time report" (S4) failed
- [x] 1.2 Write `coding-loop/FR-2256/S1` first in `packages/lagrange_loop/test/lagrange/loop/gate_class_test.exs`; red on the base, where the cause is unknown. Then name the `deps_fetch` cause (design D2). {tokens: 20000} {tier: standard}
  Verify: the same test green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/verdict.ex -- dropped the "reference is not a tree" match
  Caught-by: packages/lagrange_loop/test/lagrange/loop/gate_class_test.exs -- "a pinned commit missing on the fetch route is its own cause" (S1) failed

## 2. Gates

- [x] 2.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check`, `openspec validate give-a-harness-class-red-the-harness-outcome --strict` and the precommit gate. Verify each exits 0. {tokens: 10000} {tier: gate}
  Verified: the commit gate (`mix precommit`) was green on 2026-12-29 on tree d71db2f435ec, which holds this change; on that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions.
