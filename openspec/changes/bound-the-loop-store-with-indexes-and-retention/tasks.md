## 1. Behaviour (`coding-loop/FR-10236`)

- [ ] 1.1 Write `coding-loop/FR-10236/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/retention_test.exs`, red on the base. Then the `custom_indexes` of the five store resources with their migration, `Retention` and its call in the watch tick. Fault-injection plan: drop an index from a resource and remove the prune call. {tokens: 40000} {tier: standard}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/retention_test.exs` green (run on 178; this host has no database).

## 2. Gates

- [ ] 2.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate bound-the-loop-store-with-indexes-and-retention --strict`, and the 178 precommit gate. Verify each exits 0. {tokens: 10000} {tier: gate}
