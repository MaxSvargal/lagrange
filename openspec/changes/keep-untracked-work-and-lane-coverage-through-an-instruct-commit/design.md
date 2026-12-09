## Context

See proposal.md, Why. Both faults sit in the person step: the commit may reach past its index, and its record is read from the lane base instead of from where it was made.

## Decisions

- **D1. Find the cause by a test, then remove it.** The first task reproduces the loss in a real worktree with an untracked file. The fix commits through a path that never rewrites the worktree (`git commit` of the index only; a temporary index file when needed) and names no `read-tree -u`, `checkout` or `clean`.
- **D2. The instruction commit is the file's new base.** `Gatehouse.Base.instruction/3` already returns `{sha, person, words}`; `test_integrity` diffs the covered file from `sha` instead of the fork point, so one rule serves one or many changes.

## Risks / Trade-offs

- [An instruction made before a later unrelated rewrite of the same file] -> the rewrite is judged as new, which is the safe side.

## Forward review

### Related changes

- `bound-a-persons-instruction-to-what-it-covers` (`verification/FR-9135` to `FR-9140`, approved): this change keeps its covers rules and adds no new way to open a path.

### Options

Two-way door: both rules can be removed without touching history.

### Load and time budget

One extra blob read per covered file; no new process.

### Complexity

One changed base for a diff; no new module.

### Resource bounds

None beyond the files an instruction covers.

### Recursion and re-entry

None. A second instruct on the same index is a second commit as today.

### Failure and degraded mode

When the worktree cannot be left untouched, the task refuses and writes nothing.

### Security and tenancy

No path opens that did not open before: `verification/FR-9137` and `verification/FR-9138` still hold.

### Public interface

None new.

### Observability

The `test_integrity` line names the instruction sha it judged from.

### Second and third step

None.
