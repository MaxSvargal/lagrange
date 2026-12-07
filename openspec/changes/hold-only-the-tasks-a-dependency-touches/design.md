## Context

See proposal.md, Why. `verification/FR-1293` already narrows a dependency to what the dependent cites of it; an edge citing nothing still holds the whole dependent until the dependency's last task is ticked. This change narrows that edge per task, from what each task declares it writes.

## Evidence

- Orchestrator, RESHER loop on 178, 2026-12-06 (`mix lagrange.loop metrics`, `status`, `prepared`): waiting on a dependency 79%; longest chain 18 (`100-add-social-insurance...` to `08-add-notifications...`); 10 runs "blocked on tasks 1.1 and 1.2 of its own change", 7 runs "waits only on change 151 task 1.5"; per change, 62% to 89% of turn wall spent waiting.
- `packages/lagrange_loop/lib/lagrange/loop/watch.ex`, `read/2` on baca39ef6: a row's `open` is the roadmap's `unmet_dependencies`, and the start rule starts only rows whose `open` is empty.
- `packages/gatehouse_openspec/lib/gatehouse/open_spec/chains.ex` on baca39ef6: a change is waiting when it has any unmet dependency.

## Measure: declared and real edges

A declared edge is a `depends_on` entry. It is real for a task of the dependent when the task reads or writes what an open task of the dependency writes, as both declare it: the paths and modules each task names in backticks, the dependency's anchors (`verification/FR-1293`) and its id. `--chains` prints, beside the waiting share, `unmet edges: N, R holding a task; tasks held: H of T`: N - R declared edges hold nothing, and T - H tasks are free. The task order inside one change is already inferred, not declared, by `coding-loop/FR-348` (shared path, named number, `{after:}`); it is not counted again here.

## Decisions

- **D1. Unknown is held.** A task naming no path, or a dependency whose open task names no path (or which has no open task), holds. The rule frees only what both sides declare apart, so a plan that declares nothing waits exactly as before.
- **D2. A directory covers its files.** `lib/a/` holds a task on `lib/a/post.ex` and the other way round.
- **D3. A module named by a dependency's open task holds a task naming it.** A task that calls what another adds names its module; the paths alone would miss that read.
- **D4. Waiting means no free task.** A change with one free task is startable; its held tasks are skipped by the picker with the dependency and its reason, as other unready tasks are (`coding-loop/FR-235`).
- **D5. A dependency in the same line holds nothing.** The line runs the dependency first in the same loop (`coding-loop/FR-349`); holding there would skip what the line exists to run.
- **D6. The figure stays the change share.** `waiting_share` keeps its name, ceiling and consumers (`verification/FR-1295`); only what counts as waiting narrows.

## Expected numbers and how they show

- Waiting share on RESHER from 79% to under 40%: `mix lagrange.loop metrics` first line `waiting on a dependency: N%`, and `mix gatehouse.openspec.roadmap --chains` `unmet edges: ..., R holding a task; tasks held: H of T`. The fixture `verification/FR-9123/S3` (a chain of ten changes, every third one touching its predecessor's file) reads 82% before and 27% after.
- Tasks started while a dependency is open: the loop store's `skipped` events with reason `held by its dependency` name the held ones; each free task gets a run.

## Risks / Trade-offs

- [A task reads what a dependency writes without naming it] -> its gate goes red or its turn reports `waits_on_change`; the existing hold of `coding-loop/FR-779` waits for the dependency, as before this change. The cost is one turn, against a whole change waiting.
- [A plan names few paths] -> D1 keeps today's order.

## Forward review

### Related changes

- `run-a-task-after-the-tasks-it-builds-on` (approved): orders tasks inside a change; this change frees tasks across changes. Independent.
- `keep-a-product-loop-moving-in-task-order` (approved): its `coding-loop/FR-531` narrows a waiting run's hold per task; the third bullet of the owner's request rests on it.

### Options

Two-way door: reverting `Watch.read/2` and `Chains.figures/2` restores the change-level start and count.

### Load and time budget

`Roadmap.build/3` parses each dependent's and each dependency's `tasks.md` once more for an unmet edge; the tree is read once per call as before.

### Complexity

O(unmet edges x tasks x paths) string comparisons per roadmap.

### Resource bounds

None new.

### Recursion and re-entry

None.

### Failure and degraded mode

A `tasks.md` that does not parse yields no task: the change has no free task and waits, as before.

### Security and tenancy

None.

### Public interface

Roadmap rows gain `held` and `free`; `--chains --json` gains `unmet_edges`, `holding_edges`, `held_tasks`, `dependent_tasks`; `Tasks.pick/3` takes `:line`.

### Observability

`--chains` line; the picker's `skipped` events name the holding dependency.

### Second and third step

One turn closing several small tasks of a change; tasks of one change on two worktrees when their write sets are disjoint.
