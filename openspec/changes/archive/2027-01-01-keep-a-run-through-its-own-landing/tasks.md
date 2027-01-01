## 1. The run's own landing

- [x] 1.1 Leave a run whose branch stands in the land queue under a live owner to the silence bound in `packages/lagrange_loop/lib/lagrange/loop/watch.ex`, with `coding-loop/FR-12500/S1` to `S3` in `packages/lagrange_loop/test/lagrange/loop/watch_ends_dead_runs_test.exs`. {tokens: 15000} {tier: standard}
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/watch_ends_dead_runs_test.exs` is green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/watch.ex -- any queue entry counts as the run's own live landing, and the silence bound excuses it too
  Caught-by: packages/lagrange_loop/test/lagrange/loop/watch_ends_dead_runs_test.exs -- ends at the turn bound when the process that queued it is gone
