## 1. Resolve the base by its mirror

- [x] 1.1 Write `coding-loop/FR-805/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/base_mirror_ref_test.exs` over repos built with git in a temp dir (a bare mirror, a clone with no local `main`); S1 is red on the base, where `bring_base` skips the merge. Then add `Git.base_ref/2` and use it in `bring_base/4`, `left_conflict/2` and `fetch_base/2`. Oracle: a resolver that tries the local branch first merges a stale local `main` and fails S1's second commit. {tokens: 40000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/base_mirror_ref_test.exs` green, S1 red on the base.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/git.ex -- resolve the local branch before the mirror; the stale-local scenario fails
  Caught-by: packages/lagrange_loop/test/lagrange/loop/base_mirror_ref_test.exs:66 -- the mirror wins over a stale local branch

## 2. Report an unresolved base

- [x] 2.1 After 1.1, write `coding-loop/FR-806/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/base_unresolved_test.exs`; S1 is red on the base, which starts the task. Then return the error from `bring_base/4`, record `base_unresolved` and park with the ask. Oracle: an error that is logged but still starts the coder fails S1's "coder not started". {tokens: 30000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/base_unresolved_test.exs` green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- record the event yet still start the coder; the "coder not started" assertions of S1 and S2 fail
  Caught-by: packages/lagrange_loop/test/lagrange/loop/base_unresolved_test.exs:17 -- S1 and S2

## 3. Record the measurement

- [x] 3.1 Add the 2026-11-22 RESHER figures (run 152 task 2.3, 8 stale branches) to `docs/agents/measurements.md` as `MEASURED 2026-11-22`. Verify: the section is there. {tokens: 5000} {no-behavior: a measurement}
