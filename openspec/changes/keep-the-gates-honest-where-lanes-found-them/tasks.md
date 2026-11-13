## 1. Shell scripts by shebang

- [x] 1.1 Write `testing/FR-1259/S1` and `S2` first (`diff_test.exs`, `shellcheck_step_test.exs`), red on `main`; then add `Gatehouse.Shellcheck.shebang?/1` and use it in `Gatehouse.Planner.Diff` and the whole run. Verify S1 and S2.
  Fault-injection: packages/gatehouse/lib/gatehouse/shellcheck.ex and planner/diff.ex -- restored to `.sh` only
  Caught-by: packages/gatehouse/test/gatehouse/planner/diff_test.exs -- "shellcheck takes an extension-less file with a shell shebang and no other"; packages/gatehouse/test/gatehouse/shellcheck_step_test.exs -- "a whole run reads a tracked extension-less file with a shell shebang"

## 2. Lint output only

- [x] 2.1 Write `testing/FR-1260/S1` and `S2` first in `ops/test/ansible_lint_script_test.exs`; then send the install output to a file and print it on failure only. Verify S1 and S2.
  Fault-injection: ops/scripts/ansible-lint.sh -- the install output sent to stderr again
  Caught-by: ops/test/ansible_lint_script_test.exs -- "a fresh collection install prints none of its lines"

## 3. One temporary folder per run

- [x] 3.1 Write `testing/FR-1261/S1` first in `ops/test/gates/package_tmp_dir_run_test.exs`; then tag the 145 files `tmp_dir: Gatehouse.Tests.TmpDir.run()`. Verify S1 and the suites of the ten packages.
  Fault-injection: packages/gatehouse/test/gatehouse/budget_test.exs:175 -- the tag restored to `@tag :tmp_dir`
  Caught-by: ops/test/gates/package_tmp_dir_run_test.exs -- "no package test tags :tmp_dir without the run folder"

## 4. The probe test and the environment

- [x] 4.1 In `packages/lagrange_host/test/host_probe_loop_test.exs` unset `CLAUDE_CONFIG_DIR` in the stubbed command's environment. Verify the file passes (16 tests) with `CLAUDE_CONFIG_DIR=/tmp/ccd-x` set.
  Fault-injection: the `{"CLAUDE_CONFIG_DIR", nil}` entry removed, `CLAUDE_CONFIG_DIR=/tmp/ccd-x` set
  Caught-by: packages/lagrange_host/test/host_probe_loop_test.exs -- `deployment/FR-255/S4` (two tests failed, 14 of 16 passed)

## 5. Gates

- [x] 5.1 Run `mix precommit`, `mix gatehouse.openspec.ids` and `openspec validate keep-the-gates-honest-where-lanes-found-them --strict`. Verify each exits 0. {no-behavior: gate runs; no logic}
