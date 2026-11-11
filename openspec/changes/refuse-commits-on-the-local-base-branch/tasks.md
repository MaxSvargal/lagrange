## 1. The hook

- [x] 1.1 Write `verification/FR-1003/S9` and `S10` first in `packages/gatehouse/test/gatehouse/base_branch_commit_test.exs`, over a fixture repository whose current branch is `main`; red while the hook allows the commit. Then make `packages/gatehouse/priv/githooks/pre-commit` refuse a commit on the base branch for any actor but the person, and pass a merge commit of `mix lagrange.land` (it runs as the orchestrator with `MERGE_HEAD` present). Verify with `cd packages/gatehouse && MIX_DEPS_PATH=../../deps mix test test/gatehouse/base_branch_commit_test.exs`. Fault-injection plan: drop the `MERGE_HEAD` exemption; S9 fails because the land merge is refused. Oracle: a hook that refuses every commit on `main` passes S8 and fails S9's land merge. {tokens: 25000}
  Fault-injection: packages/gatehouse/priv/githooks/pre-commit -- the MERGE_HEAD exemption dropped
  Caught-by: packages/gatehouse/test/gatehouse/base_branch_commit_test.exs -- verification/FR-1003/S10 land merge refused

## 2. The lane start

- [x] 2.1 Write `verification/FR-1186/S1` and `S2` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/lane_new_base_test.exs`; red while the default is the literal `origin/main`. Then make `Gatehouse.OpenSpec.LaneNew` resolve the default base to `BASE@{upstream}` when it exists, else the local base. Verify with `cd packages/gatehouse_openspec && MIX_DEPS_PATH=../../deps mix test test/gatehouse/open_spec/lane_new_base_test.exs`. Fault-injection plan: always take the local base; S1 fails because the lane starts 53 commits behind. Oracle: a default that hard-codes `origin/main` passes S1 and fails S2 on a repository with no upstream. {tokens: 20000}
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/lane_new.ex -- the default base hard-coded to origin/main
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/lane_new_base_test.exs -- verification/FR-1186/S2 no upstream
