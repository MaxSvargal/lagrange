## 1. Measure the start (`testing/FR-1332`)

- [x] 1.1 Write `testing/FR-1332/S3` and `S4` first in `packages/gatehouse/test/gatehouse/tests/boot_overhead_test.exs`: a stub step whose three lanes print "Finished in" lines for known walls; red with no overhead row and no report line. Then record each lane's wall less ExUnit time in `Gatehouse.Tests.Store` and print it with the count under 10 s in `Gatehouse.Tests.SerialReport`. Verify S3, S4 and `serial_report_test.exs`. Oracle: using the ExUnit time as the overhead gives 40 s for the second item. {tokens: 40000}
  Verify: `mix test test/gatehouse/tests/boot_overhead_test.exs test/gatehouse/tests/lanes_test.exs test/gatehouse/tests/settings_test.exs test/gatehouse/tests/serial_report_test.exs` in packages/gatehouse, 34 passed; S3 and S4 red before `Gatehouse.Tests.StartOverhead` (module missing). The report lines live in `StartOverhead.finish/2` (called from `Lanes` after `check_predictions/1`), not in `SerialReport`, so `Lanes` gains two sends and one call; S4 also reads `merge_floor:` through `Settings`.
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/start_overhead.ex -- `finish/2` records the ExUnit time as the overhead
  Caught-by: packages/gatehouse/test/gatehouse/tests/boot_overhead_test.exs:21 -- "S3: the report prints each item's overhead and the items under 10 s" reads 3.0, 40.0 and 5.0 s
- [x] 1.2 Write `testing/FR-1332/S1` and `S2` first in the same file with recorded overheads; then add the floor reader (`merge_floor:` key in `Gatehouse.Tests.Settings`, median of five, bounds 10 and 60, the `item_floor` seconds with no row). Verify S1, S2, `settings_test.exs`. Oracle: the mean instead of the median gives 30 s for S1's first directory. {tokens: 35000}
  Verify: `mix test test/gatehouse/tests/boot_overhead_test.exs test/gatehouse/tests/settings_test.exs` in packages/gatehouse, 4 passed in the first file. The floor reader and the `merge_floor:` key were already written under 1.1 (S4 needs them), so S1 and S2 were green on arrival; their proof is the fault injection below, which turns 3 of 4 red.
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/start_overhead.ex -- `floor_ms/3` adds 3 s to the median before the factor
  Caught-by: packages/gatehouse/test/gatehouse/tests/boot_overhead_test.exs:57 -- "S1: the floor follows the measured start" reads 50 s, not 20 s (and :68 S2, :47 S4)

## 2. Merge small items (`testing/FR-1331`)

- [x] 2.1 After 1.2, write `testing/FR-1331/S1`, `S3` and `S4` first in `packages/gatehouse/test/gatehouse/tests/small_item_merge_test.exs` with a table of fake lanes (as `item_floor_test.exs`); then add the merge to `Gatehouse.Tests.Lanes.affected_lanes/4` (design D1). Verify S1, S3, S4, `item_floor_test.exs` and `risk_order_test.exs`. Oracle: grouping by directory only merges a machine-global file with a pooled one in S3. {tokens: 60000}
  Verify: `mix test test/gatehouse/tests/small_item_merge_test.exs test/gatehouse/tests/item_floor_test.exs test/gatehouse/tests/risk_order_test.exs` in packages/gatehouse, all green. `Gatehouse.Tests.ItemMerge` is the merge (a new file, so `lanes.ex` gains one call, the alias and three check fields in `items/3`); `affected_lanes/4` calls it with the floor of `StartOverhead.floor_ms/3`. The S4 and S5 cases of the test file are written here with S1 and S3 because the tests share a project fixture; S2 (failure names its own rank) stays with 2.2. `risk_order_test.exs` S1 and S3 gave their files 0 or 1 to 9 s of recorded time, so the new merge made them one item; they now record 30 s or more per file, which keeps what they prove (the failed file, and the nearer file, start first) and is a Test-Rewrite. `lanes_one_compile_test.exs` S3 fails here on its consolidated-beams assert with the `MIX_BUILD_PATH` of this worktree's run and does not touch the queue builder.
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/item_merge.ex -- `group_key/1` ignores the directory, so a merged item holds files of two directories
  Caught-by: packages/gatehouse/test/gatehouse/tests/small_item_merge_test.exs:75 -- "S3: what must not merge stays apart" reads 3 items, not 4 (and :94 S4 catches a bin over the floor, :110 S5 a merged item run at its highest rank)

- [ ] 2.2 After 2.1, write `testing/FR-1331/S2` and `S5` first in the same file and `red_stop_test.exs`; then carry the file ranks in the item check and name the file's own rank in the failure line (design D2). Verify S2, S5 and the existing red-stop and lane tests. Oracle: naming the item's rank prints rank 1 for the r3 file in S2. {tokens: 45000}
  Verify: -
  Fault-injection: -
  Caught-by: -

## 3. Gates

- [ ] 3.1 {no-behavior: gate runs; no logic} Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate run-small-test-items-of-a-directory-in-one-beam --strict`. Verify each exits 0. {tokens: 15000}

## 4. Measure

- [ ] 4.1 {no-behavior: measurement} After 2.2 reaches the Mac, read the per-item overhead lines of three `affected` runs: items under 10 s of ExUnit time, the tail after the last item of 10 s or more, and the overhead median per directory; oracle: at most 8 small items and a tail under 60 s, and the 10x floor within bounds; `MEASURED <date>` in `docs/agents/measurements.md`. If the median overhead differs from the 10x rule's basis, set the factor from it. {tokens: 15000}
