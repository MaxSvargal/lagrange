## 1. Behaviour (`coding-loop/FR-10460`, `coding-loop/FR-10462`)

- [x] 1.1 Give `holds.until` a database default by `migration_defaults` in `Lagrange.Loop.Store.Hold` and its generated migration; `coding-loop/FR-10460/S1` in `packages/lagrange_loop/test/keep_older_pins_writing_the_shared_store_test.exs`. {tokens: 20000} {tier: standard}
  Verify: `lagrange-lane-run lagrange files:packages/lagrange_loop/test/keep_older_pins_writing_the_shared_store_test.exs` green.
  Fault-injection: packages/lagrange_loop/priv/repo/migrations/20261219131032_default_a_holds_bound.exs -- removed the default migration
  Caught-by: packages/lagrange_loop/test/keep_older_pins_writing_the_shared_store_test.exs:59 -- holds.until carries a database default
- [x] 1.2 Refuse a loop store migration that makes a column `null: false` without a default or marker; `coding-loop/FR-10462/S1` in the same test file, and the rule in `packages/lagrange_loop/README.md`. {tokens: 30000} {tier: mechanical}
  Verify: same focused test green.
  Fault-injection: packages/lagrange_loop/priv/repo/migrations/20261219131032_default_a_holds_bound.exs -- removed the default migration; the check names 20261219080951_require_a_bound_on_every_hold.exs, holds, until
  Caught-by: packages/lagrange_loop/test/keep_older_pins_writing_the_shared_store_test.exs:14 -- no loop store migration makes a column NOT NULL that an older pin leaves unset

## 2. Gates

- [x] 2.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate keep-older-pins-writing-the-shared-store --strict`, and the 178 precommit gate. Verify each exits 0. {tokens: 10000} {tier: gate}
  Verified: `mix precommit` ran on 2026-12-29 on tree 7a2f90ce1de6, which holds this change: every step passed or warned but `rule_checks` (two rule lines of `main`, since marked) and `shellcheck` (its binary was not on the PATH), and both passed when run again on tree 035c6baae6d4. On that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions. The lane gate on the check host stopped at `readonly`, silent past 900 s, before its later steps: a full run there moved to task 49.1 of `verify-finished-changes-on-their-hosts`.
