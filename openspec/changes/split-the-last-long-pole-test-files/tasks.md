Approved by the operator on 2026-11-25 ("apply all the optimizations", answering the tests-research-1126 findings).

## 1. Baseline

- [ ] 1.1 {no-behavior: measurement} On the dev1 seat, run `mix gatehouse.durations` and record the median and samples of the four files of the proposal with `MEASURED <date>` and the load in `docs/agents/measurements.md`. Verify the rows are there. {tokens: 8000}

## 2. The splits (`testing/FR-1365`)

- [x] 2.1 Write `testing/FR-1365/S1` and `S3` first in `packages/gatehouse/test/gatehouse/split_parts_test.exs` (design D3) with the base's test names of the commit gate file; red while the parts do not exist. Then split `githooks_commit_gate_test.exs` into three `async: true` parts (design D1), moving shared helpers to `packages/gatehouse/test/support/commit_gate_fixture.exs`. Verify S1 and the three parts. Oracle: dropping one test from a part, or keeping it in two, fails S1. {tokens: 30000}
  Verified: `split_parts_test.exs` S1 passes and fails when a part renames a test; the three parts pass (2 + 2 + 2 tests).
  Fault-injection: renamed one test of the tree part.
  Caught-by: `Gatehouse.SplitPartsTest` S1.
- [x] 2.2 After 2.1, split `packages/lagrange_host/test/host_probe_loop_test.exs` into three `async: false` parts by describe (FR-251 S1 to S3; FR-251 S4 to S6 and SCR-003; the `LoopProbe` units, FR-253 and FR-255), moving the fixtures to `packages/lagrange_host/test/support/host_probe_fixture.ex`; add its names to `split_parts_test.exs`. Verify S1, S3 and `(cd packages/lagrange_host && mix test test/host_probe_loop*)`. Oracle: a part without the sync reason comment fails S3. {tokens: 35000}
  Verified: the three parts pass (19 tests), S1 and S3 pass.
  Fault-injection: a part without the sync reason comment.
  Caught-by: `Gatehouse.SplitPartsTest` S3.
- [x] 2.3 After 2.1, split `packages/lagrange_host/test/loop_host_unit_restart_test.exs` into two `async: true` parts (FR-284 S1 and S2; S3 and S4), fixtures to `test/support/unit_restart_fixture.ex`; add its names to the guard. Verify S1 and the parts. Oracle: as 2.1. {tokens: 20000}
  Verified: S1 passes over the two parts; the parts compile, their `local_play` tests cannot run on this converged host (`/etc/lagrange/host-converged` exists).
  Fault-injection: as 2.1.
  Caught-by: `Gatehouse.SplitPartsTest` S1.
- [ ] 2.4 Only after `run-the-sync-test-modules-async-and-split-the-long-poles` is on main: split `packages/gatehouse/test/mix/tasks/gatehouse_install_test.exs` into two parts (the Phoenix project and Claude settings tests; the rest) on its new text, keeping its async flag; add its names to the guard. Verify S1, S3 and both parts. Oracle: as 2.1. {tokens: 25000}
  Blocked: `run-the-sync-test-modules-async-and-split-the-long-poles` is still an active change, not on main; this task starts after it lands.

## 3. Items

- [x] 3.1 After 2.3, write `testing/FR-1365/S2` in `split_parts_test.exs` over `Gatehouse.Tests.Lanes` item planning with recorded times above the floor for each part (the fake store of `small_item_merge_test.exs`); it lists each part as an item and no original. Verify S2. Oracle: a floor above the parts' times merges them and fails S2. {tokens: 15000}
  Verified: S2 passes; raising the floor above the parts' times merges them and fails it.
  Fault-injection: `@floor` 300 in the guard.
  Caught-by: `Gatehouse.SplitPartsTest` S2.

## 4. Measure

- [ ] 4.1 {no-behavior: measurement} After 2.3 reaches the dev1 seat, record three runs' times of every part beside 1.1 and compare with proposal.md, Metric. {tokens: 8000}

## 5. Gates

- [ ] 5.1 {no-behavior: gate runs; no logic} Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate split-the-last-long-pole-test-files --strict`. Verify each exits 0. {tokens: 10000}