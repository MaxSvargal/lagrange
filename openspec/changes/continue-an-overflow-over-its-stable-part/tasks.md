## 1. Continue over a conflict

- [ ] 1.1 Write `coding-loop/FR-12441/S1` first in `packages/lagrange_loop/test/lagrange/loop/standing_split_test.exs`, then put the kept diff of a continued overflow back in `packages/lagrange_loop/lib/lagrange/loop/runner.ex` as the split does. {tokens: 15000} {tier: standard}
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/standing_split_test.exs` is green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- the continued overflow matches a clean restore only
  Caught-by: packages/lagrange_loop/test/lagrange/loop/standing_split_test.exs -- "a continued overflow whose tasks.md conflicts with its stable part goes on"
