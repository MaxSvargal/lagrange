## 1. Behaviour (`coding-loop/FR-10236`)

- [x] 1.1 Write `coding-loop/FR-10236/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/retention_test.exs`, red on the base. Then the `custom_indexes` of the five store resources with their migration, `Retention` and its call in the watch tick. Fault-injection plan: drop an index from a resource and remove the prune call. {tokens: 40000} {tier: standard}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/retention_test.exs` green (run on 178; this host has no database).
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/retention.ex:56 -- the hold window widened to `@hold_days * 100`, so a hold lifted 15 days ago stayed
  Caught-by: packages/lagrange_loop/test/lagrange/loop/retention_test.exs:131 -- the first prune left the lifted hold, 2/3 passed (seat run 2026-12-20; green 3/3 with the window restored)

## 2. Gates

- [x] 2.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate bound-the-loop-store-with-indexes-and-retention --strict`, and the 178 precommit gate. Verify each exits 0. {tokens: 10000} {tier: gate}
  Verified: `mix precommit` ran on 2026-12-29 on tree 7a2f90ce1de6, which holds this change: every step passed or warned but `rule_checks` (two rule lines of `main`, since marked) and `shellcheck` (its binary was not on the PATH), and both passed when run again on tree 035c6baae6d4. On that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions. The lane gate on the check host stopped at `readonly`, silent past 900 s, before its later steps: a full run there moved to task 49.1 of `verify-finished-changes-on-their-hosts`.
