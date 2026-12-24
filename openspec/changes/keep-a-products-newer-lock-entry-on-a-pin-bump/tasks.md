## 1. Keep a product's newer undeclared lock entry (`platform/FR-105/S8`)

- [ ] 1.1 Write `platform/FR-105/S8` in `packages/lagrange_gen/test/mix/tasks/lagrange_upgrade_test.exs` (the product's lock holds an undeclared `nimble_options` 1.2.0, the new ref's lock 1.1.1); red on the base. Then make `follow_lock/1` skip an undeclared entry both locks hold from hex when the product's version is higher. {tokens: 20000} {tier: standard}
  Verify: `cd packages/lagrange_gen && MIX_DEPS_PATH="$PWD/../../deps" MIX_ENV=test mix test test/mix/tasks/lagrange_upgrade_test.exs --only scenario:platform/FR-105/S8 --only scenario:platform/FR-105/S7 --only subject:platform/FR-108/S2` green (3 of 3, MEASURED 2026-12-15 on the Mac).
  Fault-injection: packages/lagrange_gen/lib/mix/tasks/lagrange.upgrade.ex:361 -- the reject made always false (`ahead?(...) and false`), so the undeclared entry takes the new ref's version again
  Caught-by: packages/lagrange_gen/test/mix/tasks/lagrange_upgrade_test.exs:705 -- S8 failed, left "1.1.1", right "1.2.0"

## 2. Gates

- [ ] 2.1 {no-behavior: gate runs; no logic} Run `openspec validate keep-a-products-newer-lock-entry-on-a-pin-bump --strict`, `mix gatehouse.openspec.ids` and the lane's precommit gate. Verify each exits 0. {tokens: 5000} {tier: standard}
