## 1. Measure

- [ ] 1.1 With the orchestrator's go-ahead, read the durations store after one full `mix prepush` and record in design.md Context, as `MEASURED <date>` with host and load: the twenty test files with the largest total run time and their medians; the count of files over two seconds per package; the count of `async: false` modules with no `reason:` per package; and, for the twenty, which of sleep, per-test setup and serial run explains the time (read from the file). Add one line to `docs/agents/measurements.md`. Done when design.md holds the four tables and the list that seeds `fixture_builders:`. Needs a heavy run. {tier: standard}
  {no-behavior: a measurement; no logic}

## 2. Async by default (`testing/FR-1098`)

- [x] 2.1 Write `testing/FR-1098/S1` to `S4` first, then add the `hygiene_sync_no_reason` rule to `LagrangeGen.TestHygiene` and the `async:` default and serial-tag guard to `DataCase` and `ConnCase`, behind `LAGRANGE_TEST_ASYNC_DEFAULT=off`. Done when `packages/lagrange_test_kit/test/lagrange_test_kit/async_default_test.exs` grades S1, S2 and S4 green and `packages/lagrange_gen/test/lagrange_gen/test_hygiene_sync_test.exs` grades S3 green. Oracle: a default that is read but not passed to `ExUnit.Case` passes S2 and fails S1; a rule that counts a module with a reason passes S3 and fails S2.
  Verify: `cd packages/lagrange_test_kit && mix test test/lagrange_test_kit/async_default_test.exs` (3 tests); `cd packages/lagrange_gen && mix test test/lagrange_gen/test_hygiene_sync_test.exs` (2 tests).
  Fault-injection: packages/lagrange_test_kit/lib/lagrange_test_kit/data_case.ex -- `proxy/2` passed `opts` without `Keyword.put_new(opts, :async, true)`
  Caught-by: packages/lagrange_test_kit/test/lagrange_test_kit/async_default_test.exs:44 -- "a module that says nothing about async runs async, under each kit case"
  Fault-injection: packages/lagrange_test_kit/lib/lagrange_test_kit/data_case.ex -- `__before_compile__/1` kept the module's `async:` for a serial tag
  Caught-by: packages/lagrange_test_kit/test/lagrange_test_kit/async_default_test.exs:56 -- "a serial tag wins over the default and over async: true"
  Fault-injection: packages/lagrange_gen/lib/lagrange_gen/test_hygiene.ex -- the `:sync` match dropped `not Keyword.has_key?(opts, :reason)`
  Caught-by: packages/lagrange_gen/test/lagrange_gen/test_hygiene_sync_test.exs:40 -- "an opt-out with a reason counts nothing"
  Fault-injection: packages/lagrange_gen/lib/lagrange_gen/test_hygiene.ex -- the `:sync` match dropped `Keyword.get(opts, :async) == false`, so `async: true` counted
  Caught-by: packages/lagrange_gen/test/lagrange_gen/test_hygiene_sync_test.exs:46 -- "an opt-out with no reason is one more on the row, named on its use line" (assertion `count(@tree) == 0` added in this lane)
- [x] 2.2 Rewrite, with a one-off script whose command design.md records, every module that uses a kit case and passes no `async:` to say `async: false` with no reason, and write the resulting count as the `hygiene_sync_no_reason` row of each package's `test.ceiling`. Done when no module in the package and ops test trees uses a kit case without an explicit `async:`, `git diff --stat` shows only `use` lines and `test.ceiling` rows, and `mix test.affected` selects and passes the touched files.
  Verify: the command in design.md Decision 1 (the script from 1eb411881, run from the scratchpad, `scr/001`) on the tree of land/1118e plus this branch prints `rewritten: 0` and leaves `git status` clean.
  {no-behavior: a mechanical rewrite of `use` lines to their current meaning and the ceiling rows it counts; the counting rule is graded in 2.1}
- [x] 2.3 Remove the switch of 2.1 so the default is on. Done when the `hygiene_sync_no_reason` rows are unchanged, the async default test passes, and `mix precommit` passes.
  {no-behavior: removing a switch; the logic is tested in 2.1}

