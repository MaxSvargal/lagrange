## 1. The dependencies of a rehearsal

- [x] 1.1 Give the hooks of the rehearsal and the shadow worktree of the commit gate the real `deps` directory {tier: standard}
  - Verify: verification/FR-9172/S5 verification/FR-9172/S6
  - Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/approve.ex -- `git/3` without `Gatehouse.Config.child_env()`; packages/gatehouse/lib/gatehouse/commit_gate.ex -- `MIX_DEPS_PATH` without `resolve/1`
  - Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/approve_batch_commit_test.exs -- the hook of the rehearsal resolves a dependency of a dependency as the tree does; packages/gatehouse/test/gatehouse/githooks_commit_gate_tree_test.exs -- the shadow worktree of a clone gets its linked deps by their real path
