## 1. The hook's variables

- [ ] 1.1 Write `testing/FR-12280/S1` and `S2` first in `packages/gatehouse/test/gatehouse/githooks_commit_gate_tree_test.exs`, then remove the variables of the hook before the first step in `packages/gatehouse/lib/gatehouse/commit_gate.ex`. {tokens: 15000} {tier: standard}
  Verify: `cd packages/gatehouse && mix test test/gatehouse/githooks_commit_gate_tree_test.exs` is green.