## 3. A wait and a fixture (`testing/FR-1099`, `testing/FR-1100`)

- [x] 3.1 Write `testing/FR-1099/S1` to `S4` first, then add `LagrangeTestKit.Within` and change the hint of the `sleep` rule. Done when `within_test.exs` grades S1 to S3 green with no real pause and `test_hygiene_within_test.exs` grades S4 green. Oracle: a `until/2` that sleeps first passes S2 and fails S1; one that pauses past the deadline passes S2 and fails S3.
  Verify: `cd packages/lagrange_test_kit && mix test test/lagrange_test_kit/within_test.exs` (3 tests); `cd packages/lagrange_gen && mix test test/lagrange_gen/test_hygiene_within_test.exs` (1 test).
  Fault-injection: packages/lagrange_test_kit/lib/lagrange_test_kit/within.ex -- `wait/3` paused before its first call
  Caught-by: packages/lagrange_test_kit/test/lagrange_test_kit/within_test.exs:33 -- "a state that is already true returns after one call and no pause"
  Fault-injection: packages/lagrange_test_kit/lib/lagrange_test_kit/within.ex -- the pause was `step`, not `min(step, left)`
  Caught-by: packages/lagrange_test_kit/test/lagrange_test_kit/within_test.exs:51 -- "a state that never comes fails at the deadline, naming the label and the last value"
  Fault-injection: packages/lagrange_gen/lib/lagrange_gen/test_hygiene.ex -- the `sleep` hint lost its `Within.until/2` clause
  Caught-by: packages/lagrange_gen/test/lagrange_gen/test_hygiene_within_test.exs:20 -- "a wait through Within.until is not flagged, a sleep is, and its hint names Within.until"
- [x] 3.2 Write `testing/FR-1100/S1` to `S3` first, then add `LagrangeTestKit.Fixtures.once/2`. Done when `fixtures_test.exs` grades S1 to S3 green. Oracle: a builder called from `setup` passes S2 and fails S1.
  Verify: `cd packages/lagrange_test_kit && mix test test/lagrange_test_kit/fixtures_test.exs` (3 tests).
  Fault-injection: packages/lagrange_test_kit/lib/lagrange_test_kit/fixtures.ex -- `once/2` called the builder twice
  Caught-by: packages/lagrange_test_kit/test/lagrange_test_kit/fixtures_test.exs:88 -- "four tests share one build"
  Fault-injection: packages/lagrange_test_kit/lib/lagrange_test_kit/fixtures.ex -- the teardown ran at once instead of through `on_exit`
  Caught-by: packages/lagrange_test_kit/test/lagrange_test_kit/fixtures_test.exs:98 -- "the teardown runs once, after the fourth test, though the second failed"
  Fault-injection: packages/lagrange_test_kit/lib/lagrange_test_kit/fixtures.ex -- the build error dropped the fixture's name
  Caught-by: packages/lagrange_test_kit/test/lagrange_test_kit/fixtures_test.exs:110 -- "a builder that raises fails the module once, naming the fixture, and runs no test"
  - [x] 3.2.1 Stable part: `packages/lagrange_test_kit/lib/lagrange_test_kit/fixtures.ex`, `packages/lagrange_test_kit/test/lagrange_test_kit/fixtures_test.exs`, `packages/lagrange_test_kit/api.snapshot`, `packages/lagrange_test_kit/usage-rules.md`
