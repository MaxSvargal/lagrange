## Why

The owner, 2026-12-06: "28 tasks a day ... raise it, without more hardware or paid accounts; aim for hundreds of closed tasks." The orchestrator measured the RESHER loop on 178 that day (`mix lagrange.loop metrics`): 79% of the open changes wait on a dependency and the longest chain is 18 changes. A `depends_on` edge is change-level: until every task of the dependency is ticked, or what the dependent cites of it has landed (`verification/FR-1293`), the whole dependent waits and the watch starts none of its tasks (`coding-loop/FR-015`). Most tasks of a dependent touch files the dependency never writes: 7 runs that day said they waited "only on change 151 task 1.5". Order is coarser than the work needs (`packages/lagrange_loop/lib/lagrange/loop/watch.ex`, `read/2`, and design.md, `## Evidence`).

## What Changes

- **`verification/FR-9123`: an unmet dependency holds only the tasks that touch what it writes.** A task of the dependent is held when it names the dependency, an anchor of it, a path or a module an open task of the dependency names, or a path in a directory one of them names; or when either side's write set is unknown (a task naming no path, a dependency with an open task naming no path or with no open task). Every other open task is free. A change counts as waiting on a dependency only when none of its open tasks is free, and `--chains` prints the unmet edges, those that hold a task, and the tasks held of the dependents' open tasks: the declared order beside the real one.
- **`coding-loop/FR-2104`: the loop runs the free tasks.** The watch starts an approved change whose unmet dependencies leave a task free; the loop's picker skips each held task with the dependency and its reason, except on a dependency that runs in the same loop's line.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: `verification/FR-9123` (added), narrowing `verification/FR-1293` and the waiting share of `verification/FR-1295`.
- `coding-loop`: `coding-loop/FR-2104` (added), narrowing the start rule of `coding-loop/FR-015`.

## Non-Goals

- Running two tasks of one change at once in two worktrees: a change keeps one branch and one worktree (`coding-loop/FR-001`); `coding-loop/FR-348` already takes a later free task first.
- One turn closing several tasks: a batch shares a session (`coding-loop/FR-051`), each task keeps its turn, gate and commit. A next change.
- Holding only the tasks an ask needs: the approved change `keep-a-product-loop-moving-in-task-order` (`coding-loop/FR-531`) holds per task instead of per change.

## Metric

- Share of open changes waiting on a dependency (`mix lagrange.loop metrics`, `chains.waiting_share`): 79% on RESHER on 2026-12-06; expected under 40%. The fixture of `dependency_held_test.exs` shaped like that tree reads 82% before and 27% after.

## Impact

- `packages/gatehouse_openspec`: `Gatehouse.OpenSpec.DependencyMet.held/4`, the roadmap rows' `held` and `free`, `Gatehouse.OpenSpec.Chains` figures, `Gatehouse.OpenSpec.Ready.held/2`.
- `packages/lagrange_loop`: `Lagrange.Loop.Tasks.pick/3` (`:line`), `Lagrange.Loop.Watch.read/2`, the runner's pick.
