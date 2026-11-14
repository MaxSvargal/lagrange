## 1. Cheap tier

- [ ] 1.1 Measure the idle reference of design D2 on the loop host: three runs of `mix gatehouse.run precommit --all --json` in a scratch checkout of the lane's base, in `lagrange-runs.slice`, each started only at a 1-minute load under 16, read from the summary table. Record each step's median as `MEASURED <date>` in the design's table with the load, and list the steps at or under 15 s. Verify the list names every candidate of D2 with its median. {no-behavior: a measurement; the logic is graded by 1.2 to 1.4}
- [ ] 1.2 Write `testing/FR-1292/S1` and `S2` first in `packages/gatehouse/test/gatehouse/gates_tier_test.exs` with stub steps of set durations; S1 is red on the base, where `slow` runs and the run takes 30 s. Then add `tier` to `Gatehouse.Step` and the extra `needs` of design D1 in `Gatehouse.Gates.waits/1`. Verify S1, S2, `gates_test.exs`, `gates_outcome_test.exs` and `gates_beside_test.exs`. Fault-injection plan: add the cheap steps to `after` instead of `needs`; S1's `slow` runs and reports its own result. Oracle: a barrier that stops at the first cheap red fails S1's count of three findings.
- [ ] 1.3 Write `testing/FR-1292/S3` first in the same file, red while the switch is unknown. Then read `GATEHOUSE_TIERS` by design D3. Verify S3. Fault-injection plan: read the switch once at compile time; a test that sets it at run time fails S3. Oracle: an off switch that also drops declared `needs` lets `format` start before `compile` in `gates_test.exs`.
- [ ] 1.4 Write `testing/FR-1292/S4` first in `packages/gatehouse/test/gatehouse/table_tier_test.exs` over a fixture ledger. Then print the tier and the warning of design D2 in `mix gatehouse.table`. Verify S4 and the existing table tests. Fault-injection plan: take the mean instead of the median; a fixture with one 900 s outlier and 19 rows of 2 s warns. Oracle: S4's second fixture (median 40 s) prints no warning.
- [ ] 1.5 Mark the steps task 1.1 listed `tier: :cheap` in `Gatehouse.Steps` (the preset's built-ins) and in `Ops.Gates`, and write `verification/FR-044/S3` in `packages/gatehouse/test/gatehouse/gates_test.exs` with a fixture tree holding an unformatted file and a broken gettext extraction. Verify S3, `verification/FR-044/S1` and `S2`, and `mix gatehouse.table` showing the tier. Fault-injection plan: leave `format` unmarked; S3 reports `gettext` failed instead of skipped. Oracle: a barrier added in `fan_out/1` for `:reads` steps only leaves `gettext` (a `:writes` step) running, and S3 fails.

## 2. One file memo per run

- [ ] 2.1 Write `testing/FR-1293/S1` and `S2` first in `packages/gatehouse/test/gatehouse/run_memo_test.exs` with a counting reader seam in `Gatehouse.SourceCache`; S1 is red on the base, where each step reads each file. Then make the run's memo in `Gatehouse.Gates.run/2` and join it in each step's `Task` by design D4. Verify S1, S2 and the existing `source_rules`, `text`, `dead_paths` and `prompt_names` tests. Fault-injection plan: join the memo in the first started step only; S1's read count rises for the other three. Oracle: the four steps' JSON findings on the Lagrange tree before and after the change are equal byte for byte.
- [ ] 2.2 Measure on the loop host, as in the design's Measurements: the seven always-run steps' summed seconds over a day of passed precommit runs, and the gate VM's peak memory of one `--all` run before and after. Record both as `MEASURED <date>` with the load. Verify the sum is compared with the 901.5 s baseline and the target. {no-behavior: a measurement}

## 3. The loop formats before its gate

- [ ] 3.1 Write `coding-loop/FR-452/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/preformat_test.exs` with a stand-in agent CLI, a stand-in gate and a recording `mix`; S1 is red on the base, where the gate fails on the unformatted file. Then add the pre-gate format of design D5 to `Lagrange.Loop.Runner.checked/7`. Verify S1 to S3 and `runner_test.exs`. Fault-injection plan: pass every changed file to `mix format`, `.md` included; S1's event counts two files. Oracle: a pre-format that runs after `run_check/2` passes S3 and fails S1.

## 4. Thresholds

- [ ] 4.1 A week after 1.5 and 3.1 are on the loop host, rerun the design's queries and log scan over that week and record, as `MEASURED <date>`: failed and passed runs with median, p90 and hours; the wall of runs whose first red is cheap; the cheap tier's wall; format reds at the gate. Verify each row of the design's Thresholds has a measured value beside its target. {no-behavior: a measurement}

## 5. Gates

- [ ] 5.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate run-a-gates-cheap-tier-first --strict`. Verify each exits 0. {no-behavior: gate runs; no logic}
