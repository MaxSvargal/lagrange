## 1. Skip a proven base

- [x] 1.1 Write `coding-loop/FR-239/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/preflight_test.exs`, red while the gate always runs. Then change `red_base/2` by design D1 and D2. Verify S1 to S3 and the `coding-loop/FR-021` scenarios in the same file. Oracle: a base equal to `origin/green`, or with a recorded pass, never calls the finish function; any other base calls it.

## 2. Gates

- [x] 2.1 Run `mix precommit` and `mix openspec.check`. Verify each exits 0. {no-behavior: gate runs; no logic}
