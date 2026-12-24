## 1. The writer

- [ ] 1.1 Write `verification/FR-1422/S1` to `S3` first in `packages/gatehouse/test/gatehouse/domain_boundaries_write_test.exs`; red while no writer exists. Then add `Gatehouse.DomainBoundaries.write/2` and `mix gatehouse.domain_boundaries --write`, and name it in the step's fix. Verify the test file and `domain_boundaries_test.exs`. {tokens: 35000} {tier: standard}
  Fault-injection plan: the writer adds a row for every domain, and then it writes again when its rows exist.
  Caught-by plan: `domain_boundaries_write_test.exs` S1 and S3.

## 2. The bump

- [ ] 2.1 Write `verification/FR-1422/S4` first in `packages/lagrange_gen/test/mix/tasks/lagrange_upgrade_domain_boundaries_test.exs`; then run the writer in the upgrade's finish when the product's gates hold the step. Verify the test file. {tokens: 35000} {tier: standard}
  Fault-injection plan: the upgrade runs the writer after `mix precommit`.
  Caught-by plan: `lagrange_upgrade_domain_boundaries_test.exs` S4.

## 3. Gates

- [ ] 3.1 Run `mix precommit`, `openspec validate list-a-products-domain-crossings-at-its-pin-bump --strict`, `mix gatehouse.openspec.ids` and `mix openspec.check`. Verify each exits 0. {no-behavior: gate runs; no logic} {tokens: 5000} {tier: standard}
