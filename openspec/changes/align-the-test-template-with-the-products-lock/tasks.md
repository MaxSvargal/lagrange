## 1. The lock

- [ ] 1.1 Reproduce the drift in a scratch product: set its `ash` one patch version away from `deps/lagrange/mix.lock` and run `mix test`. Verify: the failure and the two versions are recorded in this change's proposal. {no-behavior: a recorded reproduction}
- [ ] 1.2 Make `Template.build/3` resolve from the product's lock and name both versions when they differ. Verify: a test with two fixture locks asserts the message names `ash`, both versions and the fix; oracle: the product's lock wins.
- [ ] 1.3.1 Add the comparison the step runs: given the product's `mix.lock` and `deps/lagrange/mix.lock`, list each package the template compiles whose versions differ, with both versions and the `mix deps.update` or pin move that aligns it. Verify: a unit test over two fixture locks names a drifted `boundary` with both versions and the fix, and returns nothing for aligned locks; oracle: a package the template does not compile is never named.
- [ ] 1.3.2 After 1.3.1, add the precommit step for products that runs the comparison and fails on any drift, printing each named package and its fix. Verify: a fixture product with a drifted `boundary` fails the step and an aligned one passes.

## 2. The standalone migration

- [ ] 2.1 Find why `dev/standalone` migration `20261025000000` is in a product's template, by listing the template's migration paths for Axonn and Reelsberry. The first lead: `build/3` appends the kernel's `test/support/migrations` directory to every product's list. Verify: the answer, with file and line, is recorded in this change. {no-behavior: a recorded finding}
- [ ] 2.2 Act on the finding: exclude the path from the template, or record why it stays. Verify: a template test asserts the migration's presence matches the decision.

## 3. Gates

- [ ] 3.1 Run `mix precommit` and `openspec validate align-the-test-template-with-the-products-lock --strict`. Verify each exits 0. {no-behavior: gate runs; no logic}
