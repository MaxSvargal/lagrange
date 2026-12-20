# Tasks

Owner decision 2026-12-19 (lane lgtaskland-1219); see proposal.md for the evidence.

## 1. Each verified task lands

- [x] 1.1 The runner pins a converged task's head as its own ref, enqueues it in the land queue with change and task and records `task_land_queued`, also when a later task of the change follows. Verify `coding-loop/FR-10309/S1`: `mix test test/lagrange/loop/task_land_test.exs` in packages/lagrange_loop green. {tier: standard}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex:1110 -- held a converged task while a later task of its change followed in the run
  Caught-by: packages/lagrange_loop/test/lagrange/loop/task_land_test.exs:55 -- no task_land_queued event for 1.1 while 1.2 waits
- [x] 1.2 Before the run's next task of the same change, the runner rebases the branch on a base that holds a landed task of it; a returned landing keeps the task converged. Verify `coding-loop/FR-10309/S2`: `mix test test/lagrange/loop/task_land_test.exs` in packages/lagrange_loop green. {tier: standard}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex:1110 -- held a converged task while a later task of its change followed in the run
  Caught-by: packages/lagrange_loop/test/lagrange/loop/task_land_test.exs:69 -- 1.1 never landed on its own before 1.2
- [x] 1.3 The finish runs once after the last task and reviews from the base of the first `task_landed`. Verify `coding-loop/FR-10310/S1`: `mix test test/lagrange/loop/task_land_finish_test.exs` in packages/lagrange_loop green. {tier: standard}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex:3600 -- reviewed from the run fork point, not the first task_landed base
  Caught-by: packages/lagrange_loop/test/lagrange/loop/task_land_finish_test.exs:41 -- the finish prompt lacked the landed task diff

## 2. What lands whole

- [x] 2.1 `land` is a known metadata key with the value `whole`; a `land: whole` or `migration: tests` change queues no task alone. Verify `coding-loop/FR-10311/S1`: `mix test test/lagrange/loop/task_land_whole_test.exs` in packages/lagrange_loop and `mix test test/gatehouse/open_spec/status_test.exs` in packages/gatehouse_openspec green. {tier: standard}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex:1172 -- dropped the land: whole match
  Caught-by: packages/lagrange_loop/test/lagrange/loop/task_land_whole_test.exs:17 -- a land: whole task was queued alone
- [x] 2.2 Tasks marked `{land: with ID}` land as one entry after the group's last task. Verify `coding-loop/FR-10311/S2`: `mix test test/lagrange/loop/task_land_whole_test.exs` in packages/lagrange_loop green. {tier: standard}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex:1175 -- ignored the {land: with ID} group
  Caught-by: packages/lagrange_loop/test/lagrange/loop/task_land_whole_test.exs:33 -- the group landed task by task
- [x] 2.3 A task touching its change's contract files waits for the finish. Verify `coding-loop/FR-10311/S3`: `mix test test/lagrange/loop/task_land_whole_test.exs` in packages/lagrange_loop green. {tier: standard}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex:1173 -- ignored an unlanded contract diff
  Caught-by: packages/lagrange_loop/test/lagrange/loop/task_land_whole_test.exs:60 -- a contract task landed before the finish

## 3. One flag per change

- [ ] 3.1 `Lagrange.Unfinished.shown?/1` reads `:unfinished` through `Lagrange.Config`, false when unset. Verify `platform/FR-374/S1` and `S2`: `mix test test/lagrange/unfinished_test.exs` in packages/lagrange_resource green. {tier: standard}
- [ ] 3.2 The product generator writes `config :lagrange_kernel, unfinished: :shown` into `config/test.exs` and `config/dev.exs`. Verify `platform/FR-374/S1`: `mix test test/mix/tasks/lagrange_gen_product_test.exs` in packages/lagrange_gen green. {tier: standard}
- [ ] 3.3 The `unfinished_flag` precommit step reports a computed id and an archived or unknown change's read. Verify `gates/FR-2002/S1` and `S2`: `mix test test/gatehouse/steps/unfinished_flag_test.exs` in packages/gatehouse green. {tier: standard}
