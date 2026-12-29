## 1. A red the base has (`coding-loop/FR-10312`, `coding-loop/FR-10313`)

- [x] 1.1 Write `coding-loop/FR-10312/S1` to `S3` and `coding-loop/FR-10313/S1` in `packages/lagrange_loop/test/lagrange/loop/inherited_red_test.exs`, give `run_loop` a `base_check:` (the base green by default); then add `Lagrange.Loop.InheritedRed` and apply it to the finish gate and the landing's grade in `Lagrange.Loop.Runner`. {tokens: 30000} {tier: standard}
  Verify: `lagrange-lane-run lagrange files:packages/lagrange_loop/test/lagrange/loop/inherited_red_test.exs,packages/lagrange_loop/test/lagrange/loop/finish_repair_test.exs,packages/lagrange_loop/test/lagrange/loop/runner_arrived_test.exs --wait 1800` green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- `finish_change/5` without `inherited/3` on the healed check.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/inherited_red_test.exs -- `coding-loop/FR-10312/S1`.

## 2. Gates

- [x] 2.1 {no-behavior: gate runs} `openspec validate land-past-reds-the-base-already-has --strict` and `mix gatehouse.openspec.check`. {tokens: 3000} {tier: gate}
