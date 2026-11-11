## 1. Follow the upstream

- [x] 1.1 Write `coding-loop/FR-268/S1`..`S5` first in `packages/lagrange_loop/test/lagrange/loop/base_follow_test.exs` with a temp bare remote and clone; S1 and S5 are red on `main`. Then add the local-branch case to `Lagrange.Loop.Git.fetch_base/2` by design D2..D5. Verify the file and the whole `lagrange_loop` suite pass with `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test`.
  Verify: `base_follow_test.exs` 8 passed (S1, S3, S4 and S5 red before the change); the `lagrange_loop` suite 292 passed, 2 excluded.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/git.ex -- `fast_forward/4` returns `:ok` instead of running `merge --ff-only`
  Caught-by: packages/lagrange_loop/test/lagrange/loop/base_follow_test.exs -- "a base behind its upstream is fast-forwarded"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/git.ex -- `fast_forward/4` skips the clean-tree check
  Caught-by: packages/lagrange_loop/test/lagrange/loop/base_follow_test.exs -- "a dirty checkout is not merged"

## 2. Gates

- [ ] 2.1 Run `mix precommit`, `mix openspec.check` and `openspec validate follow-the-loop-base-upstream --strict`. Verify each exits 0. {no-behavior: gate runs; no logic}
