## 1. The package

- [ ] 1.1 Write `verification/FR-1420/S1` and `S2` first in `packages/lagrange_gen/test/lagrange_gen/verification_package_test.exs`; red while a backend adds no such dependency. Then add the dependency and the vendored `lib` and `test_kit` to the backend. Verify the test file and the goldens. {tokens: 50000} {tier: standard}
  Fault-injection plan: only `lib` is vendored, and then the package is added without a backend.
  Caught-by plan: `verification_package_test.exs` S1 and S2.
- [ ] 1.2 Write `verification/FR-1420/S3` first in `packages/lagrange_gen/test/mix/tasks/lagrange_gen_upgrade_test.exs`; then write both into an app generated before. Verify the test file. {tokens: 30000} {tier: standard}
  Fault-injection plan: the upgrade overwrites a product module a person edited.
  Caught-by plan: `lagrange_gen_upgrade_test.exs` S3.

## 2. The product module

- [ ] 2.1 Write `verification/FR-1421/S1` and `S2` first in `packages/lagrange_gen/test/lagrange_gen/examples_product_test.exs`; then write the module and its config line from the backend and from organizations. Verify the test file. {tokens: 50000} {tier: standard}
  Fault-injection plan: an app with organizations keeps the visitor's module, and then the config line is left out.
  Caught-by plan: `examples_product_test.exs` S2 and S1.
- [ ] 2.2 Run `verification/FR-1254/S1`'s test over an app of the generators with no line added by the test, and record the app's first compile with and without the package as `MEASURED <date>` in `docs/agents/measurements.md`. Verify `fresh_entity_gates_test.exs`. {tokens: 20000} {tier: standard}
  Fault-injection plan: the backend writes the dependency and not the config line.
  Caught-by plan: `fresh_entity_gates_test.exs` S1.

## 3. Gates

- [ ] 3.1 Run `mix precommit`, `openspec validate give-a-generated-app-its-verification-package --strict`, `mix gatehouse.openspec.ids` and `mix openspec.check`. Verify each exits 0. {no-behavior: gate runs; no logic} {tokens: 5000} {tier: standard}