- [x] 3.3 Write `testing/FR-1100/S4` and `S5` first, then add the `setup_rebuilds` rule and the `tests: [fixture_builders:]` key, a known key of `Gatehouse.Tests.Settings` that keys no test, with an empty list (SCR-002). Done when `test_hygiene_setup_test.exs` grades S4 and S5 green, the rule's own test finds every listed builder as a real function, and the rule's count in each package's `test.ceiling` is written at today's value.
  Verify: `cd packages/lagrange_gen && mix test test/lagrange_gen/test_hygiene_setup_test.exs` (5 tests); `cd packages/gatehouse && mix test test/gatehouse/tests/settings_test.exs test/gatehouse/source_rules/project_rules_test.exs` (22 tests). With the empty list the rule has no hit, so today's value of every `hygiene_setup_rebuilds` row is 0, which a missing row means; `Ops.KitSurface.kit/1` finds `LagrangeTestKit.Fixtures.once/2` on the kit's surface.
  Fault-injection: packages/lagrange_gen/lib/lagrange_gen/test_hygiene.ex -- a `setup` that takes a context was flagged whether its body reads the context or not
  Caught-by: packages/lagrange_gen/test/lagrange_gen/test_hygiene_setup_test.exs:64 -- "a setup that builds from the test's context is not flagged"
  Fault-injection: packages/lagrange_gen/lib/lagrange_gen/test_hygiene.ex -- the module's aliases were not expanded before the builder lookup
  Caught-by: packages/lagrange_gen/test/lagrange_gen/test_hygiene_setup_test.exs:59 -- "a setup that ignores the context it takes is flagged, through the module's alias"
  Fault-injection: packages/lagrange_gen/lib/lagrange_gen/test_hygiene.ex -- every remote call counted as a builder, listed or not
  Caught-by: packages/lagrange_gen/test/lagrange_gen/test_hygiene_setup_test.exs:50 -- "a setup that takes no context and calls a listed builder is flagged, naming Fixtures.once/2"
  Fault-injection: packages/lagrange_gen/test/lagrange_gen/test_hygiene_setup_test.exs -- `real?/1` held for any module name
  Caught-by: packages/lagrange_gen/test/lagrange_gen/test_hygiene_setup_test.exs:68 -- "every builder .gatehouse.exs lists is a function some module of the repository defines"
  Fault-injection: packages/gatehouse/lib/gatehouse/source_rules/test_hygiene.ex -- the scan cache ignored the rows' `cache_key/0`
  Caught-by: packages/gatehouse/test/gatehouse/source_rules/project_rules_test.exs:364 -- "a changed cache_key/0 of the rows rescans a file whose content did not change"
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/settings.ex -- `fixture_builders:` left out of the keys the digest drops
  Caught-by: packages/gatehouse/test/gatehouse/tests/settings_test.exs:60 -- "fixture_builders: is accepted and changes no test's key"
- [ ] 3.3.1 After task 1.1, seed `tests: [fixture_builders:]` with the builders design.md lists (SCR-002). Done when the rule's own test finds each of them as a real function and each package's `hygiene_setup_rebuilds` row in `test.ceiling` is written at the count the seeded list gives.
- [ ] 3.4 Move three files that task 1.1 found rebuilding a fixture per test to `Fixtures.once/2`, one per commit, each with its median before and after in the commit body. Done when each file's median fell and the count of `setup_rebuilds` fell by three.

## 4. A converged container (`testing/FR-1101`)

- [x] 4.1 Write `testing/FR-1101/S1` to `S5` first over a fake runner and a fake `turn:`, then add `LagrangeTestKit.Converged` (`open/2`, `check/3`, the `on_exit` teardown, `waited_ms` in the context) as Decision 4 describes. Done when `packages/lagrange_test_kit/test/lagrange_test_kit/converged_test.exs` grades S1 to S5 green with no container started. Oracle: an `open/2` that converges once per `check/3` passes S2 and fails S1; a teardown registered after the first check passes S1 and fails S3.
  Verify: `cd packages/lagrange_test_kit && mix test test/lagrange_test_kit/converged_test.exs` (5 tests, no container).
  Fault-injection: packages/lagrange_test_kit/lib/lagrange_test_kit/converged.ex -- `check/3` converged again before each exec
  Caught-by: packages/lagrange_test_kit/test/lagrange_test_kit/converged_test.exs:118 -- "four checks run against one container, brought up, converged and down once"
  Fault-injection: packages/lagrange_test_kit/lib/lagrange_test_kit/converged.ex -- the check failure message dropped the check's name
  Caught-by: packages/lagrange_test_kit/test/lagrange_test_kit/converged_test.exs:127 -- "a failed check is reported under its name and the others pass"
  Fault-injection: packages/lagrange_test_kit/lib/lagrange_test_kit/converged.ex -- the `on_exit` teardown registered after the converge
  Caught-by: packages/lagrange_test_kit/test/lagrange_test_kit/converged_test.exs:154 -- "a converge that fails fails the module once, runs no check and still comes down"
  Fault-injection: packages/lagrange_test_kit/lib/lagrange_test_kit/converged.ex -- the teardown never called `release`
  Caught-by: packages/lagrange_test_kit/test/lagrange_test_kit/converged_test.exs:165 -- "the turn is taken once, released after down, and its wait is in the context"
