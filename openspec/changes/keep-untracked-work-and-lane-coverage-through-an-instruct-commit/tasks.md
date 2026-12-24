## 1. The instruct commit leaves the worktree alone (`verification/FR-9157`)

- [ ] 1.1 Write `verification/FR-9157/S1` and `S2` in `packages/gatehouse/test/gatehouse/instruct_worktree_test.exs`, reproducing the loss of an untracked file; then make `Gatehouse.Instruct.record/4` commit the index without any command that rewrites the worktree. {tokens: 30000} {tier: standard}
  Fault-injection: packages/gatehouse/lib/gatehouse/instruct.ex -- run `git read-tree -u --reset` after the commit.
  Caught-by: packages/gatehouse/test/gatehouse/instruct_worktree_test.exs -- `verification/FR-9157/S1` (`new.ex` is gone).
  Verify: `cd packages/gatehouse && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/instruct_worktree_test.exs` green.

## 2. An instruction covers its file for the lane (`verification/FR-9158`)

- [ ] 2.1 Write `verification/FR-9158/S1` and `S2` in `packages/gatehouse/test/gatehouse/test_integrity_instruction_test.exs`; then make `test_integrity` judge a covered file from the instruction commit's version. {after: 1.1} {tokens: 30000} {tier: standard}
  Fault-injection: packages/gatehouse/lib/gatehouse/source_rules/test_integrity.ex -- diff a covered file from the lane base again.
  Caught-by: packages/gatehouse/test/gatehouse/test_integrity_instruction_test.exs -- `verification/FR-9158/S1` (a finding appears).
  Verify: `cd packages/gatehouse && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/test_integrity_instruction_test.exs` green.

## 3. Gates

- [ ] 3.1 {no-behavior: gate runs; no logic} Run `mix openspec.check`, `openspec validate keep-untracked-work-and-lane-coverage-through-an-instruct-commit --strict` and the lane's precommit gate. Verify each exits 0. {tokens: 8000} {tier: standard}
