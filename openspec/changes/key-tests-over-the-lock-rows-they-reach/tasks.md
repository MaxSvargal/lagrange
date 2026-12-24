## 1. Measure the churn and the reach

- [ ] 1.1 Run `mix gatehouse.globals` (task 2.3 adds it; until then, a one-off script in the scratchpad over `git log --since=30.days`) and record in design.md Context, as `MEASURED <date>`, for each of the eight globals: commits in 30 days and tests re-keyed. Done when design.md holds all eight rows and the decision of Decision 7 about which globals earn a scope. {tier: standard}
  {no-behavior: a measurement; no logic}
- [ ] 1.2 After group 2, replay the last 41 non-merge commits that touched `mix.lock` with the slice on and off, and record in design.md Decision 2, as `MEASURED <date>`, for each commit: the rows it changed, the tests re-keyed under the whole lock and under the slice. Add one line to `docs/agents/measurements.md`. Done when the table is in design.md with its median and its worst case, and the median under the slice is lower. If it is not, say so and stop. Needs a quiet machine; it runs no test. {tier: standard}
  {no-behavior: a measurement; no logic}

## 2. The slice (`testing/FR-1095`, `testing/FR-1096`)

- [ ] 2.1 Write `testing/FR-1095/S1` to `S4` and `testing/FR-1096/S1` to `S5` first over fixture repositories, then add `Gatehouse.Tests.LockSlice` (`rows/1`, `package_deps/2`, `reach/3`, `digest/2`) as Decisions 1 to 3 describe, and replace the `mix.lock` global in the key with the slice behind `GATEHOUSE_LOCK_SLICE=off`. Done when `lock_slice_test.exs` and `lock_reach_test.exs` grade their scenarios green and the existing `closure_test.exs` still passes with the slice off. Oracle: a slice that hashes the file passes S2 and fails S1 and S4; a reach that follows only declared names and not lock rows passes S2 and fails S3. {tier: standard}
- [ ] 2.2 Write `testing/FR-1095/S5` first, then make `mix gatehouse.affected` read the base lock and select by changed rows, with `--explain` and the cause `mix.lock: <name>`. Done when `lock_affected_test.exs` grades S5 green and `affected_test.exs` still passes. Oracle: a selection that still treats `mix.lock` as a global passes with every package selected and fails S5. {tier: standard}
- [ ] 2.3 Write `testing/FR-1096/S6` first, then add the `lock_reach` gate step with an injected `mix deps` runner. Done when `lock_reach_agreement_test.exs` grades S6 green, `mix gates.check` finds the step and `mix precommit` runs it clean on this repository. {tier: standard}
- [ ] 2.4 Write the lines for `docs/agents/gates.md` and `docs/agents/testing-tiers.md`: how a key covers the lock, `GATEHOUSE_LOCK_SLICE` and `--explain`. Done when `rg -n "GATEHOUSE_LOCK_SLICE" docs/agents` finds them and `mix docs.rules` passes. {tier: standard}

## 3. Measure, then make the slice the default

- [ ] 3.1 With the orchestrator's go-ahead, make a one-row change to `mix.lock` on a scratch branch (a patch bump) and run `mix prepush` twice from a warm store, once with `GATEHOUSE_LOCK_SLICE=off` and once on. Record in design.md Decision 8, as `MEASURED <date>`, the tests selected and the wall time of each, and the host and load. Add the line to `docs/agents/measurements.md`. Done when design.md holds both and the slice run selected fewer tests. Needs a heavy run. {tier: standard}
  {no-behavior: a measurement; no logic}
- [ ] 3.2 Make the slice the default and keep `GATEHOUSE_LOCK_SLICE=off` as the way back. Done when `closure_test.exs` grades the default as the slice and `mix precommit` passes. {tier: standard}
  {no-behavior: a default flip; the logic is tested in group 2}
- [ ] 3.3 After the landing, watch the next three full runs of `block-the-next-landing-on-a-red-full-run` that follow a lock change, and record in design.md whether any test failed that the slice had left unselected. Done when design.md holds the three results; a failure opens a change that widens the reach and turns the default off. {tier: standard}
  {no-behavior: an observation after landing}

## 4. Globals with a scope (`testing/FR-1097`), only for globals task 1.1 chose

- [ ] 4.1 Write `testing/FR-1097/S1` and `S2` and `S5` first, then add `mix gatehouse.globals`, the `scopes:` key in `Gatehouse.Tests.Settings` and the scoped branch in `Closure.affected_in/3`. Done when `global_scope_test.exs` grades S1, S2 and S5 green. Oracle: a scope that is read but never applied passes S5 and fails S2. {tier: standard}
- [ ] 4.2 Write `testing/FR-1097/S3` and `S4` first, then add `ops/baselines/globals_scope.tsv`, its gate step and the replay used by the full run. Done when `global_scope_replay_test.exs` grades S3 and S4 green over a fixture tree with fake test runs, and `Ops.FullRun` of `block-the-next-landing-on-a-red-full-run` calls the replay. Needs that change's task 2.1. {tier: standard}
- [ ] 4.3 For each global task 1.1 chose, add the scope, the fault patch and the row, and run the replay once on the server. Done when the row's `failed_outside` reads 0 from the replay and `mix gatehouse.globals` shows the smaller re-key count. If task 1.1 chose none, say so in design.md and tick this task with that line.

## 5. Land

- [ ] 5.1 Land the branch through the landing queue. Done when the landing log shows `mix prepush` green, and the next full run on `main` is green or `warned`. {tier: standard}
  {no-behavior: a landing}

## 6. Gates

- [ ] 6.1 Run `mix precommit`, `mix openspec.check` and `openspec validate key-tests-over-the-lock-rows-they-reach --strict`; verify each exits 0. {tier: standard}
  {no-behavior: gate runs; no logic}