- [x] 4.2 Add the module to the kit's surface baseline and its section to the kit's usage rules. Done when `mix gatehouse.package_surface` passes and `rg -n "Converged" packages/lagrange_test_kit/usage-rules.md` finds it. {no-behavior: the surface snapshot and usage rules; no logic}
  Verify: `mix gatehouse.step package_surface` exits 0 and names no `LagrangeTestKit.Converged` row (its public functions are in `api.snapshot`, and the baseline, which only shrinks, needs none); `rg -n "Converged" packages/lagrange_test_kit/usage-rules.md` finds lines 19 and 22.

## 5. The ratchet (`testing/FR-1102`, `testing/FR-1103`)

- [x] 5.1 Write `testing/FR-1102/S1` to `S5` first over fixture durations, then add `time.ceiling` as a keyed ceiling kind in `.gatehouse.exs`, make `Gatehouse.Tests.Speed.budget/1` read it, and add `mix gatehouse.time` with `--seed` and `--write`. Done when `packages/gatehouse/test/gatehouse/tests/time_ceiling_test.exs` grades S1 to S5 green and `mix precommit` accepts a `time.ceiling` file. Oracle: a `--write` that also raises a row passes S4's first half and fails its second; a missing `# change:` tail on a raise passes S1 and fails S3.
  Verify: `cd packages/gatehouse && mix test test/gatehouse/tests/time_ceiling_test.exs` (8 tests); `.gatehouse.exs` keys `**/time.ceiling` (00e14e1e2, person commit); `mix gatehouse.step ceilings` and `mix gatehouse.step bookkeeping.raises` pass with a `time.ceiling` file in the tree.
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/time_ceiling.ex -- `write/2` replaced every row whose median differed, so it also raised one
  Caught-by: packages/gatehouse/test/gatehouse/tests/time_ceiling_test.exs:125 -- "write lowers a row whose median fell by a tenth and never raises one"
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/time_ceiling.ex -- `seed/3` wrote rows with no `# change:` tail
  Caught-by: packages/gatehouse/test/gatehouse/tests/time_ceiling_test.exs:22 -- "the seed adds a row for a file over two seconds and none for one under"
  Fault-injection: packages/gatehouse/lib/gatehouse/bookkeeping.ex -- `**/time.ceiling` dropped from the default keyed kinds
  Caught-by: packages/gatehouse/test/gatehouse/tests/time_ceiling_test.exs:98 -- "a raised median row with no change tail fails the bookkeeping check"
  Fault-injection: packages/gatehouse/lib/gatehouse/bookkeeping.ex -- `count?/2` counted `wall:` and `median:` rows, so a merge summed them
  Caught-by: packages/gatehouse/test/gatehouse/tests/time_ceiling_test.exs:162 -- "two sides that both lower a time row merge to the lower, not to a sum"
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/speed.ex -- `speed/2` ignored `medians:` and gave every file two seconds
  Caught-by: packages/gatehouse/test/gatehouse/tests/time_ceiling_test.exs:78 -- "a file with no row has the two-second budget, a file with a row has its row"
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/speed.ex -- `budget/2` ignored the tier and read `wall:default`
  Caught-by: packages/gatehouse/test/gatehouse/tests/time_ceiling_test.exs:147 -- "a tier's total is compared with its wall row and a fifth over it is allowed"
- [ ] 5.2 With the orchestrator's go-ahead, run `mix gatehouse.time --seed` from the durations store of task 1.1 and commit the rows. Done when every package has a `time.ceiling`, each row ends with `# change: make-tests-fast-by-construction`, and the files over two seconds each have a `median:` row. Needs the store from a full run. {tier: standard}
  {no-behavior: a data seed}
