## 1. Gatehouse

- [x] 1.1 Add `Gatehouse.Verdict` and `mix gatehouse.run prepush --publish REMOTE` by design D1. Verify `test/gatehouse/verdict_test.exs` (`testing/FR-2078/S1` to `S3`). Oracle: a ref keyed by commit finds nothing after an amend that keeps the tree. {tokens: 30000}
  Fault-injection: packages/gatehouse/lib/gatehouse/verdict.ex:15 -- key the ref by commit instead of tree (reasoned, not run in the lane per brief)
  Caught-by: packages/gatehouse/test/gatehouse/verdict_test.exs:40 -- S1 finds no verdict after the amend
- [x] 1.2 Add `Gatehouse.Tests.Store.merge_shared/2` and merge it in `Gatehouse.Tests.Affected.select/3` by design D2. Verify `test/gatehouse/tests/shared_passes_test.exs` (`testing/FR-2079/S1` to `S3`). Oracle: a merge that ignores the key skips S2's file. {tokens: 20000}
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/store.ex:313 -- merge every shared key without the key check (reasoned, not run in the lane per brief)
  Caught-by: packages/gatehouse/test/gatehouse/tests/shared_passes_test.exs:57 -- S2 no longer selects the moved file
- [x] 1.3 Add `Gatehouse.Tests.UnrelatedReds`, apply it in the lane runner and list its records in `mix gatehouse.quarantine` by design D3. Verify `test/gatehouse/tests/unrelated_reds_test.exs` (`testing/FR-2080/S1` to `S3`). Oracle: counting a reached red as unrelated passes S2. {tokens: 40000}
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/unrelated_reds.ex:40 -- drop the reached clause so a reached red counts as unrelated (reasoned, not run in the lane per brief)
  Caught-by: packages/gatehouse/test/gatehouse/tests/unrelated_reds_test.exs:37 -- S2 sees the reached file quarantined

## 2. Gates

- [x] 2.1 {no-behavior: gate runs; no logic} `mix precommit` and `mix openspec.check` green.
