## 1. The kit ships

- [ ] 1.1 Write testing/FR-1541/S1 first in `packages/lagrange_test_kit_web/test/lagrange/test_kit/invariants_reach_test.exs`: from a dependent of `lagrange_resource` (the web kit's suite), `Code.ensure_loaded?(Lagrange.Resource.Test.Invariants)` is true and `assert_laws/2` over a fixture resource with one invariant runs its property. Red on the base: the module is not loaded there. Then move the kit (design D1). Fault-injection plan: keep the kit in `test/support`; S1 fails as not loaded. Oracle: a sweep that skips an invariant whose kit is missing passes S1's run with no property, which S1's draw count catches. {tokens: 30000} {tier: standard}
  Verify: `cd packages/lagrange_test_kit_web && mix test test/lagrange/test_kit/invariants_reach_test.exs` green; red on the base.
- [ ] 1.2 Write testing/FR-1541/S2 first in the same file: a resource whose invariant's check a test transformer strips fails `assert_laws/2` with a shrunk run. Then run `lagrange_resource`'s `test/lagrange/resource/invariants_kit_test.exs` to show the moved kit unchanged. Fault-injection plan: compare the keyed check with itself; S2 passes the stripped resource. {tokens: 20000} {tier: standard}
  Verify: both files green.

## 2. Gates

- [ ] 2.1 Run `mix gatehouse.api --write lagrange_resource`, `mix precommit` and `openspec validate ship-the-invariants-kit-with-the-test-kit --strict`. {no-behavior: gate runs} {tier: standard}
  Verify: each passes.
