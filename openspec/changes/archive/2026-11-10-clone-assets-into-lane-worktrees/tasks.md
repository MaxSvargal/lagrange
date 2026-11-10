## 1. Asset dependencies in prepared worktrees

- [x] 1.1 Clone or install `assets/node_modules` in `Gatehouse.OpenSpec.LaneNew` and in the loop's worktrees. Verify: `testing/FR-1184/S1` to `S4` pass in `packages/gatehouse_openspec/test/lane_new_test.exs` and `packages/lagrange_loop/test/lagrange/loop/worktree_test.exs`. Oracle: a `LaneNew` without the `node_modules` step fails S1 and S2.

## 2. Gates

- [x] 2.1 Run `mix precommit`, `mix openspec.check` and `openspec validate clone-assets-into-lane-worktrees --strict`. Verify: each exits 0. {no-behavior: gate runs; no logic}
