## 1. Returned first (`coding-loop/FR-10157`)

- [ ] 1.1 Write `coding-loop/FR-10157/S1` and `S2` in `packages/lagrange_loop/test/lagrange/loop/watch_returned_first_test.exs`; then add `returned/1` to `packages/lagrange_loop/lib/lagrange/loop/train.ex` and sort returned changes first in `decide/2` of `packages/lagrange_loop/lib/lagrange/loop/watch.ex` (design D1, D2). Fault-injection plan: drop the returned key from the sort (caught by S1); read any `land_returned` event, not the newest (caught by S2, the requeued change). {tokens: 20000} {tier: standard}

## 2. Gates

- [ ] 2.1 {no-behavior: gate runs; no logic} Run `mix compile --warnings-as-errors` in `packages/lagrange_loop`, `mix format --check-formatted`, `mix openspec.check` and `openspec validate land-a-returned-run-before-new-work --strict`. Verify each exits 0. {tokens: 10000} {tier: gate}
