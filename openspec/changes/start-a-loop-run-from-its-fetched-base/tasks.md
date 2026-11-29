## 1. The run moves its base (`coding-loop/FR-1504`)

- [x] 1.1 Before `Git.start_point/3` in `Lagrange.Loop.Runner.run/3`, fetch the base and fast-forward a local base behind its upstream, reusing `Git.pending/2` and `Git.advance/3`; a diverged base is kept and named. Test S1 with a git fixture. {tokens: 60000}
  Verify: `mix test test/lagrange/loop/run_fetches_base_test.exs test/lagrange/loop/green_start_test.exs` in `packages/lagrange_loop`.
- [x] 1.2 When the moved commit's `mix.lock` differs, run `deps.get` (injectable as in `Lagrange.Loop.Pin.advance/4`) and re-execute the task on the new dependencies; a failed one moves the base back and refuses. Test S2. {tokens: 60000}
  Verify: the same test file passes.

## 2. Gates

- [x] 2.1 `mix precommit`; a `mix lagrange.loop run` on 217 after main moves starts from `origin/main` without a manual `deps.get`. {tokens: 10000}
  Evidence (217, 2026-11-29): a scratch product whose local `main` sat at `ae15134` while `origin/main` moved to `f6e5c46` with a new change and a new `mix.lock`; `Runner.run/3` with the real `Pin.deps_get/1` printed `main moved to f6e5c46029ce, which changes mix.lock: mix deps.get ran and the run restarts on the new dependencies`, and the restarted run's first coder turn started at `f6e5c46029ce1c0d7992a526a37ae7785e163b63` with change `c` present; no manual `deps.get` ran.
