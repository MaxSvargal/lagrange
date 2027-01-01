## 1. The attic

- [x] 1.1 Start a change again from `refs/loop-attic/<branch>` when the run's branch is gone in `packages/lagrange_loop/lib/lagrange/loop/watch.ex`, with `coding-loop/FR-12501/S1` in `packages/lagrange_loop/test/lagrange/loop/watch_orphan_test.exs`. {tokens: 10000} {tier: standard}
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/watch_orphan_test.exs` is green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/watch.ex -- a change resumes only from refs/heads
  Caught-by: packages/lagrange_loop/test/lagrange/loop/watch_orphan_test.exs -- a change whose branch gc kept in the attic starts again from that work
