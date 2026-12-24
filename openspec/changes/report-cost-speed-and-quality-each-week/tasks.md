## 1. Outcomes and defects

- [x] 1.1 Write `verification/FR-1130/S1` to `S3` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/metrics_test.exs`, S1 and S2 over fixture event lists passed to `Gatehouse.OpenSpec.Metrics.week/2`, S3 over a fixture repository the test builds with git; all red on `main`, where the module does not exist. Then add the module and the outcomes of design D1 and D2. Verify S1 to S3. Oracle: attempts cut by head instead of by passing run give 6 attempts and fail S1; a change lead time measured from the lane start gives 90 and fails S3.
  Verify: `verification/FR-1130/S1` to `S3` pass; red before `Gatehouse.OpenSpec.Metrics` existed (UndefinedFunctionError on `week/2`). S3 reads a fixture repository through `Metrics.History.read/3`.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/metrics/outcomes.ex -- attempts_of/2 cut each run into its own attempt instead of cutting after each passing run
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/metrics_test.exs:46 -- "attempts, not heads"
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/metrics/outcomes.ex -- change_lead/3 measured from the lane's first commit instead of the approval commit
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/metrics_test.exs:69 -- "lead time and rework"
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/metrics/outcomes.ex -- attempts_of/2 ignored `step_flake` events in the adjusted rate
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/metrics_test.exs:53 -- "a flake does not count against the first pass"
- [x] 1.2 Write `verification/FR-1131/S1` to `S3` first in the same file; red on `main`. Then add the defects of design D3. Verify S1 to S3. Oracle: attributing to the last landing before `B` passes S1 and fails S2's ambiguity; a rule that ignores `step_flake` counts S3's first history and fails it.
  Verify: `verification/FR-1131/S1` to `S3` pass with FR-1130's; red before `Metrics.Defects` was wired (no `defects` key in the report).
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/metrics/defects.ex -- attribute/2 gave the defect to the last landing before the red head
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/metrics_test.exs:134 -- "two landings make it ambiguous"
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/metrics/defects.ex -- figures/1 ignored `step_flake` events
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/metrics_test.exs:149 -- "flakes and environments are not defects; a revert is"
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/metrics/defects.ex -- excused?/4 did not excuse an `environment` outcome
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/metrics_test.exs:149 -- "flakes and environments are not defects; a revert is"

## 2. Cost, waits, reliability, review

- [x] 2.1 Write `verification/FR-1132/S1` to `S4` first in the same file; red on `main`. Then add design D4. Verify S1 to S4. Oracle: dividing by landed instead of accepted tasks gives 2.50 and fails S1; adding overhead to the change gives 10.00 and fails S2; treating null USD as zero prints `2.00` and fails S4.
  Verify: `verification/FR-1132/S1` to `S4` pass with FR-1130's and FR-1131's; red before `Metrics.Cost` was wired (no `cost` key in the report).
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/metrics/cost.ex -- figures/1 divided the spend by landed instead of accepted tasks (2.50)
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/metrics_test.exs:183 -- "a reverted task is spend without acceptance"
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/metrics/cost.ex -- figures/1 added the overhead to each change's cost (10.00)
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/metrics_test.exs:192 -- "subagents count, the orchestrator is overhead"
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/metrics/cost.ex -- sum/1 counted no unpriced events, so null USD read as zero
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/metrics_test.exs:215 -- "unpriced usage is a lower bound"
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/metrics/cost.ex -- accepted?/3 accepted a critical change with no person acceptance
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/metrics_test.exs:205 -- "critical work waits for the person"
- [x] 2.2 Write `verification/FR-1133/S1` to `S3` first in the same file; red on `main`. Then add design D5. Verify S1 to S3. Oracle: a median by nearest rank gives 0 or 10 and fails S1's 5; counting every question instead of those under a never-ask brief gives 2 and fails S2; a share over all findings including undisposed ones fails S3 when the fixture adds one undisposed finding.
  Verify: `verification/FR-1133/S1` to `S3` pass with FR-1130 to FR-1132's; red before `Metrics.Operations` was wired (no `waits`, `reliability` or `review` key).
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/metrics/operations.ex -- waits/1 took the median by nearest rank (10, not 5)
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/metrics_test.exs:228 -- "waits by kind and open person items"
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/metrics/operations.ex -- sums/1 counted every question, not only those under a never-ask brief (2)
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/metrics_test.exs:256 -- "reliability per lane counts questions under a never-ask brief"
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/metrics/operations.ex -- review/2 divided confirmed findings by all findings, undisposed included (0.6)
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/metrics_test.exs:284 -- "review confirmed share and misses"

## 3. The command and its targets

- [x] 3.1 Write `verification/FR-1134/S1` to `S4` first in `packages/gatehouse_openspec/test/mix/tasks/gatehouse_metrics_test.exs` over fixture repositories the test builds; red on `main`. Then add `mix gatehouse.metrics`, the printer, `ops/baselines/metrics.tsv` handling with `--write` and `--raise`, `--repo` and the `metrics_week` event by design D6. Verify S1 to S4. Oracle: a command that exits 1 on a missed target fails S1; `--write` that takes the best week instead of the worst sets 40 and fails S2; a ratio printed for 3 landings fails S3.
  Verify: `verification/FR-1134/S1` to `S4` pass over fixture repositories; red before `mix gatehouse.metrics` existed (no such task).
  Fault-injection: packages/gatehouse_openspec/lib/mix/tasks/gatehouse.metrics.ex -- report/3 exited 1 when a line read MISSED
  Caught-by: packages/gatehouse_openspec/test/mix/tasks/gatehouse_metrics_test.exs:65 -- "a missed target does not fail"
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/metrics/targets.ex -- worst/2 took the best of four weeks for a lower-is-better metric (40)
  Caught-by: packages/gatehouse_openspec/test/mix/tasks/gatehouse_metrics_test.exs:86 -- "targets only tighten without a change"
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/metrics/report.ex -- values/1 never marked a week thin, so 3 landings printed a ratio
  Caught-by: packages/gatehouse_openspec/test/mix/tasks/gatehouse_metrics_test.exs:106 -- "a thin week and the data line"
  Fault-injection: packages/gatehouse_openspec/lib/mix/tasks/gatehouse.metrics.ex -- report/3 printed the text under `--json`
  Caught-by: packages/gatehouse_openspec/test/mix/tasks/gatehouse_metrics_test.exs:134 -- "several repositories"
- [ ] 3.2 Seed `ops/baselines/metrics.tsv` with the figures of the first full week after `record-agent-work-in-one-event-shape` lands, owner this change, and record them as MEASURED in `docs/agents/measurements.md` with the hand-measured baselines of this design. {tier: standard}
  {no-behavior: data and a measurement}
  Blocked: `record-agent-work-in-one-event-shape` is implemented on this lane but not on the base, so no full week of events exists yet; seed the file and the MEASURED row from the first full week after it lands.
- [ ] 3.3 Add the weekly step to `lagrange-orchestrator`: run `mix gatehouse.metrics`, name each `MISSED` target in the plan with a lane or a person item, and raise the skill's version. Add the `--json` run to the nightly rung once `give-every-repository-one-gate-ladder-and-lane-worker` is on the base. Verify the skill's tests and `mix docs.rules`. {tier: standard}
  {no-behavior: skill text and a ladder row}
  Done: the weekly step is in `lagrange-orchestrator` (SKILL.md "Weekly report", `references/tools.md`); its skill tests pass and `mix docs.rules` holds its ceiling.
  Blocked: the nightly `--json` rung waits for `give-every-repository-one-gate-ladder-and-lane-worker`, which is not on the base; `mix gatehouse.metrics --json` is ready for it (asserted in `verification/FR-1134/S4`).

## 4. Gates

- [x] 4.1 Run `mix precommit`, `mix gatehouse.openspec.ids` and `openspec validate report-cost-speed-and-quality-each-week --strict`. Verify each exits 0.
  {no-behavior: gate runs; no logic}
  Verify: `mix precommit` exits 0 (last row `dead_paths ok`), `mix gatehouse.openspec.ids` prints `id collisions: 0`, and `openspec validate report-cost-speed-and-quality-each-week --strict` prints `Change 'report-cost-speed-and-quality-each-week' is valid`.
