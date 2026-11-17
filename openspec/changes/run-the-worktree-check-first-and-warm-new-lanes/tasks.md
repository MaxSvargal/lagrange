## 1. The first prepush step

- [ ] 1.1 Write `gates/FR-026/S1` to `S3` first in `ops/test/gates_worktree_check_test.exs`; red while the prepush list has no such step. Then add `worktree_check` to `ops/lib/gates.ex` by designs D1 and D2. Verify the file's tests and `ops/test/starter_warm_check_test.exs` unedited. Fault-injection plan: put the step after `starter`; S1 finds it not first.

## 2. Lanes are warmed

- [ ] 2.1 Write `testing/FR-1339/S1` to `S3` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/lane_new_warm_test.exs`; red while `create/3` clones. Then call `Warm.warm/2` by design D3. Verify the file's tests and `lane_new_base_test.exs` unedited. Fault-injection plan: skip the link repair after the copy; S1 finds a dangling link.

## 3. Gates

- [ ] 3.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate run-the-worktree-check-first-and-warm-new-lanes --strict`. Verify each exits 0. {no-behavior: gate runs; no logic}
