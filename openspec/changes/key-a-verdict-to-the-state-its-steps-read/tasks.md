## 1. The verdict scope (`gates/FR-1593`)

- [ ] 1.1 Write `gates/FR-1593/S1` and `S2` in `packages/gatehouse/test/gatehouse/verdict_worktree_state_test.exs`; then add the `reads:` field, mark the steps that read the worktree, record `scope: worktree` on a red they alone caused, and make `CommitGate` run the gate again on such a verdict. {tokens: 40000} {tier: standard}
  Fault-injection: packages/gatehouse/lib/gatehouse/commit_gate.ex -- refuse on a `worktree` red like any red.
  Caught-by: packages/gatehouse/test/gatehouse/verdict_worktree_state_test.exs -- `gates/FR-1593/S1` (the commit is refused).
  Verify: `cd packages/gatehouse && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/verdict_worktree_state_test.exs` green.

## 2. Gates

- [ ] 2.1 {no-behavior: gate runs; no logic} Run `mix openspec.check`, `openspec validate key-a-verdict-to-the-state-its-steps-read --strict` and the lane's precommit gate. Verify each exits 0. {tokens: 8000} {tier: standard}
