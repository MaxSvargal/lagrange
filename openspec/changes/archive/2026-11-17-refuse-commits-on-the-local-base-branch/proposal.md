## Why

On 2026-11-11 a session committed drafts and approvals straight onto local
`main`: 2 commits that were never pushed, while `main` fell 53 commits
behind `origin/main`. Branches cut from that `main` got a wrong diff base,
and `test_integrity`, born-approved and unreserved-ids all fired falsely on
work that was not theirs. The gate cannot stop it: on the base branch the
read-only, task-ledger and test-integrity steps end `skipped`
(`verification/FR-1003`), so a commit there passes every guard. A merge of
both forks in `Gatehouse.Base` is already landing and repairs the diff base,
not the cause.

Metric: commits on local `main` that `origin/main` lacks, read by
`git rev-list --count origin/main..main` at each land and each push. The
change worked when it reads 0 across a week of lanes. Today it reads 2.

## What Changes

- The pre-commit hook refuses a commit whose current branch is the base
  branch, except a merge commit made by `mix lagrange.land` and a commit by
  the person actor. The refusal names the lane or intake branch to use.
- `mix gatehouse.lane.new` with no `--base` cuts from the base branch's
  upstream when one exists, so a stale local `main` never starts a lane.
- No new gate step: the change narrows a hook and a task's default.

## Non-Goals

- Repairing a local `main` that already holds commits.
- A server-side refusal; `.githooks/pre-push` is as it is.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: `verification/FR-1003` gains the commit refusal and two
  scenarios; `verification/FR-1186` is added (a lane is cut from the base's
  upstream).

## Impact

- `packages/gatehouse/priv/githooks/pre-commit` and
  `Gatehouse.OpenSpec.LaneNew` in `packages/gatehouse_openspec`.
- Apps: gatehouse, gatehouse_openspec.