- [x] 5.3 Write `testing/FR-1103/S1` to `S7` first over fixture durations and a fake rerun, then add the `time_budget` gate step with `GATEHOUSE_TIME_BUDGET=report` as its first mode, the `time_budget.slower` row of `priv/refusal_fixes.tsv`, and the entry in the `env` list of `Gatehouse.Handback`'s private `check/4` that sets `GATEHOUSE_HANDBACK=1`. Done when `time_budget_test.exs` grades S1 to S7 green, `mix gates.check` finds the step and the fix row, and `handback_test.exs` still passes. Oracle: a step that refuses without the rerun passes S1 and fails S2; one that refuses outside a hand-back passes S1 and fails S7.
  Verify: `cd packages/gatehouse && mix test test/gatehouse/tests/time_budget_test.exs test/gatehouse/handback_test.exs` (19 tests); `mix gates.check` passes and its table lists `time_budget`; `rg time_budget.slower packages/gatehouse/priv/refusal_fixes.tsv` finds the row; `mix gatehouse.step time_budget` passes on this tree.
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/time_budget.ex -- a file over its row refused without the rerun deciding it
  Caught-by: packages/gatehouse/test/gatehouse/tests/time_budget_test.exs:57 -- "a file under its row when rerun alone is a load effect: a warning, no refusal"
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/time_budget.ex -- the selected files were judged and refused outside a hand-back
  Caught-by: packages/gatehouse/test/gatehouse/tests/time_budget_test.exs:135 -- "outside a hand-back the file is reported and nothing is refused"
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/time_budget.ex -- the report mode refused as enforcing does
  Caught-by: packages/gatehouse/test/gatehouse/tests/time_budget_test.exs:135 -- "outside a hand-back the file is reported and nothing is refused"
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/time_budget.ex -- every file over budget counted as selected by the diff
  Caught-by: packages/gatehouse/test/gatehouse/tests/time_budget_test.exs:68 -- "a file over its row that the diff does not select is listed and not refused"
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/time_budget.ex -- the refusal was not given to the friction recorder
  Caught-by: packages/gatehouse/test/gatehouse/tests/time_budget_test.exs:119 -- "the refusal is counted in the friction ledger under its key"
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/time_budget.ex -- the margin of a fifth became double the budget
  Caught-by: packages/gatehouse/test/gatehouse/tests/time_budget_test.exs:45 -- "a file the diff selects over its row, and over it again alone, refuses the hand-back"
  Fault-injection: packages/gatehouse/lib/gatehouse/handback.ex -- the gate's env lost `{"GATEHOUSE_HANDBACK", "1"}`
  Caught-by: packages/gatehouse/test/gatehouse/handback_test.exs:174 -- "the hand-back's gate runs with GATEHOUSE_HANDBACK=1, so time_budget may refuse"
- [x] 5.4 Write the `docs/agents/testing-tiers.md` section "Speed": the four helpers, the rows, the refusal and its fix. Done when `rg -n "time_budget.slower" docs/agents` finds it, the anchor `#speed` resolves (`mix docs.links`) and `mix docs.rules` passes. {no-behavior: agent docs and one link; no logic}
  Verify: `rg -n "time_budget.slower" docs/agents` finds docs/agents/testing-tiers.md; `mix gatehouse.step doc_links` passes with the new link `testing-tiers.md#speed` in docs/agents/testing.md and blocks it when the heading is renamed; `mix docs.rules` passes (34 unenforced, ceiling 34). The task names `mix docs.links`, which is no task here: the `doc_links` step is that check.

## 6. The weekly follow-up (`verification/FR-1150`)

Needs `report-cost-speed-and-quality-each-week` (`mix gatehouse.metrics`) and `learn-from-each-incident` (`mix lagrange.lessons`) landed.

