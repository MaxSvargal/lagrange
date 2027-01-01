## 1. Spend counts price (target: priced ramp-up at about 21% of the raw sum)

- [x] 1.1 Write `coding-loop/FR-1649/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/cheap_sessions_test.exs`. Then weigh `before_first_edit` in `Lagrange.Loop.Agent.Stream.figures/2` and keep `before_first_edit_raw`, read both in `packages/lagrange_loop/lib/lagrange/loop/status.ex`, and name the raw sum in the hold reason of `packages/lagrange_loop/lib/lagrange/loop/spend.ex` (design D1). Verify: the test file green on 178. {tokens: 40000} {tier: standard}
  Fault-injection: `packages/lagrange_loop/lib/lagrange/loop/agent/stream.ex` -- `before_first_edit` sums raw tokens again; S1 finds the raw figure.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/cheap_sessions_test.exs:45 -- the tokens before the first edit weigh by price (`coding-loop/FR-1649/S1`), left 103100, right 9000.
  Fault-injection: `packages/lagrange_loop/lib/lagrange/loop/spend.ex` -- the reason drops the raw sum; S2 finds it missing.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/cheap_sessions_test.exs:71 -- a spend hold names the weighted sum and the raw sum (`coding-loop/FR-1649/S2`).

## 2. A round cap per coder turn (target: no reading run past 32 rounds)

- [x] 2.1 Write `coding-loop/FR-1650/S1` to `S5` first in `packages/lagrange_loop/test/lagrange/loop/cheap_sessions_test.exs` over the scripted agent. Then add `Stream.progress?/1`, the `idle_rounds:` setting in `packages/lagrange_loop/lib/lagrange/loop/config.ex`, the round counter, message and `:rounds` wall in `packages/lagrange_loop/lib/lagrange/loop/runner.ex`, and `Prompt.rounds_message/1` (design D2, D3). Verify: the test file green on 178. {tokens: 90000} {tier: standard}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/turn.ex:376 -- an edit does not set the count back; S5 finds a round message in a working turn.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/cheap_sessions_test.exs:198 -- an edit sets the rounds back, so a working turn never meets the cap (`coding-loop/FR-1650/S5`).
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/turn.ex:335 -- the grace halt is skipped; S4 finds the turn running on.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/cheap_sessions_test.exs:173 -- a turn that keeps reading past the grace halts and continues fresh (`coding-loop/FR-1650/S4`).

## 3. Quiet tools in the slot (target: 0 polls of output files and 0 reads of the whole `tasks.md`)

- [x] 3.1 Write `coding-loop/FR-1651/S1` first in `packages/gatehouse_openspec/test/mix/tasks/gatehouse_openspec_task_test.exs` and `S2` to `S4` in `packages/gatehouse/test/mix/tasks/gatehouse_quiet_test.exs`. Then add `packages/gatehouse_openspec/lib/mix/tasks/gatehouse.openspec.task.ex` with `Gatehouse.OpenSpec.Tasks.current/2` and `paths/1`, `packages/gatehouse/lib/gatehouse/quiet.ex` and `packages/gatehouse/lib/mix/tasks/gatehouse.quiet.ex`, and name them in the `long_jobs` section of `packages/lagrange_loop/lib/lagrange/loop/prompt.ex` and its fixture `packages/lagrange_loop/test/fixtures/loop/prompts/coder_system.txt` (design D4). Verify: both test files and `packages/lagrange_loop/test/lagrange/loop/coder_prompt_test.exs` green on 178. {tokens: 90000} {tier: standard}
  Fault-injection: `packages/gatehouse/lib/gatehouse/quiet.ex` -- problems lose their file and line; S2 finds the bare message.
  Caught-by: packages/gatehouse/test/mix/tasks/gatehouse_quiet_test.exs:200 -- a compile prints each warning and error with its file and line, then one summary (`coding-loop/FR-1651/S2`).
  Fault-injection: `packages/gatehouse/lib/mix/tasks/gatehouse.quiet.ex` -- `wait` returns while the file is held; S4 finds the tail before the exit line.
  Caught-by: packages/gatehouse/test/mix/tasks/gatehouse_quiet_test.exs:281 -- wait blocks until the job's file is closed and prints its exit and tail (`coding-loop/FR-1651/S4`).

## 4. Plan-time task sizing (target: 0 tasks started over the soft share)

- [x] 4.1 Write `coding-loop/FR-1652/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/cheap_sessions_test.exs`. Then add the presize step before `start_sized` in `packages/lagrange_loop/lib/lagrange/loop/runner.ex` over `by_planner/5`, and `Prompt.presplit/5` (design D5). Verify: the test file green on 178. {tokens: 80000} {tier: standard}
  Fault-injection: `packages/lagrange_loop/lib/lagrange/loop/runner.ex` -- the presize step is skipped; S1 finds no planner turn and no `presplit` event.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/cheap_sessions_test.exs:236 -- a task estimated over the soft share is split before its first coder turn (`coding-loop/FR-1652/S1`).
  Fault-injection: `packages/lagrange_loop/lib/lagrange/loop/runner.ex` -- a refused split stops the task; S2 finds no coder turn.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/cheap_sessions_test.exs:269 -- a split the plan check refuses is recorded and the task starts whole (`coding-loop/FR-1652/S2`).

## 5. Gates

- [ ] 5.1 Run `mix openspec.check`, `mix gatehouse.openspec.ids`, `openspec validate make-coder-sessions-cheap-and-quiet --strict`, one `MIX_ENV=test mix compile --warnings-as-errors` and one 178 `lagrange-lane-gate lagrange precommit`. Verify that each exits 0. {tokens: 10000} {no-behavior: gate runs} {tier: gate}
