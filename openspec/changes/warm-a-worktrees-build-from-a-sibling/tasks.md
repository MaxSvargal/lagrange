## 1. The check

- [x] 1.1 Write `testing/FR-1327/S1` to `S4` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/warm_worktree_test.exs`; red while no check exists. Then add `Gatehouse.OpenSpec.Warm.check/1` and `mix gatehouse.worktree.check` by design D1. Verify the file's tests. Fault-injection plan: treat a link as fine when the link itself exists, not its target; S2 passes a dangling link. Oracle: the NIF load error of 2026-11-17, which named no dependency. Measured: `Warm.check/1` takes 80 to 112 ms on this tree (`docs/agents/measurements.md`), under the 1 s that makes it the first cheap prepush step. `scr/001` records that the spec text as written read this warm tree as broken, and the check implements its proposed narrowing.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/warm.ex -- a link counted as fine when the link itself exists, not its target
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/warm_worktree_test.exs -- "a dangling priv link names the dependency and the fix"
- [x] 1.2 Write `testing/FR-1327/S5` first in `ops/test/starter_warm_check_test.exs`; red while `Ops.Starter.check/2` generates first. Then call the check first by design D5. Verify the file's tests. Fault-injection plan: call the check after `generate/2`; S5 finds `tmp/starter` written.
  Fault-injection: ops/lib/starter.ex -- the check called after `generate/2`
  Caught-by: ops/test/starter_warm_check_test.exs -- "a dangling dependency link raises with the check's findings and generates nothing"

## 2. The warm command

- [x] 2.1 Write `testing/FR-1326/S1` and `S5` first in `warm_worktree_test.exs`; red while only `LaneNew.clone_in/2` copies. Then add `Warm.warm/2` and `mix gatehouse.worktree.warm` by designs D2 and D5, with `clone_in/2` as its copy step and `testing/FR-1175`'s link repair called. Verify the file's tests and `lane_new_base_test.exs` unedited. Fault-injection plan: skip the link repair; S1's link check fails.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/warm.ex -- the link repair after the copy skipped
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/warm_worktree_test.exs -- "a lock-equal sibling is copied whole, its links resolve and nothing compiles"
- [x] 2.2 Write `testing/FR-1326/S2` first; red while no dependency is built on a gap. Then run `deps.compile DEP --force` for the dependencies the check names, by design D2 step 4. Verify the file's tests. Fault-injection plan: compile every dependency; S2's recorded stub arguments name both.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/warm.ex -- every dependency of `deps/` compiled, not the ones the check names
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/warm_worktree_test.exs -- "a missing artifact is built, for that dependency alone"
- [x] 2.3 Write `testing/FR-1326/S3` and `S4` first; red while a different lock or a second run is not told apart. Then add the lock comparison, the fallback and the idempotence by designs D3 and D4. Verify the file's tests. Fault-injection plan: copy on every run; S4's copy count is not zero.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/warm.ex -- the warm-already clause dropped, so every run copies
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/warm_worktree_test.exs -- "a refresh copies nothing and touches no source"

## 3. Gates

- [x] 3.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate warm-a-worktrees-build-from-a-sibling --strict`. Verify each exits 0. {no-behavior: gate runs; no logic}
