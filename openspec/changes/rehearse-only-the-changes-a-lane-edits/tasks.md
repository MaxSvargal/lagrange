## 1. The touched scope is the lane's side (`coding-loop/FR-360/S3`, `S4`)

- [ ] 1.1 Write `coding-loop/FR-360/S3` and `S4` first in a new
  `ops/test/loop_rehearsal_lane_side_test.exs` (`# protects:` line, tags
  `scenario:`): a scratch repository with `main` and `lane/a` as in
  `design.md`, a detached worktree at `lane/a` that merges `main` with
  `git merge --no-commit --no-ff`, then `Ops.LoopRehearsal.run(trial, base:
  "main", scope: :touched)`. Oracle: S3 returns `:ok`; S4 returns an
  error that contains `rehearse a` and not `rehearse b`. Both red on the
  base (S3 names `b`, S4 names `b` and not `a`).
  Verify: `(cd ops && mix test test/loop_rehearsal_lane_side_test.exs)` red, with the failure naming `b`.
  Red on the base, 2026-11-20: S3 and S4 both fail with `run mix lagrange.loop rehearse b`.
  Fault-injection: ops/lib/loop_rehearsal.ex -- `names/4` for `:touched` as on the base, every uncommitted path passed to `changes_in/2`
  Caught-by: ops/test/loop_rehearsal_lane_side_test.exs:57 -- "a change only on the base is not touched"; also :65 -- "the lane's own change is judged after a base merge"
- [ ] 1.2 In `Ops.LoopRehearsal`, `names/4` for `:touched`: keep only the
  uncommitted paths that are also in the lane-side `paths` before
  `changes_in/2`, and fall back to the `Change:` trailers of `fork..HEAD`
  as today (design D1). Update the moduledoc's sentence on `precommit`.
  Oracle: 1.1 green, and the guarded tests of `coding-loop/FR-246/S5`,
  `FR-360/S2`, the land-branch trailer tests and `FR-246/S8` unchanged and
  green.
  Verify: `(cd ops && mix test test/loop_rehearsal_lane_side_test.exs test/loop_rehearsal_scope_test.exs test/loop_rehearsal_own_changes_test.exs test/loop_rehearsal_pending_test.exs test/gates/loop_rehearsal_test.exs)` green, then `mix precommit`.
  Fault-injection: ops/lib/loop_rehearsal.ex -- the lane-side filter in `names/4` for `:touched` made to keep every uncommitted path (`&(&1 != nil))`)
  Caught-by: ops/test/loop_rehearsal_lane_side_test.exs:57 -- "a change only on the base is not touched"; also :65 -- "the lane's own change is judged after a base merge"
