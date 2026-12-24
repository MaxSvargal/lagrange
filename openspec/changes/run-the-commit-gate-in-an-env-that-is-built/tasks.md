## 1. The gate's env (`testing/FR-2072`)

- [ ] 1.1 Write `testing/FR-2072/S1` and `S2` in a new `packages/gatehouse/test/gatehouse/githooks_commit_gate_env_test.exs` on `Gatehouse.Tests.CommitGateFixture`, with a stand-in `mix` as in `githooks_commit_gate_no_deps_test.exs`; then run the hook's gate subshell with `export MIX_ENV=test` in place of unsetting `MIX_ENV`. {tokens: 15000} {tier: standard}
  Fault-injection: packages/gatehouse/priv/githooks/pre-commit -- keep `MIX_ENV` unset; set it only when the committer's is empty.
  Caught-by: packages/gatehouse/test/gatehouse/githooks_commit_gate_env_test.exs -- `testing/FR-2072/S1` (an empty env recorded) and `testing/FR-2072/S2` (`dev` recorded).
  Verify: `cd packages/gatehouse && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/githooks_commit_gate_env_test.exs test/gatehouse/githooks_pre_commit_test.exs` green.
- [ ] 1.2 {no-behavior: docs} Drop the `MIX_ENV=test` prefix on `git commit` from the `lagrange-lane-protocol` skill and the lane brief template. Verify `git grep -n "MIX_ENV=test mise exec -- git commit"` finds no brief or skill. {after: 1.1} {tokens: 4000} {tier: standard}

## 2. Gates

- [ ] 2.1 {no-behavior: gate runs; no logic} Run `mix openspec.check`, `openspec validate run-the-commit-gate-in-an-env-that-is-built --strict` and the lane's precommit gate. Verify each exits 0. {tokens: 8000} {tier: standard}
