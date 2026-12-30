## 1. Lookup by tree (`gates/FR-066`)

- [x] 1.1 Write `gates/FR-066/S1` first in `packages/gatehouse/test/gatehouse/githooks_pre_push_tree_test.exs` with a git fixture, a verdict line for the head's tree and a stub `mix` that records calls; red on the base. Then add `mix gatehouse.passed openspec.check SHA...` (design D2) and call it from the hook's non-trunk branch (design D1). Verify the new test and `githooks_test.exs`. Oracle: keying on the working-tree hash fails S1. {tokens: 35000}
  Verified: `githooks_pre_push_tree_test.exs` 2/2 (red on the base, 0/2), `push_record_test.exs` and `githooks_test.exs` green, 14 tests; `mix compile --warnings-as-errors` at the root clean.
  Fault-injection: packages/gatehouse/lib/mix/tasks/gatehouse.passed.ex -- the lookup keyed on `Gatehouse.Gates.tree_hash(root)`, the working tree, instead of the pushed commit's tree
  Caught-by: packages/gatehouse/test/gatehouse/githooks_pre_push_tree_test.exs:80 -- "a pushed tree with a green verdict of this build is not checked" (the check ran)

## 2. Retry a bare failure

- [x] 2.1 Write `gates/FR-066/S2` and `S3` first in the same file with a stub check script; red on the base. Then add the one retry (design D3). Verify the file. Oracle: retrying after a finding fails S3. {tokens: 25000}
  Withdrawn by SCR-001: `gates/FR-1998` replaced the retry; the record below is of the build of 2026-12-05.
  Verified: `githooks_pre_push_tree_test.exs` 5/5 (S2's two tests red on the base hook, 3/5), `push_record_test.exs` and `githooks_test.exs` green, 17 tests.
  Fault-injection: packages/gatehouse/priv/githooks/pre-push -- the finding test removed, so every non-zero run was retried
  Caught-by: packages/gatehouse/test/gatehouse/githooks_pre_push_tree_test.exs:139 -- "a check that printed a finding fails the push after one run" (the push went on after the retry)

## 3. Gates

- [x] 3.1 {no-behavior: gate runs; no logic} Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate check-a-pushed-tree-once-and-retry-a-bare-failure --strict`. Verify each exits 0. {tokens: 10000}
  Lane run (2026-12-05, Mac): `openspec validate ... --strict` valid; `mix gatehouse.openspec.ids` 0 collisions; `mix gatehouse.openspec.check` exit 0 (warnings from the base only); `mix compile --warnings-as-errors` clean. `mix precommit` left to the orchestrator at landing.
  Orchestrator landing 2026-12-05 on 3846b19092 (with the pushed-tree and watch-views lanes merged): `mix precommit` exit 0, `mix openspec.check` exit 0, `mix gatehouse.openspec.ids` 0 collisions.
