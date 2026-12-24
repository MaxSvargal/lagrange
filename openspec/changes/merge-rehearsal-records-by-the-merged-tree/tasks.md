## 1. The driver

- [ ] 1.1 Write `coding-loop/FR-961/S1` to `S3` and `S5` first in `packages/gatehouse/test/gatehouse/merge_drivers_record_test.exs` over real repositories in a temp dir whose `.gitattributes` declares `merge=record record-tree=lib`; S1 to S3 are red on the base, whose merge conflicts. Then add `Gatehouse.MergeDrivers.Record`, `priv/record_merge.exs` and the `merge.record` rows of `Gatehouse.MergeDrivers.config/1`. Fault-injection plan: register the driver under another name (the base; caught by S1, S2, S3, S5); keep ours always (caught by S1 and S2); take `HEAD`'s subtree as the merged one (caught by S1 and S2). Oracle: a driver that keeps theirs always passes S1 and fails S2 and S3. {tokens: 40000} {tier: standard}
  Verify: `cd packages/gatehouse && MIX_DEPS_PATH=../../deps mix test test/gatehouse/merge_drivers_record_test.exs test/gatehouse/merge_drivers_test.exs` green.

## 2. The rule

- [ ] 2.1 After 1.1, write `coding-loop/FR-961/S4` first in `ops/test/loop_rehearsal_record_merge_test.exs`, reading the `rehearsal.txt` lines of the repository's own `.gitattributes`; red on the base, which has none. Then add the two lines to `.gitattributes` and the `merge.record` rows to the root `mix setup`. Fault-injection plan: drop the lines (caught by S4); a driver that keeps theirs always (caught by S4, the train that rehearsed again). {tokens: 20000} {tier: standard}
  Verify: `cd ops && mix test test/loop_rehearsal_record_merge_test.exs test/loop_rehearsal_pending_test.exs` green.

## 3. Gates

- [ ] 3.1 Run `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate merge-rehearsal-records-by-the-merged-tree --strict`, and the 178 precommit gate. Verify that each exits 0. {tokens: 10000} {no-behavior: gate runs; no logic} {tier: standard}
