## 1. The hook

- [ ] 1.1 Write `gates/FR-084/S1` and `S2` first in `packages/gatehouse/test/gatehouse/githooks_pre_merge_commit_test.exs`, on a tmp git repository with the hooks path set to the package's `priv/githooks` and a stub `mix` that answers from a file; red on the base. Then add the hook (design D1 to D3) and list it in `Gatehouse.Githooks`. Verify the file. Fault-injection plan: skip the base-branch test; a merge of a branch into another branch refuses in a variant of S2. Second: ignore the exit of the checks; S1 merges. Oracle: a hook that refuses every merge passes S1 and fails S2. {tokens: 35000} {tier: standard}
- [ ] 1.2 Document the hook in `docs/agents/gates.md` and in the orchestrator skill's section on a merge by hand. {no-behavior: docs} {tokens: 4000} {tier: standard}

## 2. Gates

- [ ] 2.1 Run `openspec validate recheck-ids-and-citations-when-a-branch-merges-into-trunk --strict`, `mix openspec.check` and the lane gate. {no-behavior: gate runs} {tokens: 3000} {tier: standard}
