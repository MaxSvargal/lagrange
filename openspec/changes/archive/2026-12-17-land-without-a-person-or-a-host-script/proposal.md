## Why

The orchestrator's brief of 2026-12-15: "landing never needs a person or a
host script". On 178 the lanes of 2026-12-14 were landed by a host script
and by hand, for four reasons:

- `mix gatehouse.hotfix.land` in RESHER crashed at rehearsal with
  `ResherGates.LoopGates.steps/1 is undefined`: Mix runs a dependency's task
  before the project's own ebin is on the code path
  (`packages/gatehouse/lib/gatehouse/hotfix_land.ex:291`, rehearsal; see
  design.md, Evidence).
- `~/manual/lanes-1214/land.log` holds `conflict with main` refusals
  (rs59, rs76, rs79) that name no file, and `rs79-1214: compile red: error:
  syntax error before: 'Resher'`, the missing comma a hand union of an
  appended list item leaves; each took a person's merge.
- Landed lanes keep their worktrees: of 45 RESHER lane worktrees on 178,
  39 are fully on `origin/main`, most holding one to three `_build/as-*`
  copies of other accounts (650 to 730 MB each), which `git worktree
  remove` cannot delete. `/` stood at 84% used (713G of 886G), 73G of it
  under `~/loops/_loop/worktrees`.
- A task marked `{нет поведения: ...}` was refused by the task commit,
  though Cyrillic is accepted in tasks.

## What Changes

- **`landing/FR-004`: the hotfix route puts the project's compile path on the code path before it reads the gates module.**
- **`landing/FR-005`: `mix lagrange.ship` and the hotfix route take the union of a conflict that only appends on both sides; anything else refuses naming the files.**
- **`landing/FR-006`: the same for `.po` and `.pot` catalogs, by entry.**
- **`landing/FR-007`: removing a landed lane's worktree first removes the `_build/as-USER` copies as their accounts.**
- **`spec-process/FR-006`: every reader of the no-behavior marker accepts `{no behavior: ...}` and `{нет поведения: ...}`.**

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `landing`: landing/FR-004, landing/FR-005, landing/FR-006, landing/FR-007 (added).
- `spec-process`: spec-process/FR-006 (added).

## Non-Goals

- No union of `mix.lock` or of any conflict that changes a line: those still refuse.
- No removal of a worktree with uncommitted work or a commit the base lacks.
- No change to how 178's host scripts run; they become unneeded, not edited.

## Metric

- Landings of 2026-12-14 that needed a person or a host script: 4 classes now; target 0 for these four.
- Reclaimable lane disk on 178: about 30 GB now; target 0 after each landing's prune.

## Impact

- gatehouse: `Gatehouse.HotfixLand`, `Gatehouse.MergeDrivers`, `Gatehouse.MergeDrivers.Append`, `Gatehouse.Worktrees`, `Gatehouse.Worktrees.Prune`, `Gatehouse.WorktreeRemoval`.
- gatehouse_openspec: `Gatehouse.OpenSpec.Tier`, `Gatehouse.OpenSpec.TaskCommit`, `Gatehouse.OpenSpec.TaskLedger`, `Gatehouse.OpenSpec.Lane`, `Gatehouse.OpenSpec.Debt`.
- ops: `Ops.Ship` takes the union on a failed merge.
