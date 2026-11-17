## Why

A lane branch that merged both a diverged local `main` and `origin/main`
holds the commits of both. `Gatehouse.Base.fork/2` takes where HEAD left
`main` (local main's tip) and where HEAD left `main@{upstream}`
(origin's tip). Neither descends from the other, so it falls back to the
local fork and the diff counts every upstream commit as the lane's work.
`test_integrity` then blocks edits to tests that only upstream changed.

## What Changes

- When HEAD holds both forks and neither descends from the other, the
  diff starts from a merge of the two, so the commits of both are not
  the work's. A merge that conflicts keeps today's choice, the local
  fork.
- `verification/FR-1003` gains scenario S8.

## Non-Goals

- Changing the diff when only one fork is held, or when one descends
  from the other.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: `verification/FR-1003` names the case where HEAD holds
  both forks.

## Impact

- `gatehouse`: `Gatehouse.Base.fork/2`. Its callers (`changes/2`,
  `diff/3`, `show/3`, `Mix.Tasks.Openspec.Check`, `Ops.LoopRehearsal`)
  take a commit and read `git diff`, `git show` and `git log` ranges
  from it, so the result stays a commit.

## Consumers

- Every product that runs the diff checks: no change unless its lane
  merged a diverged base.
