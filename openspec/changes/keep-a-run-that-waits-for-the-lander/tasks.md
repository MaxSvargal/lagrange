## 1. The land queue

- [ ] 1.1 Leave a run queued behind another branch's live landing alone in `packages/lagrange_loop/lib/lagrange/loop/watch.ex`, with `coding-loop/FR-10474/S2` in `packages/lagrange_loop/test/lagrange/loop/watch_ends_dead_runs_test.exs`. {tokens: 15000} {tier: standard}
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/watch_ends_dead_runs_test.exs` is green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/watch.ex -- a queued run is judged by its silence alone
  Caught-by: packages/lagrange_loop/test/lagrange/loop/watch_ends_dead_runs_test.exs -- is left alone past every bound while another branch lands before its own
- [ ] 1.2 Ask for the seat class `land` while a landing holds the lock in `packages/lagrange_loop/lib/lagrange/loop/land.ex`, with `coding-loop/FR-12499/S1` in `packages/lagrange_loop/test/lagrange/loop/land_queue_test.exs`. {tokens: 10000} {tier: standard}
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/land_queue_test.exs` is green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/land.ex -- the landing runs without a seat class
  Caught-by: packages/lagrange_loop/test/lagrange/loop/land_queue_test.exs -- the gate of a landing asks for a landing's seat, and nothing after it does
