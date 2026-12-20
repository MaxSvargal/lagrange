# SCR-001: A task landing waits in the run

Status: proposed

Recommended: accept option a), keep the run's own synchronous landing through the land queue.

## Trigger

Signature: infeasible as written within the lane
Criterion: `coding-loop/FR-10309`
Iterations affected: task 1.1 (lane lglandnow-1220, 2026-12-20)
Cost to date on this criterion: not measured

## Current text

> the runner SHALL pin the task's head as a ref of its own, enqueue that ref in
> the land queue with its change and task, record a `task_land_queued` event and
> go on with the run's next task without waiting for the landing

## Why the loop cannot satisfy it

The land queue's lander lands an entry in the entry's lane worktree
(`Gatehouse.OpenSpec.Land` `land/4`: `Steps.ready(lane, branch)`,
`Steps.rebase(lane, old)`, `Steps.merge(lane, ...)`). The run's worktree is
the only checkout of the run's branch, and the run's next task edits it at
the same time, so a lander working there races the coder. A pinned ref has
no checkout; landing it asynchronously needs a worktree per queued task and
a runner-side reader of the lander's outcome to record `task_landed`. That
is a new landing path, not the "one enqueue in the runner" the design sizes.

## Fault layer

Spec

## Proposed replacement

a) The runner records `task_land_queued`, enqueues the run's branch with its
   change in the land queue as the entry's owner and lands it in its turn
   (`Lagrange.Loop.Land.queued/5`, today's `land_task/3` path), then goes on
   with the next task from the landed branch. The queue's rebase drops the
   commits an earlier landing of the branch holds (`coding-loop/FR-10454`).
   The run waits for its landing; while the base has not moved since the
   task's verdict the grade is `cached`. This is what lane lglandnow-1220
   built.
b) Keep the text and add a worktree per queued task plus an outcome reader;
   a follow-up change.
