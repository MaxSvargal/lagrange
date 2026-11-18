## 1. Measure

- [ ] 1.1 With the orchestrator's go-ahead, read the durations store after one full `mix prepush` and record in design.md Context, as `MEASURED <date>` with host and load: the twenty test files with the largest total run time and their medians; the count of files over two seconds per package; the count of `async: false` modules with no `reason:` per package; and, for the twenty, which of sleep, per-test setup and serial run explains the time (read from the file). Add one line to `docs/agents/measurements.md`. Done when design.md holds the four tables and the list that seeds `fixture_builders:`. Needs a heavy run.
  {no-behavior: a measurement; no logic}

## 2. Async by default (`testing/FR-1098`)

- [x] 2.1 Write `testing/FR-1098/S1` to `S4` first, then add the `hygiene_sync_no_reason` rule to `LagrangeGen.TestHygiene` and the `async:` default and serial-tag guard to `DataCase` and `ConnCase`, behind `LAGRANGE_TEST_ASYNC_DEFAULT=off`. Done when `packages/lagrange_test_kit/test/lagrange_test_kit/async_default_test.exs` grades S1, S2 and S4 green and `packages/lagrange_gen/test/lagrange_gen/test_hygiene_sync_test.exs` grades S3 green. Oracle: a default that is read but not passed to `ExUnit.Case` passes S2 and fails S1; a rule that counts a module with a reason passes S3 and fails S2.
- [x] 2.2 Rewrite, with a script kept in the change, every module that uses a kit case and passes no `async:` to say `async: false` with no reason, and write the resulting count as the `hygiene_sync_no_reason` row of each package's `test.ceiling`. Done when no module in the package and ops test trees uses a kit case without an explicit `async:`, `git diff --stat` shows only `use` lines and `test.ceiling` rows, and `mix test.affected` selects and passes the touched files.
- [x] 2.3 Remove the switch of 2.1 so the default is on. Done when the `hygiene_sync_no_reason` rows are unchanged, the async default test passes, and `mix precommit` passes.
  {no-behavior: removing a switch; the logic is tested in 2.1}

## 3. A wait and a fixture (`testing/FR-1099`, `testing/FR-1100`)

- [x] 3.1 Write `testing/FR-1099/S1` to `S4` first, then add `LagrangeTestKit.Within` and change the hint of the `sleep` rule. Done when `within_test.exs` grades S1 to S3 green with no real pause and `test_hygiene_within_test.exs` grades S4 green. Oracle: a `until/2` that sleeps first passes S2 and fails S1; one that pauses past the deadline passes S2 and fails S3.
- [ ] 3.2 Write `testing/FR-1100/S1` to `S3` first, then add `LagrangeTestKit.Fixtures.once/2`. Done when `fixtures_test.exs` grades S1 to S3 green. Oracle: a builder called from `setup` passes S2 and fails S1.
  - [x] 3.2.1 Stable part: `packages/lagrange_test_kit/lib/lagrange_test_kit/fixtures.ex`, `packages/lagrange_test_kit/test/lagrange_test_kit/fixtures_test.exs`, `packages/lagrange_test_kit/api.snapshot`, `packages/lagrange_test_kit/usage-rules.md`
- [ ] 3.3 Write `testing/FR-1100/S4` and `S5` first, then add the `setup_rebuilds` rule and the `tests: [fixture_builders:]` key with the list of task 1.1. Done when `test_hygiene_setup_test.exs` grades S4 and S5 green, the rule's own test finds every listed builder as a real function, and the rule's count in each package's `test.ceiling` is written at today's value.
- [ ] 3.4 Move three files that task 1.1 found rebuilding a fixture per test to `Fixtures.once/2`, one per commit, each with its median before and after in the commit body. Done when each file's median fell and the count of `setup_rebuilds` fell by three.

## 4. A converged container (`testing/FR-1101`)

- [x] 4.1 Write `testing/FR-1101/S1` to `S5` first over a fake runner and a fake `turn:`, then add `LagrangeTestKit.Converged` (`open/2`, `check/3`, the `on_exit` teardown, `waited_ms` in the context) as Decision 4 describes. Done when `packages/lagrange_test_kit/test/lagrange_test_kit/converged_test.exs` grades S1 to S5 green with no container started. Oracle: an `open/2` that converges once per `check/3` passes S2 and fails S1; a teardown registered after the first check passes S1 and fails S3.
- [ ] 4.2 Add the module to the kit's surface baseline and its section to the kit's usage rules. Done when `mix gatehouse.package_surface` passes and `rg -n "Converged" packages/lagrange_test_kit/usage-rules.md` finds it.

