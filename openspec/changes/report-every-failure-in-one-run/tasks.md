## 1. The mode

- [ ] 1.1 Write `gates/FR-019/S1` to `S4` first in `packages/gatehouse/test/gatehouse/tests/keep_going_test.exs` over fixture lanes and steps; red while the lanes stop after the first failure whatever the markers. Then add the mode function of design D1 to `Gatehouse.Tests.Lanes` and use it where the gate starts steps. Verify S1 to S4 and `testing/FR-1073/S4`. Fault-injection plan: read `GATEHOUSE_LOOP` and not `GATEHOUSE_REFERENCE`; S3's reference case fails. Oracle: starting every lane in every mode passes S1 and S3 and fails S2, which asserts the third lane does not start with no marker. {tier: standard}
  Blocked: waits for `speed-up-the-dev-loop` (`testing/FR-1073`) to land.

## 2. The report

- [ ] 2.1 Write `gates/FR-020/S1` to `S6` first in `packages/gatehouse/test/gatehouse/failure_report_test.exs` over fixture runs; red with no module. Then add `Gatehouse.FailureReport` (build, atomic write, history of twenty) by design D2, read the lane's seed and failing tests where `Lanes` reads the log, and print the `failure_report` line in `--json`. Verify S1 to S6. Fault-injection plan: write the file in place; S1's concurrent reader sees a half file. Oracle: asserting the file exists passes a report with no seed, so S1 asserts each failure's seed against the one the fixture lane printed. {tier: standard}
- [ ] 2.2 Write a case in `packages/lagrange_test_kit/test/database_describe_test.exs` first (the four settings of a running kit server); then add `LagrangeTestKit.Database.describe/1` and call it from the report when the run used a server. Verify the case and `gates/FR-020/S2`. Fault-injection plan: read the settings from the template database's `pg_settings` snapshot of another server; S2 fails on `fsync`. Oracle: a constant map of the tuned values passes the tuned server and fails a fixture server started with `fsync` on. {tier: standard}
- [ ] 2.3 Write a case in `packages/lagrange_loop/test/lagrange/loop/gate_report_test.exs` first: `Gate.parse/2` on `--json` output that ends with the `failure_report` line returns the same findings as without it. Then make `Gate.parse/2` ignore the line and add the shared decode function of design Enforcement. Verify the case and the existing gate tests. Fault-injection plan: let the path line pass the `name`/`status` filter; the case fails on a phantom step. Oracle: feeding the report of a real fixture run, not a hand-written line, so a renamed field breaks it.

## 3. The variants

- [ ] 3.1 Write `gates/FR-021/S1` to `S3` first in `packages/gatehouse/test/gatehouse/tests/repeat_variants_test.exs` with a fake `mix` that prints its environment and arguments; red while every run uses the defaults. Then add the variants of design D3 to `Gatehouse.Tests.Repeat`, pass the failing run's variant to the rerun of `testing/FR-079`, and name it in the report. Verify S1 to S3 and `testing/FR-903` and `FR-079` scenarios. Fault-injection plan: apply the variant to the first run only; S1 fails on the third. Oracle: asserting the argument list passes while `ELIXIR_ERL_OPTIONS` goes unset, so the fake `mix` also prints that variable. {tier: standard}
  Blocked: waits for `run-every-gate-in-one-reference-environment` (the marker) to land.

## 4. The class and the owner

- [ ] 4.1 Write `gates/FR-022/S1` and `S2` first in `packages/gatehouse/test/gatehouse/failure_report_flake_test.exs` over fixture tests; red while the report has no class. Then rerun a failed test with the failing seed and variant, class it by design D4, write the one `testing/FR-1083` event, and leave the step `warned` for a `flake`. Verify S1 and S2 and `testing/FR-1006/S1`. Fault-injection plan: rerun with a fresh seed; S1's seed-bound fixture passes and is called `fail`. Oracle: counting events by test key passes S1 and writes two when the report is built twice, so S1 builds it twice.
  Blocked: waits for `keep-one-flake-ledger-and-owned-quarantines` (`testing/FR-1083`) to land.
- [ ] 4.2 Write `gates/FR-022/S3` to `S5` first in the same file over a fixture `openspec/changes` tree, an archived change and none; then add the owner lookup and the printed tag. Verify S3 to S5 and that no tracked file changed in the fixture. Fault-injection plan: read `openspec/changes/archive/**`; S5 fails. Oracle: a lookup by change name instead of the file path passes S3 and names an unrelated change in S4, whose fixture has a change with a similar name. {tier: standard}

## 5. The loop

- [ ] 5.1 Write `coding-loop/FR-220/S1`, `S4` and `S5` first in `packages/lagrange_loop/test/lagrange/loop/gate_report_test.exs`; then make `Gate.check/4` read the report into `fail` entries, `not_run` and `failing_keys`, build the repair task from all `fail` entries, and add the plan task for a flake with no owner. Verify the three scenarios and the existing `Finish.repair_task` tests. Fault-injection plan: list only the first `fail` entry; S1 fails. Oracle: counting the names in the task passes with two names of three, so S1 asserts each test key. {tier: standard}
- [ ] 5.2 Write `coding-loop/FR-220/S2` and `S3` first in `packages/lagrange_loop/test/lagrange/loop/runner_repair_test.exs` with a fake check that returns scripted failing sets; then add the strict-subset rule to `Runner.repair/6` by design D5. Verify S2 and S3 and the existing repair tests. Fault-injection plan: compare set sizes instead of subsets; S3's swap case (same size, other tests) is wrongly free. Oracle: a count-only comparison passes S2 and fails S3 on that swap. {tier: standard}

## 6. Gates

- [ ] 6.1 After the first reference runs, read the kept reports and the loop's repair events, and write the rounds to green, the repairs spent per lane and the duration of a keep-going run as `MEASURED` rows in `docs/agents/measurements.md`; add one paragraph to `docs/agents/gates.md` on the modes and the report. Verify the rows carry date, host and head. {no-behavior: a measurement and a document} {tier: standard}
- [ ] 6.2 Run `mix precommit`, `mix openspec.check` and `openspec validate report-every-failure-in-one-run --strict`; verify each exits 0. {no-behavior: gate runs; no logic} {tier: standard}
