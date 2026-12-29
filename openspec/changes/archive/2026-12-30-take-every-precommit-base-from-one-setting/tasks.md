## 1. One default base

- [x] 1.1 Write `testing/FR-1556/S1`, `S2` and `S3` first in `packages/gatehouse/test/gatehouse/base_origin_default_test.exs` over a fixture repository whose local `main` is behind `origin/main`; S1 is red on the base. Then change the default of `Gatehouse.Base.resolve/1` to the origin default branch. Oracle: a default that still returns the local `main` fails S1's second commit. {tokens: 30000} {tier: standard}
  Verify: `cd packages/gatehouse && MIX_DEPS_PATH=../../deps mix test test/gatehouse/base_origin_default_test.exs` green, S1 red on the base.
  Fault-injection: packages/gatehouse/lib/gatehouse/base.ex -- the default went back to the local `main` whatever `origin` holds
  Caught-by: packages/gatehouse/test/gatehouse/base_origin_default_test.exs:26 -- S1 and the `origin/HEAD` case, 2 of 4 red; S1 was red before the change
  Notes: this repository names `base: "main"` itself, since its `origin` is a public copy far behind the `main` lanes land on.

## 2. Steps read it

- [x] 2.1 After 1.1, write `testing/FR-1556/S5` first in `packages/lagrange_kernel/test/lagrange/migrations_check_test.exs`, a fixture whose local `main` is stale; red on the base. Then make `Mix.Tasks.Lagrange.Migrations.Check` default `--base` to `Gatehouse.Base.ref/1` and print it, and do the same in quarantine, risk and `lane_done`. Oracle: a step that keeps `merge-base main HEAD` calls the old migration added and fails S5. {tokens: 40000} {tier: standard}
  Verify: `cd packages/lagrange_kernel && mix test test/lagrange/migrations_check_test.exs` green.
  Fault-injection: packages/lagrange_kernel/lib/mix/tasks/lagrange.migrations.check.ex -- took the local `main` as its base
  Caught-by: packages/lagrange_kernel/test/lagrange/migrations_check_test.exs:134 -- S5, 1 of 15 red
  Notes: the risk scope, the page reach rule and `lane_done` read `Gatehouse.Base.ref/1` too; quarantine already did.

## 3. Disagreement is refused

- [x] 3.1 After 2.1, write `testing/FR-1556/S4` first in `packages/gatehouse/test/gatehouse/base_disagree_test.exs`; red on the base. Then refuse a precommit whose `GATEHOUSE_BASE` and a product alias differ. Oracle: a check that takes the first variable silently fails S4. {tokens: 20000} {tier: standard}
  Verify: `cd packages/gatehouse && MIX_DEPS_PATH=../../deps mix test test/gatehouse/base_disagree_test.exs` green.
  Fault-injection: packages/gatehouse/lib/gatehouse/base.ex:74 -- found no difference between the two variables
  Caught-by: packages/gatehouse/test/gatehouse/base_disagree_test.exs:36 -- S4, 1 of 2 red
  Notes: the product's own variable is the one its `base_env:` setting names, not a list in the platform, and it only refuses: `testing/FR-1214/S1` keeps it from deciding the base.

## 4. Gates

- [x] 4.1 Run `mix precommit`. Verify: it exits 0. {no-behavior: gate runs} {tokens: 10000} {tier: gate}
  Notes: `mix precommit` ended green on tree 4ae442026832 before these ticks.
