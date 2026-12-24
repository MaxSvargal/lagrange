## 1. Parent threading (`verification/FR-9150`)

- [ ] 1.1 Write `verification/FR-9150/S1` in `packages/lagrange_resource/test/lagrange/examples/seeded_base_test.exs`. Then make `Generated.given/2` set each input parent's `source_attribute` on `:row` to `{:given, parent, destination_attribute}`. {tokens: 20000} {tier: standard}
  Fault-injection: packages/lagrange_resource/test_kit/lagrange/test_kit/examples/generated.ex -- leave the row without the parent reference.
  Caught-by: packages/lagrange_resource/test/lagrange/examples/seeded_base_test.exs -- `verification/FR-9150/S1` (the read returns `[]`).
  Verify: `cd packages/lagrange_resource && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/examples/seeded_base_test.exs test/lagrange/examples/another_tenant_reference_test.exs` green.

## 2. `match:` strings (`verification/FR-9151`)

- [ ] 2.1 Write `verification/FR-9151/S1` and `S2` in `packages/lagrange_resource/test/lagrange/examples/value_constraints_test.exs`. Then add the pattern compiler to `Lagrange.Examples.Generator.of/2`, and have `ungenerable/2` and `unseedable/1` in `generated.ex` report only a pattern the compiler refuses. {tokens: 40000} {tier: standard}
  Fault-injection: packages/lagrange_resource/test_kit/lagrange/test_kit/examples/generator.ex -- ignore the `{n,m}` quantifier; drop the uniqueness re-draw.
  Caught-by: packages/lagrange_resource/test/lagrange/examples/value_constraints_test.exs -- `verification/FR-9151/S1`.
  Verify: `cd packages/lagrange_resource && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/examples/value_constraints_test.exs test/lagrange/examples/unique_draws_test.exs` green.

## 3. Operator actor (`verification/FR-9152`)

- [ ] 3.1 Write `verification/FR-9152/S1` in `packages/lagrange_kernel/test/lagrange/examples/kernel_domains_test.exs`, or a sibling file. Then build the operator through the operators' create path in `packages/lagrange_kernel/test_kit/lagrange/test_kit/examples_product.ex`. {tokens: 12000} {tier: standard}
  Fault-injection: packages/lagrange_kernel/test_kit/lagrange/test_kit/examples_product.ex -- seed the operator with a random `house_tenant_id`.
  Caught-by: `verification/FR-9152/S1` (`operators_house_tenant_id_fkey`).
  Verify: the test file above, green.

## 4. Gates

- [ ] 4.1 {no-behavior: gate runs; no logic} Run `mix openspec.check`, `openspec validate build-derived-examples-for-parent-reads-and-patterns --strict` and the lane's precommit gate. Verify that each exits 0. {tokens: 8000} {tier: standard}
