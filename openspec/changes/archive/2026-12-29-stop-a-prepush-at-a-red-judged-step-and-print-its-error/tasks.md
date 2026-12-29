## 1. The fast-red stop (`testing/FR-1321`)

- [x] 1.1 After the stop of `stop-a-prepush-at-its-first-cheap-red` (its task 2.1) lands, write `testing/FR-1321/S1` to `S4` first in `packages/gatehouse/test/gatehouse/gates_fast_red_test.exs` with stub steps of fixed durations; S1 red on that base, where an empty stage stops nothing. Then add the this-run condition of design D1 beside the stage in `Gatehouse.Gates`. Verify S1 to S4. Oracle: a condition that ignores `needs` stops the run in S3.
  Verified: `mix test` of `gates_fast_red_test.exs` S1 to S4, 4 passed. The stop is `Gatehouse.Gates` `cheap_red/4` of `testing/FR-1308` (built on server/main with `Gatehouse.Gates.Cheap`); `Cheap.fast_red/2` and `Cheap.fast?/2` add the this-run condition.
  Fault-injection: packages/gatehouse/lib/gatehouse/gates/cheap.ex -- `fast?/2` dropped the needs test (`step.needs -- ["compile"] == []`) and counted any fast red
  Caught-by: packages/gatehouse/test/gatehouse/gates_fast_red_test.exs -- "a red that needs more than compile stops nothing" (testing/FR-1321/S3)

## 2. The error text and its file (`testing/FR-1322`, `testing/FR-1323`)

- [x] 2.1 Write `testing/FR-1322/S1` to `S3` first in `packages/gatehouse/test/gatehouse/gates_summary_error_test.exs`; S1 and S2 red on the base, which prints the hint only. Then keep the step's error text in its result and print it in the row and the closing block (design D3). Verify S1 to S3 and `gates_test.exs`. Oracle: printing the full text breaks the 20-line bound in S2.
  Verified: `mix test` of `gates_summary_error_test.exs` S1 to S3 of FR-1322, 7 passed; `gates_test.exs`, `gates_outcome_test.exs` and `gates_fix_test.exs` fail the same 4 tests on the base when run from the repository root (the package helper that sets the process shell does not load there).
  Fault-injection: packages/gatehouse/lib/gatehouse/step_logs.ex -- `bound/1` returned every line, not the first 20
  Caught-by: packages/gatehouse/test/gatehouse/gates_summary_error_test.exs -- "long text is bounded to 20 lines and names the file" (testing/FR-1322/S2)
- [x] 2.2 After 2.1, write `testing/FR-1323/S1` to `S3` first in the same package, then write the failed step's log file and prune old runs (design D4), and name the path in the row. Verify S1 to S3 and the `testing/FR-1322/S2` path line. Oracle: writing a file for a passed step fails S2.
  Verified: `testing/FR-1323/S1` to `S3` in `gates_summary_error_test.exs`, 7 passed. The log writer shares its code path with 2.1 (`Gatehouse.StepLogs`, `Gatehouse.Gates.report/3`) and landed in the commit of 2.1.
  Fault-injection: packages/gatehouse/lib/gatehouse/step_logs.ex -- `write/3` wrote a run directory even when no step failed
  Caught-by: packages/gatehouse/test/gatehouse/gates_summary_error_test.exs -- "a passed step leaves nothing" (testing/FR-1323/S2)

## 3. Measure

- [x] 3.1 {no-behavior: measurement} After 1.1 reaches the Mac seat, force a red `loop.rehearsal` in a prepush and record the seconds from that red to the exit; oracle: under 60 s; `MEASURED <date>` in `docs/agents/measurements.md`. {tier: standard} {no-behavior: moved to verify-finished-changes-on-their-hosts}

## 4. Gates

- [x] 4.1 {no-behavior: gate runs; no logic} Run `mix precommit`, `mix gatehouse.openspec.ids` and `openspec validate stop-a-prepush-at-a-red-judged-step-and-print-its-error --strict`. Verify each exits 0.
  Verified: `mix precommit` exit 0, `openspec validate --strict` valid, `mix gatehouse.openspec.ids` 0 collisions, `mix gatehouse.openspec.check` clean, `mix gatehouse.handback` finished with no red and left the heavy tiers to dev1.
