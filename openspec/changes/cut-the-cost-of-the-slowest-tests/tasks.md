## 1. Baseline

- [ ] 1.1 {no-behavior: measurement; its result edits design.md Evidence} On the Mac, time the three parts of `Gatehouse.Tests.TimeBudget.judge/2` (durations read, selection, judging) with `:timer.tc/1` in an IEx session over 10 precommit trees, without editing the module. Record the seconds with `MEASURED <date>` in `docs/agents/measurements.md` under this change, and fill design.md, Evidence. Verify the row holds 10 runs and names the share of the selection. {tokens: 10000}

## 2. No selection outside a hand-back (`testing/FR-1425`)

- [x] 2.1 Write `testing/FR-1425/S1` and `S2` first in `packages/gatehouse/test/gatehouse/tests/time_budget_selection_test.exs` (`async: true`), with `durations:`, `rerun:` and a counting `select:` function. S1 is red on the base, which takes no `select:` and calls the diff. Then add `select:` and call it only at a hand-back (design D1). Verify S1, S2 and `time_budget_test.exs`. Oracle: a `judge/2` that calls `select` before reading `handback` counts one call in S1. {tokens: 25000}
  Verify: `cd packages/gatehouse && mix test test/gatehouse/tests/time_budget_selection_test.exs test/gatehouse/tests/time_budget_test.exs` green (11 tests). On the base S2 was red (0 calls: the base ignores `select:` and reads the diff itself); S1 passed there, as the base's own diff read is not observable through `select:`, so the oracle below is S1's red. `selected:` stays a list and wins over `select:`.
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/time_budget.ex -- `judge/2` calls `select.()` before it reads `handback`
  Caught-by: packages/gatehouse/test/gatehouse/tests/time_budget_selection_test.exs:57 -- "a precommit calls no selection" counts 1 call, not 0 (and :75, 2 calls in a hand-back)

## 3. The race check repeats in the tiers (`testing/FR-1229`, SCR-001)

- [ ] 3.1 After SCR-001 is accepted and its edit to `testing/FR-1338` is applied, extend `testing/FR-1338/S1` in `ops/test/long_pole_split_test.exs` first: exactly one split module has no `:repeat` tag. It is red on the base, where none has it. Then add the `:repeat` entry to `Ops.Tiers.entries/0` and `@moduletag :repeat` to `lanes_one_compile_runs_2_test.exs` to `_4_test.exs` (design D3). Verify `testing/FR-1338/S1` and `S2`, `testing/FR-1229/S3` in `lanes_one_compile_runs_1_test.exs`, `testing/FR-1229/S4`, the tiers tests in `ops/test/` that read `Ops.Tiers.entries/0`, and that `mix test.tiers --only repeat` in `packages/gatehouse` selects the three modules. Oracle: a tag on module 1 too fails the new S1 check; a tier entry `mix test.affected` does not hold back runs the three modules in an affected selection. {depends on SCR-001} {tokens: 25000}
- [ ] 3.2 {no-behavior: measurement} After 3.1 reaches dev1, read the gatehouse lane's time in 5 prepush runs that select the lane runner's tests, and the `:repeat` modules' time in the next nightly proof. Record them with `MEASURED <date>` and compare with proposal.md, Metric. Verify the row is there and the nightly proof ran all 20. {tokens: 8000}

## 4. The loop host converge tests (design D4)

- [ ] 4.1 {no-behavior: measurement} Time, per test of `loop_host_prepush_test.exs` and `loop_host_checkouts_test.exs`, the copy, the converge or play, and the helper's run, with a temporary `:telemetry` handler in a scratch test helper that is not committed; and list the tests that change no file of the copied tree (file times before and after). Record them with `MEASURED <date>` in `docs/agents/measurements.md`. Verify the rows cover all 88 tests. {tokens: 20000}
- [ ] 4.2 {no-behavior: test fixture speed; assertions unchanged} After 4.1, set the helper's poll and settle variables in the two modules' environment to the lowest values at which each module passes 20 times in a row at the host's normal load (design D4.1). Verify both modules, and that `git diff` touches no `assert` line. Fault-injection: make the helper exit 1 after its first poll. Caught-by: the tests that assert the helper's verdict fail. {tokens: 20000}
- [ ] 4.3 {no-behavior: test fixture speed; assertions unchanged} After 4.2, make `LagrangeHost.LoopHostCase.copy/1` clone with copy-on-write, falling back to `cp -Rp` when the flag is refused (design D4.2). Verify both modules and every module that uses `copy/1`. Fault-injection: write a file into the template after the clone. Caught-by: a test in a new `packages/lagrange_host/test/loop_host_case_test.exs`, written first, that asserts a copy does not see a later template write. {tokens: 20000}
- [ ] 4.4 {no-behavior: test fixture speed; assertions unchanged} After 4.3, let the tests 4.1 listed as writing nothing read the template without `copy/1` (design D4.3), through a `read_only: true` tag that the case checks by comparing the template's file times after the test. Verify both modules. Fault-injection: write one file in a `read_only` test. Caught-by: the case's after-test check fails that test, naming the file. {tokens: 25000}
- [ ] 4.5 {no-behavior: measurement} After 4.2 to 4.4, repeat 4.1's totals and compare them with proposal.md, Metric. Verify the row is there. {tokens: 8000}

## 5. Gates

- [ ] 5.1 {no-behavior: gate runs; no logic} Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate cut-the-cost-of-the-slowest-tests --strict`. Verify each exits 0. {tokens: 10000}
