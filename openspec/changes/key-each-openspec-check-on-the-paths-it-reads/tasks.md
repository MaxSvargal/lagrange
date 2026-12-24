## 1. The paths

- [x] 1.1 {no-behavior: measurement} Profile `mix openspec.check --all` on a train's merged tree on the check host with `GATEHOUSE_ACTOR=runner`, and record per step its seconds, its input globs and the modules that read them in design.md Evidence with `MEASURED` and the load. {tokens: 20000} {tier: standard}
- [x] 1.2 Write `gates/FR-085/S1` and `S2` first in `ops/test/openspec_check_verdict_test.exs` with a fixture store and a step whose check sends a message to the test; red on the base, where only two checks have `paths:`. Then add `paths:` or `whole:` to each step of the list (design D1). Verify the file. Fault-injection plan: key the step on the whole tree instead of its `paths:`; S1 reruns. Second: drop `openspec/lessons.tsv` from the paths of `lessons`; S2 does not rerun. Oracle: a check that always runs passes S2 and fails S1. {tokens: 40000} {tier: standard}
  - Fault-injection: keyed `lessons` on `["**"]`, the whole tree, instead of its `paths:`; then dropped `openspec/lessons.tsv` from its `paths:`.
  - Caught-by: `gates/FR-085/S1` failed on the whole-tree key (the step reran); `gates/FR-085/S2` failed with `lessons.tsv` out of the paths (the step did not rerun). `ops/test/openspec_check_verdict_test.exs`: 7 tests, green.
- [x] 1.3 Write `gates/FR-085/S3` first in `packages/gatehouse/test/gatehouse/table_openspec_paths_test.exs`, over a fixture list with one step that declares neither; red on the base. Then add the rule to `Gatehouse.Table` (design D3). Verify the file. Fault-injection plan: check only the gate steps and not the openspec list; S3 passes. Oracle: a rule that fails every step passes S3 and fails the existing table tests. {tokens: 25000} {tier: standard}
  - Fault-injection: left `unbounded/1` out of `Table.check/2`, so only the gate steps were checked and the openspec list was not.
  - Caught-by: `gates/FR-085/S3` failed (and the blank `whole:` test); `packages/gatehouse/test/gatehouse/table_openspec_paths_test.exs`, `table_step_inputs_test.exs`, `table_tier_test.exs`, `brief_tables_test.exs`: 15 tests, green; `mix gates.check` accepts the real list.

## 2. Measure

- [ ] 2.1 {no-behavior: measurement} In the week after 1.2 reaches the trains, compare the median `openspec.check` time of the train logs with the 180.5 s baseline and record it in `docs/agents/measurements.md` as `MEASURED`. {tokens: 8000} {tier: standard}

## 3. Gates

- [ ] 3.1 Run `openspec validate key-each-openspec-check-on-the-paths-it-reads --strict`, `mix openspec.check` and the lane gate. {no-behavior: gate runs} {tokens: 3000} {tier: standard}
