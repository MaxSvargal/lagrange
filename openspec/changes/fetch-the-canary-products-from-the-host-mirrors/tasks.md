## 1. The canary reads a host's mirrors

- [x] 1.1 `Ops.Canary.products/2` replaces a product's address with `<mirrors>/<product>.git` when that directory exists. Verify: the two `testing/FR-923/host-mirror` tests in `ops/test/canary_test.exs` pass; the first skips the product with no mirror directory and builds it with one.
  Fault-injection: ops/lib/canary.ex -- `mirrored/3` returns `source` always
  Caught-by: ops/test/canary_test.exs -- "a product the host mirrors is fetched from the mirror, not from its declared address"

## 2. The loop host hands the mirrors to the prepush run

- [x] 2.1 `prepush.env.j2` writes `PREPUSH_MIRRORS` and `lagrange-prepush` sets `LAGRANGE_CANARY_MIRRORS` for the unit. Verify: the `deployment/FR-256/canary-mirrors` test in `loop_host_prepush_test.exs` passes.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-prepush -- delete the `--setenv=LAGRANGE_CANARY_MIRRORS` line
  Caught-by: packages/lagrange_host/test/loop_host_prepush_test.exs -- "the prepush run reads the products from the host mirrors, not their declared addresses"

## 3. Gates

- [x] 3.1 Run `mix precommit` and `mix openspec.check`. Verify each exits 0. {no-behavior: gate runs; no logic}
