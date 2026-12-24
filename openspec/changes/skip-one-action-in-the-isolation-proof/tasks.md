## 1. Skip one action

- [ ] 1.1 Write `testing/FR-1638/S1` first in `packages/lagrange_test_kit/test/lagrange_test_kit/tenant_isolation_selection_test.exs` over a fixture resource with a named read whose policy hides its own row; then apply design D1. Verify S1 and the rest of the file. Fault-injection plan: in `packages/lagrange_test_kit/lib/lagrange_test_kit/tenant_isolation.ex`, `plan/3` ignores the action key; S1 fails on the hidden read. Oracle: an action entry that does not skip the action. {tokens: 20000}

## 2. Gates

- [ ] 2.1 Run `openspec validate skip-one-action-in-the-isolation-proof --strict`, `mix gatehouse.openspec.check` and the lane gate. {no-behavior: gate runs} {tokens: 3000} {tier: standard}
