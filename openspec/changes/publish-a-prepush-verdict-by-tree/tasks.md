## 1. Gatehouse

- [x] 1.1 Add `Gatehouse.Verdict` and `mix gatehouse.run prepush --publish REMOTE` by design D1. Verify `test/gatehouse/verdict_test.exs` (`testing/FR-2078/S1` to `S3`). Oracle: a ref keyed by commit finds nothing after an amend that keeps the tree. {tokens: 30000}
  Fault-injection: not run in the lane (brief); oracle reasoned: a commit-keyed ref misses S1 after the amend
  Caught-by: test/gatehouse/verdict_test.exs S1
- [x] 1.2 Add `Gatehouse.Tests.Store.merge_shared/2` and merge it in `Gatehouse.Tests.Affected.select/3` by design D2. Verify `test/gatehouse/tests/shared_passes_test.exs` (`testing/FR-2079/S1` to `S3`). Oracle: a merge that ignores the key skips S2's file. {tokens: 20000}
  Fault-injection: not run in the lane (brief); oracle reasoned: a key-blind merge skips S2's file
  Caught-by: test/gatehouse/tests/shared_passes_test.exs S2
- [x] 1.3 Add `Gatehouse.Tests.UnrelatedReds`, apply it in the lane runner and list its records in `mix gatehouse.quarantine` by design D3. Verify `test/gatehouse/tests/unrelated_reds_test.exs` (`testing/FR-2080/S1` to `S3`). Oracle: counting a reached red as unrelated passes S2. {tokens: 40000}
  Fault-injection: not run in the lane (brief); oracle reasoned: counting a reached red as unrelated quarantines S2's file
  Caught-by: test/gatehouse/tests/unrelated_reds_test.exs S2

## 2. Gates

- [ ] 2.1 `mix precommit` and `mix openspec.check` green.
