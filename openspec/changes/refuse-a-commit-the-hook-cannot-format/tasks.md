## 1. Refuse the file

- [ ] 1.1 Rewrite the test at `packages/gatehouse/test/gatehouse/githooks_pre_commit_test.exs:162` as `verification/FR-1101/S4` first; red on the base, which commits the file. Then replace the commit-as-is branch of `packages/gatehouse/priv/githooks/pre-commit` with the refusal of design D1 and D2, and add `pre_commit.formatter_unloaded` to `packages/gatehouse/priv/refusal_fixes.tsv` and to the key list of `commit_msg_repair_test.exs`. Verify S1 to S4, the no-compile tests of `format-a-commit-without-compiling-the-dev-env` and `verification/FR-1290`'s tests. Oracle: a hook that runs `mix compile` before it refuses creates `_build` and fails S4; a hook that exits 0 after the note fails S4. {protected path: the hook edit waits for a person or the orchestrator} {tier: standard}

## 2. Gates

- [ ] 2.1 Run `mix precommit` and `openspec validate refuse-a-commit-the-hook-cannot-format --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {tier: standard}
