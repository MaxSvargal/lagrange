## 1. Baseline

- [x] 1.1 {no-behavior: measurement; its result edits design.md Evidence} Read the dev1 prepush logs (`~/loops/logs/prepush-*.log`, read only) of the last 7 days. For each Lagrange suite run with an `affected` overload rerun, record the first-run seconds, the rerun seconds, the rerun result, and whether the first run held a "fails alone" test. Record the counts and seconds with `MEASURED <date>` in `docs/agents/measurements.md` under this change, and fill the table in design.md, Evidence. Verify the row and the table name every rerun the logs hold. {tokens: 15000}

## 2. The rerun reruns only what load can change (`testing/FR-1422`)

- [x] 2.1 Write `testing/FR-1422/S1` to `S3` first in `packages/gatehouse/test/gatehouse/gates_overload_scope_test.exs` over the two-seat fixture of `gates_overload_test.exs` (`testing/FR-1349`), with a stub suites step whose result carries `stats` `"fails_alone"` and `"not_passed"`, and a stub rerun that records its argv. S1 is red on the base, where the step reruns with `--all`. Then put the two keys into the suites step's result in `Gatehouse.Tests.Lanes` (design D1), skip the rerun of a result with `"fails_alone"` in `Gatehouse.Gates.Overload.apply/4` with the report line (D3), and pass `--files` from `"not_passed"` to the local and remote rerun (D2, D4). Verify S1 to S3, `gates_overload_test.exs` and `gates_test.exs`. Oracle: an `apply/4` that reruns before reading `"fails_alone"` starts a wait in S1; a rerun that keeps `--all` runs more than 3 files in S2. {tokens: 50000}
  Fault-injection: packages/gatehouse/lib/gatehouse/gates/overload.ex -- `overload?/3` without its `proven(result) == []` clause, so a red with `"fails_alone"` reran
  Caught-by: packages/gatehouse/test/gatehouse/gates_overload_scope_test.exs -- "a red proven alone is not rerun"
- [x] 2.2 After 2.1, add `--files` to `mix gatehouse.step` for a suites step and refuse it, naming the step, for any other step. Add the files to the `step:` request of `Gatehouse.HeavyRun.Remote`. Write the refusal's case first in a new `packages/gatehouse/test/mix/tasks/gatehouse_step_files_test.exs`, red on the base. Verify that file and `packages/gatehouse/test/gatehouse/step_run_test.exs`. Oracle: `--files` given to `format` runs `format`. {tokens: 25000}
  Fault-injection: packages/gatehouse/lib/gatehouse/step_run.ex -- `with_files/2` without its `suites: true` match, so `--files` given to `format` ran `format`
  Caught-by: packages/gatehouse/test/mix/tasks/gatehouse_step_files_test.exs -- "--files is refused for a step that is not a suites step"
- [x] 2.3 {no-behavior: docs} After 2.1, add one line on the overload rerun of `affected` to `docs/agents/gates.md` and the `--files` line to the `mix gatehouse.step` moduledoc. Verify `mix precommit` passes `doc_links`. {tokens: 5000}

- [x] 2.4 Hotfix (lane slotacct-1202, RESHER loop a5c730fc on 2026-12-01: a 2857 s red reran and lane-gate stopped it at its 3600 s wall): write `testing/FR-1422/S4` first in `packages/gatehouse/test/gatehouse/gates_overload_until_test.exs`, red on the base, then skip the rerun in `Gatehouse.Gates.Overload.apply/4` when now plus the first run's seconds is past `GATEHOUSE_RERUNS_UNTIL`, keeping the red with the line. Verify `cd packages/gatehouse && mix test test/gatehouse/gates_overload_until_test.exs test/gatehouse/gates_overload_test.exs test/gatehouse/overload_refused_test.exs` green (9 tests). {tokens: 15000}
  Fault-injection: packages/gatehouse/lib/gatehouse/gates/overload.ex:155 -- compare only now with the rerun time, ignoring the first run's seconds; the 2857 s red reruns
  Caught-by: packages/gatehouse/test/gatehouse/gates_overload_until_test.exs -- testing/FR-1422/S4, "a red as long as the time left before the rerun time stays red, not rerun"

## 3. Measure

- [x] 3.1 {no-behavior: measurement} After 2.1 and 2.2 reach dev1, count over the first 30 Lagrange suite runs, as task 1.1 does: overload reruns of `affected`, their seconds, and the reds not rerun because a test failed alone. Record them with `MEASURED <date>` beside 1.1 and compare them with proposal.md, Metric. Verify the row is there. {tokens: 10000} {tier: standard} {no-behavior: moved to verify-finished-changes-on-their-hosts}

## 4. Gates

- [x] 4.1 {no-behavior: gate runs; no logic} Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate rerun-an-overload-red-only-where-load-can-change-it --strict`. Verify each exits 0. {tokens: 10000} {tier: standard}
  Verified: the commit gate (`mix precommit`) was green on 2026-12-29 on tree d71db2f435ec, which holds this change; on that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions.
