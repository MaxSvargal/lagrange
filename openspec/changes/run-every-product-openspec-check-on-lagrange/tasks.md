## 1. One check list

- [x] 1.1 Write a test first in `ops/test/gates/preset_coverage_test.exs`: every module in `Gatehouse.OpenSpec.checks/0` is the check of a step in `Ops.Gates.list(:openspec_check)` or a key of `Ops.Gates.preset_skips/0`. It is red, naming the five missing checks. Then add the five to the `:openspec_check` list with a `fix:` line each. Verify `cd ops && MIX_DEPS_PATH="$PWD/../deps" mix test test/gates/preset_coverage_test.exs test/learn_steps_test.exs test/openspec_check_budget_test.exs` and that `mix openspec.check` lists the five. {tokens: 25000}
  Fault-injection plan: leave `DesignBytes` out of the list; the coverage case fails, naming it.
  Caught-by: the OpenSpec case in `ops/test/gates/preset_coverage_test.exs`.
  Fault-injection: ran the case before the checks were added; it failed naming `DesignBytes`, the other four, and `Gatehouse.OpenSpec.GraderRefs`, which Lagrange ran only as a fix, so it is added as a check too.

## 2. Gates

- [x] 2.1 Run `mix gatehouse.openspec.task_commit run-every-product-openspec-check-on-lagrange --ticked` (Bash timeout 600000). Verify it exits 0. {no-behavior: gate runs} {tokens: 15000}
