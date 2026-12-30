## 1. Hook

- [x] 1.1 Rewrite `testing/FR-1344/S5` and add `testing/FR-1344/S6` in `packages/gatehouse/test/gatehouse/githooks_commit_gate_tree_test.exs` first; S5 red on the base. Then drop the actor condition from the gate in `packages/gatehouse/priv/githooks/pre-commit` and pass a person's unjudged end with a warning. Verify S1 to S6. Oracle: restoring the actor condition fails S5. Verify line: `testing/FR-1344/S5` and `testing/FR-1344/S6` pass in `packages/gatehouse/test/gatehouse/githooks_commit_gate_tree_test.exs`. {after: none} {tokens: 60000}
  Result 2026-12-30: S5 and S6 passed.
  Fault-injection: packages/gatehouse/priv/githooks/pre-commit:143 -- a commit with no actor left the hook before the gate
  Caught-by: packages/gatehouse/test/gatehouse/githooks_commit_gate_tree_test.exs:67 -- FR-1344/S5 and S6 failed, 0/2 passed
  Fault-injection: packages/gatehouse/priv/githooks/pre-commit:330 -- a person's unjudged run refused as an actor's
  Caught-by: packages/gatehouse/test/gatehouse/githooks_commit_gate_tree_test.exs:81 -- FR-1344/S6 failed, 1/2 passed

## 2. Gates

- [x] 2.1 Run `mix precommit` and `openspec validate gate-a-persons-commit --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {after: 1.1} {tokens: 10000}
