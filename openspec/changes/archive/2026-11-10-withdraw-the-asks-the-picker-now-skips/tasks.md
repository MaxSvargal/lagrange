## 1. Withdraw

- [x] 1.1 Write `coding-loop/FR-248/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/withdraw_test.exs`; red on `main`. Then make `Tasks.skip_reason/2` public in `packages/lagrange_loop/lib/lagrange/loop/tasks.ex`, add `Inbox.withdraw/2` in `packages/lagrange_loop/lib/lagrange/loop/inbox.ex`, and call it from `Watch.tick/2` in `packages/lagrange_loop/lib/lagrange/loop/watch.ex` and from `status` and `inbox` in `packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex` by design D1 to D3. Verify S1 to S3, `skip_test.exs` and the `lagrange_loop` suite. Oracle: matching any task of the change instead of the run's own withdraws the runnable 1.2 in S1; dropping the tick's call leaves S3's run waiting.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/inbox.ex -- `task.id == run.task` became `task.id != nil` in `withdraw/2`
  Caught-by: packages/lagrange_loop/test/lagrange/loop/withdraw_test.exs -- "coding-loop/FR-248/S1 an ask on an attended task is withdrawn with its reason, once"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/watch.ex -- removed `Inbox.withdraw(root, view)` from `tick/2`
  Caught-by: packages/lagrange_loop/test/lagrange/loop/withdraw_test.exs -- "coding-loop/FR-248/S3 the watch's tick withdraws a stale ask"

## 2. Gates

- [x] 2.1 Run `mix precommit`, `mix openspec.check` and `openspec validate withdraw-the-asks-the-picker-now-skips --strict`. Verify each exits 0. {no-behavior: gate runs; no logic}