## 5. The ratchet (`testing/FR-1102`, `testing/FR-1103`)

- [ ] 5.1 Write `testing/FR-1102/S1` to `S5` first over fixture durations, then add `time.ceiling` as a keyed ceiling kind in `.gatehouse.exs`, make `Gatehouse.Tests.Speed.budget/1` read it, and add `mix gatehouse.time` with `--seed` and `--write`. Done when `packages/gatehouse/test/gatehouse/tests/time_ceiling_test.exs` grades S1 to S5 green and `mix precommit` accepts a `time.ceiling` file. Oracle: a `--write` that also raises a row passes S4's first half and fails its second; a missing `# change:` tail on a raise passes S1 and fails S3.
- [ ] 5.2 With the orchestrator's go-ahead, run `mix gatehouse.time --seed` from the durations store of task 1.1 and commit the rows. Done when every package has a `time.ceiling`, each row ends with `# change: make-tests-fast-by-construction`, and the files over two seconds each have a `median:` row. Needs the store from a full run.
  {no-behavior: a data seed}
- [ ] 5.3 Write `testing/FR-1103/S1` to `S7` first over fixture durations and a fake rerun, then add the `time_budget` gate step with `GATEHOUSE_TIME_BUDGET=report` as its first mode, the `time_budget.slower` row of `priv/refusal_fixes.tsv`, and the line in `Gatehouse.Handback.check/4` that sets `GATEHOUSE_HANDBACK=1`. Done when `time_budget_test.exs` grades S1 to S7 green, `mix gates.check` finds the step and the fix row, and `handback_test.exs` still passes. Oracle: a step that refuses without the rerun passes S1 and fails S2; one that refuses outside a hand-back passes S1 and fails S7.
- [ ] 5.4 Write the `docs/agents/testing-tiers.md` section "Speed": the four helpers, the rows, the refusal and its fix. Done when `rg -n "time_budget.slower" docs/agents` finds it, the anchor `#speed` resolves (`mix docs.links`) and `mix docs.rules` passes.

## 6. The weekly follow-up (`verification/FR-1150`)

Needs `report-cost-speed-and-quality-each-week` (`mix gatehouse.metrics`) and `learn-from-each-incident` (`mix lagrange.lessons`) landed.

- [ ] 6.1 Write `verification/FR-1150/S1` first, then add the table of the ten slowest files to `mix gatehouse.metrics`. Done when `packages/gatehouse/test/gatehouse/metrics_slow_test.exs` grades S1 green and the command's other scenarios still pass.
- [ ] 6.2 Write `verification/FR-1150/S2` to `S4` first, then make the report append the `slow` row once per file and week. Done when `metrics_slow_test.exs` grades S2 to S4 green. Oracle: an append that does not check the week passes S2 and fails S3.
- [ ] 6.3 Write `verification/FR-1150/S5` and `S6` first, then add the `slow` source to the promotion and the draft text of `mix lagrange.lessons`, and to `mix gatehouse.practices.propose` once `learn-agent-practices-from-run-metrics` has landed. Done when `lessons_slow_test.exs` grades S5 and S6 green and the weekly cap test of `learn-from-each-incident` still passes with a `slow` row in its fixture. Needs `learn-agent-practices-from-run-metrics` for the `propose` half; the `lessons` half does not.

## 7. Measure, then land

- [ ] 7.1 With the orchestrator's go-ahead, let the `time_budget` step run in report mode for one week of hand-backs and record in design.md Decision 6, as `MEASURED <date>`: the files it would have refused, the files it flagged as load, and the hand-backs it would have refused out of the total. Add one line to `docs/agents/measurements.md`. Done when design.md holds the three figures and a decision: switch to enforcing, or widen the margin with a reason.
  {no-behavior: a measurement; no logic}
- [ ] 7.2 Switch `GATEHOUSE_TIME_BUDGET` to enforcing. Done when a fixture hand-back that slows a file by half is refused with the `fix:` line, through the real gate and not a unit test.
- [ ] 7.3 Land the branch through the landing queue. Done when the landing log shows `mix prepush` green and every `time.ceiling` row is at or under its seeded value.
  {no-behavior: a landing}

## 8. Gates

- [ ] 8.1 Run `mix precommit`, `mix openspec.check` and `openspec validate make-tests-fast-by-construction --strict`; verify each exits 0.
  {no-behavior: gate runs; no logic}
