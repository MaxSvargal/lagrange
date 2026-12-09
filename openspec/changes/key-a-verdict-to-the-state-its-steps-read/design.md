## Context

See proposal.md, Why. The record trusts that a tree decides a verdict; a step that also reads the worktree breaks that for reds only. A green on such a tree stays safe to reuse, since the worktree at that run held the state the step needed; a red may name state that is gone.

## Decisions

- **D1. Declare it on the step, not infer it.** A step marks `reads: :worktree`, the way it marks its `paths:`, so the check is a table the gate tooling can list.
- **D2. Mark the verdict, do not drop it.** The red is still recorded with `scope: worktree`, so the ledger and the watch see it; only the commit gate ignores it.

## Risks / Trade-offs

- [A step misses its mark] -> the old behaviour for that step: the red sticks and `mix precommit` clears it.

## Forward review

### Related changes

- `record-one-verdict-per-tree` (approved): defines the record this change refines.
- `key-each-gate-step-on-its-own-inputs` (approved, superseded in part): keys the step cache, not the verdict.

### Options

Two-way door: remove the mark and the red sticks as before.

### Load and time budget

A rerun costs one gate run after a worktree-state red, in place of a refused commit and a hand run.

### Complexity

One step field and one branch in the commit gate.

### Resource bounds

None.

### Recursion and re-entry

A rerun that fails again records another `worktree` red; no loop.

### Failure and degraded mode

An unreadable record behaves as no record: the gate runs.

### Security and tenancy

No gate is skipped: the rerun is the full gate.

### Public interface

The `reads:` step field and `scope` in a verdict row.

### Observability

The verdict row and its description name the scope.

### Second and third step

None.
