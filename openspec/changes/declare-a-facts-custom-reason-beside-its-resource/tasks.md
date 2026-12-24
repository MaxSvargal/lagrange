## 1. The entity

- [ ] 1.1 Write `testing/FR-1543/S1` and `S2` first in `packages/lagrange_resource/test/lagrange/resource/test_kit/custom_reason_test.exs`; then add the `custom` entity to `Lagrange.Resource.Verification`, its verifier clause, and read it in `Lagrange.Resource.TestKit.Kit.custom/1`. Verify the test file. {tokens: 30000} {tier: standard}
  Fault-injection plan: `custom/1` drops the declared entries, and then the verifier accepts an unknown name.
  Caught-by plan: `custom_reason_test.exs` S1 and S2.

## 2. Gates

- [ ] 2.1 Run `mix precommit`, `openspec validate declare-a-facts-custom-reason-beside-its-resource --strict`, `mix gatehouse.openspec.ids` and `mix gatehouse.openspec.check`. Verify each exits 0. {no-behavior: gate runs; no logic} {tokens: 5000} {tier: standard}