- [x] 6.1 Write `verification/FR-1150/S1` first, then add the table of the ten slowest files to `mix gatehouse.metrics`. Done when `packages/gatehouse/test/gatehouse/metrics_slow_test.exs` grades S1 green and the command's other scenarios still pass.
  As built: the test is `packages/gatehouse_openspec/test/gatehouse/open_spec/metrics_slow_test.exs`, beside the command, since `gatehouse` cannot call `gatehouse_openspec`. `Gatehouse.OpenSpec.Metrics.Slow` reads a week's runs from the durations store: a file's samples (at most five) when its row took its newest one inside the week, by the row's file time (`Gatehouse.Tests.Store.written/2`); the store keeps no time per sample. `--store PATH` names another store. The table is also in `--json` under each repository's `slow`.
  Verify: not run in this lane (operator mode); the orchestrator runs `cd packages/gatehouse_openspec && mix test test/gatehouse/open_spec/metrics_slow_test.exs test/mix/tasks/gatehouse_metrics_test.exs`.
- [x] 6.2 Write `verification/FR-1150/S2` to `S4` first, then make the report append the `slow` row once per file and week. Done when `metrics_slow_test.exs` grades S2 to S4 green. Oracle: an append that does not check the week passes S2 and fails S3.
  As built: `Slow.note/5`, called from the report's `metrics_week` record. "Over its budget in every week of the last two" reads the previous week's `metrics_week` event, which now keeps the week's over-budget paths as `slow_over`; a week with no report counts as not over. The row is dated at the start of the reported week, so the week check reads the row's date, and its signature is not scrubbed (`Gatehouse.Lessons.note/5` takes `at:` and `scrub: false`), since a scrub turns a path's digits into `<n>`. A file in its suite's `slow.baseline` gets no row. Cost is at least one minute, as a gate row's.
  Verify: not run in this lane (operator mode); `cd packages/gatehouse_openspec && mix test test/gatehouse/open_spec/metrics_slow_test.exs`.
- [x] 6.3 Write `verification/FR-1150/S5` and `S6` first, then add the `slow` source to the promotion and the draft text of `mix lagrange.lessons`, and to `mix gatehouse.practices.propose` once `learn-agent-practices-from-run-metrics` has landed. Done when `lessons_slow_test.exs` grades S5 and S6 green and the weekly cap test of `learn-from-each-incident` still passes with a `slow` row in its fixture. Needs `learn-agent-practices-from-run-metrics` for the `propose` half; the `lessons` half does not.
  As built: the `lessons` half. Promotion already takes any source, so a `slow` row is promoted at 3 rows or 30 minutes like a gate row and counts against the same weekly cap. A `slow:<path>` draft's What Changes names the file, its median from the durations store (`store:` names another), its budget (`Gatehouse.Tests.Speed.file_budget/2`) and the four helpers. The test is `packages/lagrange_gen/test/mix/tasks/lagrange_lessons_slow_test.exs`, beside `lagrange_lessons_test.exs`, whose cap test now holds a `slow` row. The `propose` half waits: `learn-agent-practices-from-run-metrics` is still open.
  Verify: not run in this lane (operator mode); `cd packages/lagrange_gen && mix test test/mix/tasks/lagrange_lessons_slow_test.exs test/mix/tasks/lagrange_lessons_test.exs`.

## 7. Measure, then land

- [ ] 7.1 With the orchestrator's go-ahead, let the `time_budget` step run in report mode for one week of hand-backs and record in design.md Decision 6, as `MEASURED <date>`: the files it would have refused, the files it flagged as load, and the hand-backs it would have refused out of the total. Add one line to `docs/agents/measurements.md`. Done when design.md holds the three figures and a decision: switch to enforcing, or widen the margin with a reason. {tier: standard}
  {no-behavior: a measurement; no logic}
- [ ] 7.2 Switch `GATEHOUSE_TIME_BUDGET` to enforcing. Done when a fixture hand-back that slows a file by half is refused with the `fix:` line, through the real gate and not a unit test.
- [ ] 7.3 Land the branch through the landing queue. Done when the landing log shows `mix prepush` green and every `time.ceiling` row is at or under its seeded value. {tier: standard}
  {no-behavior: a landing}

## 8. Gates

- [ ] 8.1 Run `mix precommit`, `mix openspec.check` and `openspec validate make-tests-fast-by-construction --strict`; verify each exits 0. {tier: standard}
  {no-behavior: gate runs; no logic}
