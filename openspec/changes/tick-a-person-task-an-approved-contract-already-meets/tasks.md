## 1. The rule

- [ ] 1.1 Write `verification/FR-1368/S1` to `S4` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/met_person_tasks_test.exs` over fixture repositories with a committed base; all four are red with no `mix gatehouse.openspec.tick_met`. Then add `Gatehouse.OpenSpec.MetPersonTasks` and the mix task by design D1 to D3, and the rule's trailer entry of `Gatehouse.OpenSpec.TaskCommit` by D4. Oracle: a rule that reads only the `Command:` prefix passes S1 and fails S3's `&&` case; a rule that skips the status read passes S1 and fails S2; one that accepts any applied patch fails S4's `.gatehouse.exs` case. {tokens: 80000} {tier: standard}
  Verify: `cd packages/gatehouse_openspec && mix test test/gatehouse/open_spec/met_person_tasks_test.exs test/gatehouse/open_spec/task_commit_test.exs` green, and `mix gatehouse.openspec.task_commit C 1.1 --trailer "Tick-Rule: x"` still refused in the test.

## 2. The runner

- [ ] 2.1 After 1.1, write `coding-loop/FR-597/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/runner_met_person_task_test.exs` with the scripted coder; S1 is red while the runner skips 3.1. Then call the rule from `Lagrange.Loop.Runner.pick/2` before `skip/2` by design D5 and record `ticked_by_rule`. Oracle: a runner that ticks the task in the worktree without committing it passes the event assertion and fails S1's commit assertion; one that ticks every attended task fails S2. {tokens: 60000} {tier: standard}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/runner_met_person_task_test.exs` green, and the existing tests of `coding-loop/FR-235` green.

## 3. Figures and gates

- [ ] 3.1 Before 2.1 lands, run `mix gatehouse.openspec.tick_met` without `--commit` over every open change of Lagrange `main`, and count the person tasks ticked by hand with an orchestrator trailer in the 14 days before from `git log`; record both figures and the commands under this task and in `docs/agents/measurements.md` as `MEASURED <date>`. Verify: the figures and commands are written here. {tokens: 15000} {no-behavior: a measurement} {tier: standard}
- [ ] 3.2 Run `mix precommit` (Bash timeout 600000), `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate tick-a-person-task-an-approved-contract-already-meets --strict`. Verify that each exits 0. {tokens: 10000} {no-behavior: gate runs; no logic} {tier: standard}
