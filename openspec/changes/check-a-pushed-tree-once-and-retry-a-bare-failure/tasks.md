## 1. Lookup by tree (`gates/FR-066`)

- [ ] 1.1 Write `gates/FR-066/S1` first in `packages/gatehouse/test/gatehouse/githooks_pre_push_tree_test.exs` with a git fixture, a verdict line for the head's tree and a stub `mix` that records calls; red on the base. Then add `mix gatehouse.passed openspec.check SHA...` (design D2) and call it from the hook's non-trunk branch (design D1). Verify the new test and `githooks_test.exs`. Oracle: keying on the working-tree hash fails S1. {tokens: 35000}

## 2. Retry a bare failure

- [ ] 2.1 Write `gates/FR-066/S2` and `S3` first in the same file with a stub check script; red on the base. Then add the one retry (design D3). Verify the file. Oracle: retrying after a finding fails S3. {tokens: 25000}

## 3. Gates

- [ ] 3.1 {no-behavior: gate runs; no logic} Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate check-a-pushed-tree-once-and-retry-a-bare-failure --strict`. Verify each exits 0. {tokens: 10000}
