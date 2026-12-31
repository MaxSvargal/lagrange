## 1. Whose failure it was

- [ ] 1.1 Write `coding-loop/FR-12496/S1` to `S4` first in `packages/lagrange_loop/test/lagrange/loop/failures_platform_end_test.exs`, then judge the platform's ends in `packages/lagrange_loop/lib/lagrange/loop/failures.ex`, the host's crashes in `crashes.ex`, and mark the platform's own withdrawals in `inbox.ex`. {tokens: 30000} {tier: standard}
  Verify: `mix test test/lagrange/loop/failures_platform_end_test.exs test/lagrange/loop/failures_reread_test.exs test/lagrange/loop/watch_failed_retry_test.exs` in `packages/lagrange_loop` is green.

## 2. The cause outlives the prune

- [ ] 2.1 Write `coding-loop/FR-12496/S5` first, then keep a failed loop's cause in `packages/lagrange_loop/lib/lagrange/loop/retention.ex` and record a reason where `watch.ex`, `stop.ex`, `gc.ex` and `hand_back.ex` end a loop. {tokens: 20000} {tier: standard}
  Verify: `mix test test/lagrange/loop/failures_platform_end_test.exs test/lagrange/loop/retention_test.exs test/lagrange/loop/live_loop_test.exs test/lagrange/loop/gc_close_test.exs test/lagrange/loop/dead_loop_test.exs` in `packages/lagrange_loop` is green.
