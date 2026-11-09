## Why

Two diff-base false positives seen on 2026-11-09 make the gates read
`main`'s own commits as a lane's work:

- **A merge of `main` into a lane.** While the merge is uncommitted,
  `Gatehouse.Base` takes the fork from HEAD alone, so the staged merge is
  compared with the lane's old fork point. `main`'s own test rewrites and
  deletions then read as the agent removing assertions, and
  `test_integrity` refuses the merge commit. Every merge of `main` into a
  lane needs a person commit.
- **A local `main` diverged from `origin/main`.** The fork moves to the
  upstream only when `main@{upstream}` contains `main`. When local `main`
  holds its own commits and `origin/main` moved on, the base is the stale
  local `main`. A lane cut from `origin/main` then sees about 134 approved
  changes and many files as its diff: `openspec.status.check`,
  `source_rules` and `task_ledger` go red on files the branch never
  touched.
- **A lane carrying orchestrator approvals.** Under
  `GATEHOUSE_ACTOR=agent`, the status check (`verification/FR-1009`)
  names every change a lane carries that the orchestrator approved in a
  commit on the lane (`lane/kit-harvest`: eight). It reads the status at
  the base only, so it cannot tell that approval from an agent's.

## What Changes

- During a merge, the fork counts `MERGE_HEAD` as HEAD's parent
  (`git merge-base REF HEAD MERGE_HEAD`), so the merged base's commits
  are not the work's before the merge commit, as they already are after
  it. A test file equal to `main`'s side drops out of the diff; a hunk
  that differs from `main`'s side is still counted, including the lane's
  own.
- When the base ref has an upstream, the fork is the nearer of the two
  fork points: the one that descends from the other. When neither
  descends from the other, the fork from the ref stays. `--base` keeps
  naming the ref.
- The approval check keeps reading the status at the base and trusts no
  commit marker (`verification/FR-1177`): the `Approved-By:` trailer
  `mix gatehouse.openspec.approve` writes is plain message text, the
  commit-msg hook does not check it, and `GATEHOUSE_ACTOR` is an
  environment variable a command can reset, so an agent can forge every
  marker the approve command leaves. The lane case is a person's
  decision (design D3).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: `verification/FR-1002` gains `S7` and `S8` (a merge of
  the base); `verification/FR-1003`'s base paragraph covers a merge in
  progress and a diverged upstream, with `S7`; new
  `verification/FR-1177` pins that the approval check trusts no commit
  marker.

## Impact

- `gatehouse`: `Gatehouse.Base.fork/2`, read by every diff check
  (`test_integrity`, `readonly`, `task_ledger`, `source_rules`,
  `openspec.status.check`).
- `gatehouse_openspec`: one test of `Gatehouse.OpenSpec.Status`; no code.
- No configuration and no product file changes.

## Non-Goals

- Discounting a lane's own earlier hunks at a merge. They stay counted,
  as on any commit of the lane, so a merge never lets a removed assertion
  through.
- Any other merge strategy (`--squash`, rebase): no `MERGE_HEAD`, so the
  fork stays where it is.
