## 1. The hook's variables

- [x] 1.1 Write `testing/FR-12280/S1` and `S2` first in `packages/gatehouse/test/gatehouse/githooks_commit_gate_tree_test.exs`, then remove the variables of the hook before the first step in `packages/gatehouse/lib/gatehouse/commit_gate.ex`. {tokens: 15000} {tier: standard}
  Verify: `cd packages/gatehouse && mix test test/gatehouse/githooks_commit_gate_tree_test.exs` is green.
  Fault-injection: packages/gatehouse/lib/gatehouse/commit_gate.ex:165 -- the variables of the hook are not removed before the first step
  Caught-by: packages/gatehouse/test/gatehouse/githooks_commit_gate_tree_test.exs:109 -- a step in the checkout sees none of the variables of the hook
