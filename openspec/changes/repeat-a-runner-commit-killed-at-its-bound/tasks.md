## 1. Repeat a killed commit

- [x] 1.1 Write `coding-loop/FR-12439/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/git_timeout_test.exs`, then bound, unlock and repeat the runner's commit in `packages/lagrange_loop/lib/lagrange/loop/git.ex`. {tokens: 20000} {tier: standard}
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/git_timeout_test.exs test/lagrange/loop/standing_split_test.exs` is green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/git.ex -- a runner's commit killed at its bound is not made again
  Caught-by: packages/lagrange_loop/test/lagrange/loop/git_timeout_test.exs -- "a runner commit killed at its bound is made once more"
