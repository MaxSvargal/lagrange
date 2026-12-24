## 1. The runner merges the base by its published ref

- [ ] 1.1 Test first: `coding-loop/FR-1606/S1` and `S2` in `packages/lagrange_loop/test/lagrange/loop/base_by_published_ref_test.exs`, with the repository fixture of `packages/lagrange_loop/test/lagrange/loop/base_merge_test.exs`. Then make the answer path merge `origin/NAME` through `bring_base/4` before the resume (`packages/lagrange_loop/lib/lagrange/loop/runner.ex`). Verify: `cd packages/lagrange_loop && nice -n 10 env ELIXIR_ERL_OPTIONS="+S 2" mix test test/lagrange/loop/base_by_published_ref_test.exs --max-cases 2` green. Oracle: the text handed to the coder holds no 40-hex or 8-hex sha. {tier: standard}
  Fault-injection: `packages/lagrange_loop/lib/lagrange/loop/runner.ex` -- hand the coder the base sha again; S1 sees the sha.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/base_by_published_ref_test.exs` (`coding-loop/FR-1606/S1`).
  Fault-injection: `packages/lagrange_loop/lib/lagrange/loop/runner.ex` -- name the bare branch `main` in the conflict item; S2 misses `origin/main`.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/base_by_published_ref_test.exs` (`coding-loop/FR-1606/S2`).

- [ ] 1.2 Test first: `coding-loop/FR-1607/S1` in the same file. Then read the base from `.gatehouse.exs` for the merge and refuse a green request (`packages/lagrange_loop/lib/lagrange/loop/git.ex`, `runner.ex`). Verify: the same `mix test` command green. {tier: standard}
  Fault-injection: `packages/lagrange_loop/lib/lagrange/loop/git.ex` -- merge the ref the answer names; S1 merges `origin/green`.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/base_by_published_ref_test.exs` (`coding-loop/FR-1607/S1`).

## 2. Gates

- [ ] 2.1 Run `mix openspec.check`, `mix gatehouse.openspec.ids`, `openspec validate merge-the-base-in-the-runner-by-its-published-ref --strict` and one 178 `lagrange-lane-gate lagrange precommit`. Verify that each exits 0. {no-behavior: gate runs} {tier: standard}
