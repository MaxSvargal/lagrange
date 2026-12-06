## Context

A branch is stranded when its work is only there. A name or a state read off `openspec/changes/` (FR-828) cannot see
code commits, and `lane/*` (FR-401) misses `orch/*`, `draft/*` and every other prefix.

## Decisions

- D1. "Main holds it" is `git cherry origin/main <branch>` with no `+` line, so a squash-free cherry-pick or rebase
  counts as held; a squash merge shows as unheld and the item says so (the person answers drop).
- D2. "Open loop or lane" reads three facts that already exist: a `refs/claims/*` ref naming the branch, a loop run
  whose branch is it, a worktree on it. Any one keeps the branch silent.
- D3. The owner is the loop that pushed (its push event), else the tip's author; the item is addressed to
  `orchestrator` when neither maps to a person.
- D4. The key is `stranded:<branch>@<tip>` so a pushed commit opens a new item and a closed branch closes its own.

## Reuse record

Reused: `Inbox.alert/3`, `Inbox.close/3`, `Claims`' ref listing, `Git.run/2`. Not used: a new store of kept branches
(a keep is an inbox answer).

## Enforcement

`test/lagrange/loop/stranded_test.exs` builds a bare repo with branches and keys `coding-loop/FR-2067/S1` to `S4`.

## Forward review

### Related changes

- `sweep-unmerged-branches-whose-changes-main-holds`: the settled complement; untouched.
- `show-branch-drift-against-main`: drift of `lane/*`; untouched.

### Options

Two-way door: the steward call is removed; no ref is ever changed.

### Load and time budget

One `git cherry` per old branch per pass, to be MEASURED by task 1.1.

### Complexity

O(B x C) for B old branches and C unheld commits.

### Resource bounds

Items are keyed by branch and tip; closed items leave the inbox.

### Recursion and re-entry

None: the pass only reads refs and writes inbox items.

### Failure and degraded mode

A branch that cannot be read is skipped and named in the pass report.

### Security and tenancy

Reads refs only; it never fetches a branch's files.

### Public interface

New: `Lagrange.Loop.Stranded.scan/2` and the item kind.

### Observability

The inbox item and `stranded_branch_days`.

### Second and third step

The item may offer a one-step land when the branch merges clean.
