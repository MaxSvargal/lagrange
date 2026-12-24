## 1. Host and run

- [ ] 1.1 Write `deployment/FR-352/S1` and `S2` first in `packages/lagrange_host/test/lagrange_host/loop_wrapper_test.exs`; red with no wrapper. Then add the wrapper to the `loop_host` role. Verify the file and the role's molecule scenario. Then replace the matching rule lines with one line "use `lagrange-loop`". {tokens: 60000} {tier: standard}
  Fault-injection: the wrapper skips the repository env file; S1 sees a missing variable.
  Caught-by: `packages/lagrange_host/test/lagrange_host/loop_wrapper_test.exs`.
- [ ] 1.2 Write `coding-loop/FR-330/S1` and `S2` first in `packages/lagrange_loop/test/mix/tasks/loop_detach_test.exs`; red with no `--detach`. Then add `--detach` and `restart`. Verify the file. Replace the server rule line with "use `run --detach`". {tokens: 60000} {tier: standard}
  Fault-injection: start the unit without `--user`; S1's unit is not found.
  Caught-by: `packages/lagrange_loop/test/mix/tasks/loop_detach_test.exs`.

## 2. Inbox, priority, approve

- [ ] 2.1 Write `coding-loop/FR-331/S1` and `S2` first in `packages/lagrange_loop/test/mix/tasks/loop_inbox_full_test.exs`; red with no `--full`. Then add `--for` and `--full`; record the command's wall time as `MEASURED` in `docs/agents/measurements.md` or the repo's equivalent. {tokens: 50000} {tier: standard}
  Fault-injection: truncate the ask at 200 characters; S1 counts 600.
  Caught-by: `packages/lagrange_loop/test/mix/tasks/loop_inbox_full_test.exs`.
- [ ] 2.2 Write `coding-loop/FR-332/S1`, `S2` and `FR-333/S1` first in `packages/lagrange_loop/test/lagrange/loop/priority_landing_test.exs`. Then land or record the priority and approve commits and name the subject. Verify the file. {tokens: 80000} {tier: standard}
  Fault-injection: keep the commit in the detached checkout; S1 finds the mirror unchanged.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/priority_landing_test.exs`.
- [ ] 2.3 Write `verification/FR-1193/S1` and `S2` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/approve_noop_test.exs`. Then change `report/2` of the approve task. Verify the file and the approve tests. {tokens: 40000} {tier: standard}
  Fault-injection: print "approved" for an unchanged change; S1 fails.
  Caught-by: `packages/gatehouse_openspec/test/gatehouse/open_spec/approve_noop_test.exs`.

## 3. Commit, worktree, landing

- [ ] 3.1 Write `verification/FR-1194/S1` and `S2` first in `packages/gatehouse_openspec/test/mix/tasks/commit_readonly_test.exs`. Then add `gatehouse.openspec.commit_readonly`; replace the trailer rule line in the skill with "use it". {tokens: 50000} {tier: standard}
  Fault-injection: skip the single-directory check; S2 commits.
  Caught-by: `packages/gatehouse_openspec/test/mix/tasks/commit_readonly_test.exs`.
- [ ] 3.2 Write `verification/FR-1195/S1` and `S2` first in `packages/gatehouse/test/mix/tasks/gatehouse_worktree_test.exs`. Then add `gatehouse.worktree`; replace the worktree and `MIX_ENV` rule lines in the skill. {tokens: 50000} {tier: standard}
  Fault-injection: run `npm ci` with no lockfile check; S2 fails.
  Caught-by: `packages/gatehouse/test/mix/tasks/gatehouse_worktree_test.exs`.
- [ ] 3.3 Write `coding-loop/FR-334/S1` and `S2` first in `packages/lagrange_loop/test/mix/tasks/loop_land_test.exs`. Then add `land --batch` over `Lagrange.Loop.Land`. Verify the file. {tokens: 80000} {tier: standard}
  Fault-injection: push main before the pass is imported; S2 finds main moved.
  Caught-by: `packages/lagrange_loop/test/mix/tasks/loop_land_test.exs`.

- [ ] 3.4 Write `coding-loop/FR-341/S1` first in `packages/lagrange_loop/test/mix/tasks/loop_stop_test.exs`; red with no `stop`. Then add `lagrange.loop stop LOOP`. Verify the file. {tokens: 50000} {tier: standard}
  Fault-injection: record a stopped loop as failed; S1 fails.
  Caught-by: `packages/lagrange_loop/test/mix/tasks/loop_stop_test.exs`.
- [ ] 3.5 Write `coding-loop/FR-342/S1` first in `packages/lagrange_loop/test/mix/tasks/loop_answer_resume_test.exs`. Then make `answer` resume the run. Verify the file. {tokens: 50000} {tier: standard}
  Fault-injection: answer without resuming; S1 finds the run still waiting.
  Caught-by: `packages/lagrange_loop/test/mix/tasks/loop_answer_resume_test.exs`.
- [ ] 3.6 Write `coding-loop/FR-343/S1` first in `packages/lagrange_loop/test/mix/tasks/loop_holds_test.exs`. Then add `lagrange.loop holds`. Verify the file. {tokens: 40000} {tier: standard}
  Fault-injection: omit the stream hold; S1 counts one row.
  Caught-by: `packages/lagrange_loop/test/mix/tasks/loop_holds_test.exs`.
- [ ] 3.7 Write `deployment/FR-355/S1` first in `packages/lagrange_host/test/mix/tasks/host_forward_log_test.exs`. Then add `host.forward_log`. Verify the file. {tokens: 40000} {tier: standard}
  Fault-injection: hide a failed forward; S1 lists nothing.
  Caught-by: `packages/lagrange_host/test/mix/tasks/host_forward_log_test.exs`.

## 4. Gates

- [ ] 4.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate pack-the-operator-steps-into-tasks --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {tokens: 10000} {tier: standard}
