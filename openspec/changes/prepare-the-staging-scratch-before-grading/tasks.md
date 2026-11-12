## 1. Prepared grading (coding-loop)

- [ ] 1.1 Write `coding-loop/FR-320/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/staging_test.exs` (S1 red: the fresh scratch had no `deps/`, `prepush` failed and a `failed` verdict was recorded); then prepare the scratch worktree through `Worktree.prepare/2` with the deploy's runner (D1), keep a run that graded nothing out of the verdict record (D2) and back off by the event log (D3); oracle: grading without preparation fails S1.
  Verify: `mix test test/lagrange/loop/staging_test.exs test/lagrange/loop/worktree_test.exs` in `packages/lagrange_loop`, 25 tests, 0 failures.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/staging.ex -- `Worktree.prepare(dir, cmd: opts[:cmd])` replaced by `:ok`; then the `failing == []` branch of `graded/2` replaced by `false`; then the backoff's `DateTime.compare(now, next) == :lt` replaced by `false`
  Caught-by: packages/lagrange_loop/test/lagrange/loop/staging_test.exs -- "coding-loop/FR-320/S1 a fresh scratch worktree is prepared before prepush grades it", "coding-loop/FR-320/S3 a gate run that ends before any step records no verdict", "coding-loop/FR-320/S2 a failed preparation records no verdict and is retried after a backoff"

## 2. Gates

- [ ] 2.1 Run `mix precommit` and `openspec validate prepare-the-staging-scratch-before-grading --strict`. Verify each exits 0. {no-behavior: gate runs; no logic}
