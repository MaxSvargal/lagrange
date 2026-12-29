## 1. Vitals

- [x] 1.1 Write `coding-loop/FR-887/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/autonomy_vitals_test.exs` (rows written to the loop store, a fixed `now`); all are red on the base, which has no `--autonomy` switch. Then add `packages/lagrange_loop/lib/lagrange/loop/vitals.ex` and the switch in `packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex` (design D1, D2). Verify the new file passes. Oracle: a share over all asks, open ones included, gives 0.2 in S2 and fails it. {tokens: 30000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/vitals.ex -- open asks counted in the closed share
  Caught-by: packages/lagrange_loop/test/lagrange/loop/autonomy_vitals_test.exs -- "coding-loop/FR-887/S2 the share closed by the loop"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/vitals.ex -- the current stretch left out of the longest stretch
  Caught-by: packages/lagrange_loop/test/lagrange/loop/autonomy_vitals_test.exs -- "coding-loop/FR-887/S1 hand acts and their longest gap"

## 2. Gates

- [x] 2.1 Run the lane gate on the check host, `mix gatehouse.openspec.check` and `openspec validate report-the-loops-autonomy-vitals --strict`. Verify each exits 0. {after: 1.1} {no-behavior: gate runs; no logic} {tokens: 8000}
- [x] 2.2 Run `mix lagrange.loop metrics --autonomy` on the loop host and record its figures against the lane loopaudit-1125 baseline in `docs/agents/measurements.md` as MEASURED. {after: 2.1} {no-behavior: a measurement} {tokens: 5000} {tier: standard} {no-behavior: moved to verify-finished-changes-on-their-hosts}
