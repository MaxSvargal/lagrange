## 1. Keep unrecorded items apart (`testing/FR-1605`)

- [x] 1.1 Test first: `testing/FR-1605/S1` to `S3` in `packages/gatehouse/test/gatehouse/tests/unrecorded_item_test.exs`, calling `Gatehouse.Tests.ItemMerge.merge/2` with items whose `check.files` and `check.missing` are set, and the report line through the step report's plan. S1 and S3 are red on the base, which merges them. Then split `pack/2` in `packages/gatehouse/lib/gatehouse/tests/item_merge.ex` by design D1 and print the count (D2). Verify: `mix test test/gatehouse/tests/unrecorded_item_test.exs test/gatehouse/tests/small_item_merge_test.exs` in packages/gatehouse on 178 through the lane gate. Fault-injection plan: drop the unrecorded split, so S1 yields one item and fails. Second: compare the group's `missing` list instead of the item's files; S3 merges the mixed item with the unrecorded one and fails. Third: treat an item with any unrecorded file as unrecorded; S2 and S3 fail. Oracle: nine items of 6 s with no record that merge into one fail S1.
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/item_merge.ex -- dropped the unrecorded split from `pack/2`, so items below the floor merge whatever their records.
  Caught-by: packages/gatehouse/test/gatehouse/tests/unrecorded_item_test.exs -- `testing/FR-1605/S1` (one item, no unrecorded line) and `S3` (the two items merge).

## 2. The fallback is a setting (`testing/FR-1606`)

- [x] 2.1 Test first: `testing/FR-1606/S1` to `S4` in `packages/gatehouse/test/gatehouse/tests/fallback_test_ms_test.exs`, with a temporary store and a temporary project root for `Settings.get/1`. S1 and S4 are red on the base. Then add `fallback_test_ms: 100` to the three places of `packages/gatehouse/lib/gatehouse/tests/settings.ex`, check it there, give `Prediction.per_test/3` the value and pass `settings.fallback_test_ms` from `packages/gatehouse/lib/gatehouse/tests/lanes.ex` (design D3). Verify: `mix test test/gatehouse/tests/fallback_test_ms_test.exs test/gatehouse/tests/prediction_test.exs test/gatehouse/tests/settings_test.exs` in packages/gatehouse on 178 through the lane gate. Fault-injection plan: keep `@fallback_test_ms 100` in the median fallback; S1 counts 400 ms and fails. Second: fall back to the setting before the recorded median; S3 counts 4500 ms and fails. Third: accept 0 in the check; S4 fails. Oracle: the RESHER setting of 1500 gives 6000 ms for four tests, not 400 ms.
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/prediction.ex -- the store fallback of `per_test/3` kept the constant 100.
  Caught-by: packages/gatehouse/test/gatehouse/tests/fallback_test_ms_test.exs -- `testing/FR-1606/S1` (400 ms, not 6000 ms).

## 3. Gates

- [ ] 3.1 Run `mix openspec.check`, `mix gatehouse.openspec.ids`, `openspec validate keep-unrecorded-test-files-out-of-merged-items-and-set-their-fallback-time --strict` and one 178 `lagrange-lane-gate lagrange precommit`. Verify that each exits 0. {no-behavior: gate runs} {tier: standard}
