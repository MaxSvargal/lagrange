## Why

Two root causes stop approved work of a product's loop. Three changes whose
own branch of 2026-12-17 already holds their archive are refused at every
start with "Unknown item", because the preflight validates at that branch. And
on 2026-12-28 a running loop lost its slot's working tree; the crash that
followed counted as a merits failure of all five changes of its batch.
See design.md, Evidence.

## What Changes

- The preflight does not validate a change that the branch it starts from
  archived. The run goes to the step that is left, its landing
  (`coding-loop/FR-12299`).
- A git that fails is no longer read as "this slot is not placed", a
  rehearsal's scratch product takes no slot of its caller's pool, and the
  worktree prune keeps a pool's slots (`coding-loop/FR-12300`).
- A run whose working tree is gone gets a new one on its branch and goes on. A
  crash in a tree that is gone is the platform's, not the change's
  (`coding-loop/FR-12301`).

## Impact

`packages/lagrange_loop`: `Preflight`, `Slot`, `Worktree`, `Runner`,
`Rehearsal`, `Crashes`, `Gc`, `Git`. `packages/gatehouse`: `Worktrees`.
