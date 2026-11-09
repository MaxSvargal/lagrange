## 1. A merge of the base

- [x] 1.1 Write `verification/FR-1002/S7` and `S8` first in `packages/gatehouse/test/gatehouse/source_rules/test_integrity_test.exs` over a `GitFixture` repository with an uncommitted `git merge --no-commit main`; both are red on `main`, where S7 reads "3 assertion lines removed and 1 added" and S8 "4 removed and 1 added". Then fork from HEAD and `MERGE_HEAD` together in `Gatehouse.Base.fork/2` (design D1). Verify S7, S8 and the rest of `test_integrity_test.exs`.
  Fault-injection: packages/gatehouse/lib/gatehouse/base.ex -- `heads/1` returns `["HEAD"]` during a merge (the code on `main`)
  Caught-by: packages/gatehouse/test/gatehouse/source_rules/test_integrity_test.exs:167 -- "the base's own test rewrite is not the agent's"
  Caught-by: packages/gatehouse/test/gatehouse/source_rules/test_integrity_test.exs:172 -- "an assertion the merge drops from the base's side still blocks"

## 2. A base diverged from its upstream

- [x] 2.1 Write `verification/FR-1003/S7` first in `packages/gatehouse/test/gatehouse/base_ref_test.exs`, red on `main`, where `Base.changes(dir, "main")` lists `lib/landed.ex`. Then take the nearer of the ref's and the upstream's fork in `Gatehouse.Base.fork/2` (design D2). Verify S7, `verification/FR-1003/S6` and the rest of `base_ref_test.exs`.
  Fault-injection: packages/gatehouse/lib/gatehouse/base.ex -- `nearer/4` asks `--is-ancestor other fork`, so the farther fork wins
  Caught-by: packages/gatehouse/test/gatehouse/base_ref_test.exs:136 -- "leaves out the upstream's commits when the ref diverged from it"

## 3. Approvals on the lane

- [x] 3.1 Write `verification/FR-1177/S1` in `packages/gatehouse_openspec/test/gatehouse/open_spec/status_agent_test.exs`: a lane commit carrying the approve command's trailers still reads as the agent's approval. Green on `main`; it pins design D3 against a fix that trusts a forgeable marker. Verify S1 and the rest of `status_agent_test.exs`.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/status.ex -- `approvals/3` skips a change whose last commit to its `.openspec.yaml` carries `Approved-By:`
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/status_agent_test.exs:38 -- "an approval commit carrying the approve command's trailers is still the agent's"

## 4. Gates

- [x] 4.1 Run `mix precommit`, `mix openspec.check` and `openspec validate stop-reading-main-s-commits-as-the-lane-s-diff --strict`. Verify each exits 0. {no-behavior: gate runs; no logic}
