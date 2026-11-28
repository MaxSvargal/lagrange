## 1. A step runs every time it is run

- [x] 1.1 In `packages/gatehouse/test/gatehouse/gates_test.exs`, add a case first: a step whose first run fails with a build-race message and whose task counts its runs is run through the gate; the task runs twice and the step's outcome is the second run's. It is red on `main` (the second run is `:noop` and passes). Then make both `task/2` helpers (`packages/gatehouse/lib/gatehouse/steps.ex:448`, `ops/lib/gates.ex:991`) call `Mix.Task.rerun/2`. Verify the case and `cd packages/gatehouse && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/gates_test.exs test/gatehouse/build_race_test.exs`. {tokens: 35000}
  Fault-injection plan: set the helper back to `Mix.Task.run/2`; the task runs once and the case fails.
  Fault-injection: ran the case with the helper on `Mix.Task.run/2` (the code on `main`); the second run was `:noop` and the step passed, so the case failed.
  Caught-by: the new retry case in `packages/gatehouse/test/gatehouse/gates_test.exs`.
- [x] 1.2 In the same file, add a case first: a step whose run returns `:noop` is reported failed with "the step ran nothing". It is red on `main`. Then add the `:noop` clause to `outcome/2` (`packages/gatehouse/lib/gatehouse/gates.ex:557`). Verify the gatehouse suite. {tokens: 15000}
  Fault-injection plan: drop the `:noop` clause; the step passes and the case fails.
  Fault-injection: ran the case without the `:noop` clause (the code on `main`); the step was `:ok` and the case failed.
  Caught-by: the new `:noop` case in `packages/gatehouse/test/gatehouse/gates_test.exs`.

## 2. One base for test ordering

- [x] 2.1 In `packages/gatehouse/test/gatehouse/tests/risk_order_test.exs` and `quarantine_test.exs`, add a case first: in a repository with `GATEHOUSE_BASE` set to a branch other than `origin/main`, the changed files and the merge base are taken against that branch. Both are red on `main`. Then replace the hard-coded `origin/main` at `tests/risk.ex:80` and `tests/quarantine.ex:300` with `Gatehouse.Base.ref(root)`. Verify both test files. {tokens: 25000}
  Fault-injection plan: put `origin/main` back in `risk.ex:80`; the risk case ranks the wrong file first.
  Fault-injection: ran both cases with `origin/main` hard-coded (the code on `main`); the risk case listed `.gatehouse.exs`, `a.ex` and `b.ex`, and the quarantine case took lines 2 and 3.
  Caught-by: the new base case in `packages/gatehouse/test/gatehouse/tests/risk_order_test.exs`.
  Oracle: `git grep -n '"origin/main"' packages/gatehouse/lib/gatehouse/tests` finds nothing.

## 3. Gates

- [x] 3.1 Run `mix gatehouse.openspec.task_commit fail-a-gate-step-that-ran-nothing --ticked` (Bash timeout 600000). Verify it exits 0. {no-behavior: gate runs} {tokens: 15000}
