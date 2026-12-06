## Context

`coding-loop/FR-348` already tells when two tasks of a change may run apart: no shared path. The card makes that
exact. Lane lgasyncgate-1206 ends the turn while the gate runs; the runner learns the verdict later.

## Decisions

- **D1. Independence by the card.** Write/write and write/read overlaps both forbid stacking; a read/read overlap
  does not. A task with a `filled` card counts the same as a written one.
- **D2. Depth two, fixed.** Two gated commits ahead of the coding task bound both the rebase cost on red and the work
  at risk; no setting.
- **D3. The fix goes first.** The red task's fix round is the oldest work; stacked commits wait for it, then rebase.
- **D4. Conflict is not a park.** A stacked task that cannot rebase returns to open; its diff stays at
  `refs/lagrange/stacked/CHANGE/TASK` and its next prompt names it, so the work is not lost and the stream breaker
  (`coding-loop/FR-031`) counts nothing.
- **D5. Land in order.** The branch lands only up to its highest green commit whose ancestors are all green.

## Risks / Trade-offs

- [Wasted turns when red is frequent] -> 77% not green today means most stacked commits rebase; a clean rebase costs
  a gate, not a turn, and a conflict keeps the diff for the next turn.

## Evidence

MEASURED 2026-12-06 by the orchestrator (brief of lane lgconveyor-1206): gate time on 2026-12-05 77% not green,
`red_agent` 13.7 hours; lane lgasyncgate-1206 moves the gate off the turn.

MEASURED 2026-12-06 by lane lgconveyor-1206 in this repository at `baca39ef6`: `openspec/specs/coding-loop/spec.md`
`coding-loop/FR-348` builds task dependencies from `{after:}`, task numbers in the text and shared paths, and makes a
task with an empty write set depend on every earlier task.

## Forward review

### Related changes

- Builds on `write-each-task-as-a-card` and `start-the-task-with-the-longest-chain-first`. Needs lane lgasyncgate-1206
  (the gate off the turn). Related: `keep-coding-while-the-train-proves` (the loop does not wait for the train).

### Options

Two-way door: with no independent task the runner waits as today.

### Load and time budget

At most two extra gate runs per loop on red; no extra turn on a clean rebase.

### Complexity

O(tasks) per boundary for the independence test.

### Resource bounds

Two gated commits per loop; one ref per conflicting stacked task, deleted when the task closes.

### Recursion and re-entry

A rebase that conflicts ends the stack; the task re-enters as open with its ref.

### Failure and degraded mode

A verdict that never arrives holds the stack at depth two and the seat's `gate_wait` minutes show it.

### Security and tenancy

n/a: the change's own branch.

### Public interface

Refs `refs/lagrange/stacked/CHANGE/TASK`; `turn` events name the gated commit a task stacked on.

### Observability

`metrics` `gate_wait` minutes; the `turn` event of a stacked task.

### Second and third step

Stack across changes once trains prove merged trees.
