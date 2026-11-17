## 1. The first prepush step

- [x] 1.1 Write `gates/FR-026/S1` to `S3` first in `ops/test/gates_worktree_check_test.exs`; red while the prepush list has no such step. Then add `worktree_check` to `ops/lib/gates.ex` by designs D1 and D2. Verify the file's tests and `ops/test/starter_warm_check_test.exs` unedited. Fault-injection plan: put the step after `starter`; S1 finds it not first.
  Fault-injection: ops/lib/gates.ex -- `worktree_check` listed after `compile`
  Caught-by: ops/test/gates_worktree_check_test.exs -- "the first prepush step is worktree_check, which waits for nothing and compile waits for it"

## 2. Lanes are warmed

- [x] 2.1 Write `testing/FR-1339/S1` to `S3` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/lane_new_warm_test.exs`; red while `create/3` clones. Then call `Warm.warm/2` by design D3. Verify the file's tests and `lane_new_base_test.exs` unedited. Fault-injection plan: skip the link repair after the copy; S1 finds a dangling link.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/lane_new.ex -- the lane cloned with `clone_in/2` only, as before, and the warm step never called
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/lane_new_warm_test.exs -- "a missing artifact is built in the lane, for that dependency alone" and "a refused warm step is a note on stderr and the lane still exists"

## 3. Gates

- [x] 3.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate run-the-worktree-check-first-and-warm-new-lanes --strict`. Verify each exits 0. {no-behavior: gate runs; no logic}
