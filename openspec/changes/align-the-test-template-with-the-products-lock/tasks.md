## 1. The lock

- [x] 1.1 Reproduce the drift in a scratch product: set its `ash` one patch version away from `deps/lagrange/mix.lock` and run `mix test`. Verify: the failure and the two versions are recorded in this change's proposal. {no-behavior: a recorded reproduction}
- [x] 1.2 Make `Template.build/3` resolve from the product's lock and name both versions when they differ. Verify: a test with two fixture locks asserts the message names `ash`, both versions and the fix; oracle: the product's lock wins.
  - Verify: `mix test packages/lagrange_kernel/test/lagrange/platform_release_template_test.exs` passes the two new tests.
  - Fault-injection: `lock_env/0` returned no `LAGRANGE_TEMPLATE_LOCKFILE`.
  - Caught-by: `Lagrange.Platform.Release.Template.build/3/product-lock` (the build resolves from the product's lock).
- [x] 1.3 Add the precommit step comparing the locks for the packages the template compiles. Verify: a fixture product with a drifted `boundary` fails the step and an aligned one passes.
  - Verify: `mix test packages/gatehouse/test/gatehouse/template_lock_test.exs` passes.
  - Fault-injection: the step compared only `ash`.
  - Caught-by: `Gatehouse.TemplateLock.run/1` (a drifted boundary fails, an aligned one passes).

## 2. The standalone migration

- [x] 2.1 Find why `dev/standalone` migration `20261025000000` is in a product's template, by listing the template's migration paths for Axonn and Reelsberry. The first lead: `build/3` appends the kernel's `test/support/migrations` directory to every product's list. Verify: the answer, with file and line, is recorded in this change. {no-behavior: a recorded finding}
- [x] 2.2 Act on the finding: exclude the path from the template, or record why it stays. Verify: a template test asserts the migration's presence matches the decision.
  - Verify: the template test file passes the new test.
  - Fault-injection: `build/3` appended `dev/standalone` to its paths.
  - Caught-by: `Lagrange.Platform.Release.Template.build/3/standalone-migration`.

## 3. Gates

- [x] 3.1 Run `mix precommit` and `openspec validate align-the-test-template-with-the-products-lock --strict`. Verify each exits 0. {no-behavior: gate runs; no logic}
