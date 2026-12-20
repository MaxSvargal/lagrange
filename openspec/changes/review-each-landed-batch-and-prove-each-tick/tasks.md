## 1. Review and landing gates (`coding-loop/FR-10454`, `coding-loop/FR-10455`, `coding-loop/FR-10456`, `verification/FR-10453`)

- [x] 1.1 Write `coding-loop/FR-10455/S1` in `packages/lagrange_loop/test/lagrange/loop/main_repair_review_test.exs`, then add `Lagrange.Loop.MainRepair.red_base/2` and review a repair-main change against it in `Lagrange.Loop.Runner`. {tokens: 20000} {tier: standard}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/main_repair_review_test.exs` green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- `review_base/2` returns `since/2` for every change
  Caught-by: packages/lagrange_loop/test/lagrange/loop/main_repair_review_test.exs -- "the review of a repair started past a stale green names only the repair's files"
- [x] 1.2 Write `coding-loop/FR-10456/S1` in `packages/lagrange_loop/test/lagrange/loop/task_land_review_test.exs`, then review each landed batch in `Lagrange.Loop.Runner.land_task/3` and run its blocking findings as a repair. {tokens: 30000} {tier: standard}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/task_land_review_test.exs test/lagrange/loop/task_land_test.exs` green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- `batch_review/3` not called after `task_landed`
  Caught-by: packages/lagrange_loop/test/lagrange/loop/task_land_review_test.exs -- "a landed batch is reviewed over its diff and a blocking finding runs a repair"
- [x] 1.3 Write `verification/FR-10453/S1` to `S5` in `packages/gatehouse_openspec/test/gatehouse/open_spec/task_ledger_gate_test.exs` and `packages/lagrange_loop/test/lagrange/loop/runner_caught_by_test.exs`, then refuse such ticks in `Gatehouse.OpenSpec.TaskLedger` and run the `Caught-by:` files in the runner's front check. {tokens: 30000} {tier: standard}
  Verify: `cd packages/gatehouse_openspec && mix test test/gatehouse/open_spec/task_ledger_gate_test.exs test/gatehouse/open_spec/task_ledger_test.exs` and `cd packages/lagrange_loop && mix test test/lagrange/loop/runner_caught_by_test.exs` green.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/task_ledger.ex -- `unproven/2` and `deferred/1` return `[]`
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/task_ledger_gate_test.exs -- "a tick whose Caught-by file did not run green in the task gate is refused"
- [x] 1.4 Write `coding-loop/FR-10454/S1` and `S2` in `packages/lagrange_loop/test/lagrange/loop/land_duplicates_test.exs`, then drop patches main holds in `Gatehouse.OpenSpec.Land.Steps.rebase/2` and `Lagrange.Loop.Land`. {tokens: 15000} {tier: standard}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/land_duplicates_test.exs test/lagrange/loop/land_messages_test.exs` green.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/land/steps.ex -- `rebased?/2` true for any descendant
  Caught-by: packages/lagrange_loop/test/lagrange/loop/land_duplicates_test.exs -- "a branch that merged main and holds a commit main has a copy of lands one copy"

## 2. Gates

- [ ] 2.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check`, `openspec validate review-each-landed-batch-and-prove-each-tick --strict` and `mix precommit`. Verify each exits 0. {tokens: 10000} {tier: gate}
