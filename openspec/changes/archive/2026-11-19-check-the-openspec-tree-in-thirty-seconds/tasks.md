## 1. Glob refs in memory

- [x] 1.1 Write `gates/FR-029/S1` to `S3` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/spec_refs_test.exs` with a temporary git repository; S2 is red on the base, where `Path.wildcard/1` finds the untracked file. Then match glob refs against the tracked set (design D1) and resolve each distinct ref and baseline row once (design D2). Verify S1 to S3, the existing `spec_refs_test.exs` cases, and that the 34 glob refs of `main` resolve as before. Oracle: a matcher that lets `*` match a leading dot passes S1 and S2 and fails S3; one that keeps `Path.wildcard/1` fails S2. {tokens: 60000}
  - Verified: `spec_refs_test.exs` 10 tests pass, S2 and the nested-checkout guard red on the base; the 47 distinct glob refs of the specs and changes of `main` resolve as `Path.wildcard/1` resolved them, in 63 ms.
  - Fault-injection: a wildcard at a segment start allowed to match a leading dot.
  - Caught-by: `gates/FR-029/S3` "a wildcard does not match a dot file" in `spec_refs_test.exs` (1 of 10 fails).

## 2. Step budgets

- [x] 2.1 Write `gates/FR-027/S1` to `S3` first in `packages/gatehouse/test/gatehouse/gates_budget_test.exs` with stub steps of set durations; S1 is red on the base, which has no `budget_s`. Then add `budget_s` to `Gatehouse.Step` and `Gatehouse.Gates.run/2` and print the lines of design D5. Verify S1 to S3 and `gates_test.exs` and `gates_outcome_test.exs`. Oracle: a budget check that flips the step to `:warned` fails S1; one that sums step seconds instead of the run's span fails S3 for steps side by side. {tokens: 50000}
  - Verified: `gates_budget_test.exs` S1 to S3 pass, with `gates_test.exs` and `gates_outcome_test.exs` (33 tests).
  - Fault-injection: the budget comparison made always true, so every budgeted step and run prints a `budget:` line.
  - Caught-by: `gates/FR-027/S2` "a step within its budget, or with none, is silent" in `gates_budget_test.exs` (1 of 3 fails).

## 3. openspec.check within its budget

- [x] 3.1 Profile `mix openspec.check --all` on `main` under load: every step over 2 s and each phase outside the steps of design D6, and record the table in this design's Evidence with `MEASURED` and the load. {no-behavior: a measurement} {tokens: 40000}
  - Verified: the profile table and the file-system call counts per step are in design.md, Evidence, MEASURED 2026-11-17 at load 30 to 53.
- [x] 3.2 After 2.1, write `gates/FR-028/S1` first in `ops/test/openspec_check_budget_test.exs` and `gates/FR-028/S2` in `packages/gatehouse_openspec/test/gatehouse/open_spec/shared_inputs_test.exs`; both are red on the base. Then give the `openspec_check` steps their budgets and `after: []` (design D4) and share the tree, the tracked set and the definitions through one memo per run (design D3). Verify S1, S2 and that `mix openspec.check --all` reports the same findings as before on `main`. Oracle: a memo per step instead of per run fails S2; a step left with `after: nil` fails S1. {tokens: 80000}
  - Verified: `openspec_check_budget_test.exs` and `shared_inputs_test.exs` pass; `mix openspec.check --all` reports the findings of the base: only `spec bytes` warns, on three specs this change does not touch.
  - Fault-injection: `spec_check` steps given `after: nil`; separately, `once` removed from `Gatehouse.OpenSpec.ScenarioLinks` definitions.
  - Caught-by: `gates/FR-028/S1` in `openspec_check_budget_test.exs` (1 of 1 fails); `gates/FR-028/S2` in `shared_inputs_test.exs` (1 of 1 fails).
- [x] 3.3 After 3.1 and 3.2, fix each part the profile shows keeping a step over 5 s or the run over 30 s, starting with the largest. Verify each fix with the same findings on `main` before and after, and the tests of the module it touches. Oracle: the finding sets of `mix openspec.check --all` before and after differ only as `gates/FR-029/S2` allows. {tokens: 120000}
  - Verified: the fixes in design.md, Evidence, largest first; the finding sets before and after are the same. `archive_binaries_test.exs` 4 tests, `source_cache_test.exs` 5, `gates_max_parallel_test.exs` 2, `gates_test.exs` and `gates_budget_test.exs` pass.
  - Fault-injection: archive binaries listing without `-o`; separately, `SourceCache.once` claiming a key with `:ets.insert` instead of `insert_new`; separately, `Gates.run/2` ignoring `max_parallel:`.
  - Caught-by: "in a checkout, tracked, untracked and ignored binaries are refused and text passes" in `archive_binaries_test.exs` (1 of 4 fails); "once computes a key one time across the processes of a run" in `source_cache_test.exs` (1 of 5 fails); "a capped run holds at most that many steps at once" in `gates_max_parallel_test.exs` (1 of 2 fails).

- [x] 3.4 After 3.3, read the file lists of scenario links (specs, active deltas, source and test files), person files and cited ids from the run's one git listing (`Gatehouse.SourceRules.listed/3`) instead of walking the tree, each check memoized on its own call. Verify the findings of `main` before and after. Oracle: a listing that drops active changes whose name starts with `archive` fails the scenario links guard. {tokens: 60000}
  - Verified: `scenario_links_test.exs` 14, `person_files_test.exs` 5 and the `gatehouse_openspec` suite pass (2 renumber load flakes pass on rerun); `mix openspec.check --all` on `main` has the findings of the base. MEASURED 2026-11-17 at load 91 to 79: run 34.0 s, scenario links 11.6 s.
  - Fault-injection: the archive prefix without its trailing slash, as first written, which drops `changes/archive-the-wal-before-the-drill-restores`; separately, the person listing glob `changes/*/*` instead of `changes/**`.
  - Caught-by: "a change whose name starts with archive holds its requirements" in `scenario_links_test.exs` (1 of 14 fails); "in a checkout, tracked and untracked person files are read and ignored ones are not" in `person_files_test.exs` (3 of 5 fail).
- [x] 3.5 Make `testing/FR-1317/S5` in `gate_slot_test.exs` pass alone: it checked the waiter's ticket only after a second `elixir` booted, and a cold boot outlasts the 1 s offload wait. {no-behavior: a test race; the product code is unchanged} {tokens: 20000}
  - Verified: the test alone passes 3 runs of 3 at load 49 to 52 (it failed alone before), and the whole file passes.

## 4. Measure and gate

- [x] 4.1 Measure `mix openspec.check --all` on `main` at load 30 or more on the 14-CPU machine: wall clock 30 s or less, no step over 5 s, no `budget:` line. Record a `MEASURED` row in `docs/agents/measurements.md` and the before and after table in this design's Evidence. {no-behavior: a measurement} {tokens: 20000}
  - Verified: MEASURED 2026-11-17 at load 31 to 30, 18.1 s wall clock, no `budget:` line; at load 65 to 102 the run is 35.4 s and scenario links and spec refs warn. Row in `docs/agents/measurements.md`, table in design.md, Evidence.
- [x] 4.2 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate check-the-openspec-tree-in-thirty-seconds --strict`. Verify that each exits 0. {no-behavior: gate runs; no logic} {tokens: 20000}
  - Verified: `mix precommit` exits 0 (source_rules red once on `Process.sleep` in the new tests, fixed with message waits), `mix gatehouse.openspec.ids` 0 collisions, `openspec validate check-the-openspec-tree-in-thirty-seconds --strict` valid, `mix openspec.check` below. The `gatehouse` and `gatehouse_openspec` suites pass but for load flakes that pass on rerun or alone in their file (`gate_slot_test.exs` FR-1317/S5, `renumber_test.exs`).
