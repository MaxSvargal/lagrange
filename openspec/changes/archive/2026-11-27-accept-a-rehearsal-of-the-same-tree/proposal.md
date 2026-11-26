## Why

`loop.rehearsal` asks each change it names for a `rehearsal.txt` of the
committed `packages/lagrange_loop/lib` tree (`ops/lib/loop_rehearsal.ex:297`).
A rehearsal proves a tree: one real attended turn ran on it. When two
branches carry the same tree, a rehearsal recorded by one change proves it
for the other, but the step still fails the second and asks for a new turn,
which costs a signed-in CLI, a model call and a wait.

## Evidence

- 2026-11-23, Lagrange lane `lane/hold-granted-cores`: after merging
  `fix/loop-unplaced`, `precommit` failed only `loop.rehearsal`, asking for a
  rehearsal of tree `22ef5192f`. The change
  `return-a-workspace-to-the-platform-before-a-remote-start` had already
  rehearsed that same tree. The lane waited for that branch to reach main
  instead of committing.

## What Changes

- **A rehearsal is of a tree (`coding-loop/FR-1497`).** `loop.rehearsal`
  passes a change whose own `rehearsal.txt` is missing or stale when an open
  or archived `rehearsal.txt` of any change in the tree records the tree
  being committed, and names that change in its output. The step still fails
  when no record of the tree exists.

## Non-Goals

- No change to what a rehearsal runs or records (`coding-loop/FR-246/S3`).
- No rehearsal shared across repositories.

## Capabilities

### New Capabilities

- `coding-loop/FR-1497`: a rehearsal of the committed tree by any change passes the step.

### Modified Capabilities

None.

## Impact

`ops/lib/loop_rehearsal.ex` and its test.

## Metric

`loop.rehearsal` failures on a tree some change already rehearsed: 1 on
2026-11-23; target 0.
