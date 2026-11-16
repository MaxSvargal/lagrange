## 1. Landing rehearses the missing

- [x] 1.1 Write `coding-loop/FR-266/S1` first in `ops/test/land_test.exs`: an open change touching `packages/lagrange_loop/lib` with no `rehearsal.txt` is rehearsed and its file committed; red while `LoopRehearsal.stale/1` lists only changes holding a file. Then make landing rehearse the changes the `loop.rehearsal` step would fail on. Verify with `cd ops && mix test test/land_test.exs test/loop_rehearsal_scope_test.exs`. Verify: the 20 tests of `land_test.exs` pass.
  Fault-injection: ops/lib/land.ex -- `LoopRehearsal.pending(dir)` replaced by `LoopRehearsal.stale(dir)`
  Caught-by: ops/test/land_test.exs -- "a change with no rehearsal is rehearsed with the stale ones"

## 2. task_commit runs test_integrity

- [x] 2.1 Write `coding-loop/FR-267/S1` first in `packages/gatehouse_openspec/test/task_commit_test.exs`: a staged diff that deletes assertions makes `task_commit` refuse with the step's message and commit nothing; red while it commits. Then run `Gatehouse.SourceRules.TestIntegrity` as an agent in the task before the commit. Verify with `cd packages/gatehouse_openspec && MIX_DEPS_PATH=../../deps mix test test/task_commit_test.exs`. Verify: the 7 tests of `task_commit_test.exs` pass.
  Fault-injection: packages/gatehouse_openspec/lib/mix/tasks/gatehouse.openspec.task_commit.ex -- the code before this task, with no `test_integrity` run (the test was red: status 0 and a commit)
  Caught-by: packages/gatehouse_openspec/test/task_commit_test.exs -- "a task commit that deletes assertions is refused with nothing committed"

## 3. A mirror-only row

- [x] 3.1 Write `deployment/FR-305/S1` and `S2` first in `packages/lagrange_host/test/loop_checkout_test.exs`: the row check refuses a `checkout` that is no boolean, and the role's checkout list leaves out a `checkout: false` row; red while neither exists. Then add the field to `LoopRows`, define `lagrange_loop_checkout_repos` in `defaults/main.yml` and loop over it in `account.yml`. Verify with `cd packages/lagrange_host && MIX_DEPS_PATH=../../deps mix test --include local_play test/loop_checkout_test.exs test/loop_git_insteadof_test.exs`. Verify: the 9 tests of the three loop row files pass.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/defaults/main.yml -- the list without the `checkout: false` filter, and `LoopRows` without the boolean check (both tests were red before)
  Caught-by: packages/lagrange_host/test/loop_checkout_test.exs -- "a checkout: false row is left out of the checkouts and the account loop reads the list"

## 4. zip on the loop host

- [x] 4.1 Write a test first in `packages/lagrange_host/test/base_packages_test.exs` that the loop play's `lagrange_base_extra_packages` and the molecule scenario list `zip`; red while neither does. Then add `zip` to `playbook.ex` and `molecule/loop_host/loop.yml` (`priv/molecule/packages.list` holds role-declared packages only, so it is unchanged). Verify with `cd packages/lagrange_host && MIX_DEPS_PATH=../../deps mix test test/base_packages_test.exs`. Verify: the 2 tests pass.
  Fault-injection: packages/lagrange_host/lib/lagrange_host/playbook.ex -- the list without `zip` (the test was red before)
  Caught-by: packages/lagrange_host/test/base_packages_test.exs -- "the loop play and its molecule scenario install zip"

## 5. Record a product's prepush pass

- [x] 5.1 Write `testing/FR-1191/S1` first in `packages/gatehouse/test/gatehouse/push_record_test.exs`: the task refuses a dirty tree with no ledger and records a clean one; red while the task is missing. Then add `mix gatehouse.passed.record` over `Gatehouse.Gates.record_commit/3` and note in `packages/gatehouse/usage-rules.md` that a product alias ends with it. Verify with `cd packages/gatehouse && MIX_DEPS_PATH=../../deps mix test test/gatehouse/push_record_test.exs`. Verify: the 6 tests pass.
  Fault-injection: packages/gatehouse/lib/mix/tasks/gatehouse.passed.record.ex -- the task absent (the test was red with UndefinedFunctionError)
  Caught-by: packages/gatehouse/test/gatehouse/push_record_test.exs -- "mix gatehouse.passed.record records a clean tree and refuses a dirty one"
