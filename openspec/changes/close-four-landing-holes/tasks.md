## 1. Landing rehearses the missing

- [x] 1.1 Write `coding-loop/FR-266/S1` first in `ops/test/land_test.exs`: an open change touching `packages/lagrange_loop/lib` with no `rehearsal.txt` is rehearsed and its file committed; red while `LoopRehearsal.stale/1` lists only changes holding a file. Then make landing rehearse the changes the `loop.rehearsal` step would fail on. Verify with `cd ops && mix test test/land_test.exs test/loop_rehearsal_scope_test.exs`. Verify: the 20 tests of `land_test.exs` pass.
  Fault-injection: ops/lib/land.ex -- `LoopRehearsal.pending(dir)` replaced by `LoopRehearsal.stale(dir)`
  Caught-by: ops/test/land_test.exs -- "a change with no rehearsal is rehearsed with the stale ones"

## 2. task_commit runs test_integrity

- [x] 2.1 Write `coding-loop/FR-267/S1` first in `packages/gatehouse_openspec/test/task_commit_test.exs`: a staged diff that deletes assertions makes `task_commit` refuse with the step's message and commit nothing; red while it commits. Then run `Gatehouse.SourceRules.TestIntegrity` as an agent in the task before the commit. Verify with `cd packages/gatehouse_openspec && MIX_DEPS_PATH=../../deps mix test test/task_commit_test.exs`. Verify: the 7 tests of `task_commit_test.exs` pass.
  Fault-injection: packages/gatehouse_openspec/lib/mix/tasks/gatehouse.openspec.task_commit.ex -- the code before this task, with no `test_integrity` run (the test was red: status 0 and a commit)
  Caught-by: packages/gatehouse_openspec/test/task_commit_test.exs -- "a task commit that deletes assertions is refused with nothing committed"

## 3. A mirror-only row

- [ ] 3.1 Write `deployment/FR-305/S1` and `S2` first in `packages/lagrange_host/test/loop_checkout_test.exs`: the row check refuses a `checkout` that is no boolean, and the role's checkout list leaves out a `checkout: false` row while mirrors and rewrites still list it; red while neither exists. Then add the field to `LoopRows`, filter the checkout loop in `account.yml`, and document it in `defaults/main.yml` and `usage-rules/hosts.md`. Verify with `cd packages/lagrange_host && MIX_DEPS_PATH=../../deps mix test test/loop_checkout_test.exs test/loop_git_insteadof_test.exs`.
