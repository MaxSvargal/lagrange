## Context

Landing a lane runs `mix lagrange.ship BRANCH...` (ops) or, for a hotfix,
`mix gatehouse.hotfix.land`. Both stopped on causes a machine can settle,
and the lanes they did land kept their disk.

## Evidence

- `mix gatehouse.hotfix.land` in RESHER: `** (UndefinedFunctionError) function ResherGates.LoopGates.steps/1 is undefined (module ResherGates.LoopGates is not available)`; reproduced by the FR-004 test with the fix removed.
- 178, `~/manual/lanes-1214/land.log`: `lane/rs59-1215`, `lane/rs76-1215` and `lane/rs79-1214: conflict with main`, naming no file; `rs79-1214: compile red: error: syntax error before: 'Resher'` (a list item appended without its comma); `rsdeps-1214: conflict in mix.lock is not an append` stays a refusal by design. Which of the unnamed conflicts were pure appends the log does not say; the union names its files from now on.
- 178, read-only: `df -h /` 713G of 886G used (84%), `du -sh ~/loops/_loop/worktrees` 73G; 45 lane worktrees under `~/loops/_loop/worktrees/resher/lanes`, 39 with heads on `origin/main`, each with `_build/as-dev2bel`, `as-dev3bel` or `as-gate` of 650 to 730 MB.

## Goals / Non-Goals

Goals: the four causes above end without a person. Non-goals: unions of
lockfiles or of edited lines; host script edits.

## Decisions

- **D1. Prepend `Mix.Project.compile_path()` at rehearsal.** The compile step built the project in a child process; putting its ebin on the path is the least code and leaves the product's gate config as it is.
- **D2. One union module for both landings.** `Gatehouse.MergeDrivers.Append.resolve/2` reads the three stages of each unmerged path; it resolves only when every path is a pure append on both sides (the base's last line may gain a comma) or a catalog the `po` merge settles without a marked entry, else it changes nothing and returns the paths. It reuses the `git merge-file --diff3` hunk walk of `Gatehouse.MergeDrivers` with its own pick.
- **D3. Clear build copies as their owners before `git worktree remove`.** The accounts are read from the `_build/as-USER` names, so only those owners' files are removed, through `lagrange-as`, and a file of any other owner keeps the worktree whole. `git worktree remove` stays without `--force`.
- **D4. The marker pattern lives once, in `Gatehouse.OpenSpec.Tier.no_behavior/1`.** The other readers call it, so a new form is one edit.

## Risks / Trade-offs

- [A union could order two appended list items in a way a person would not] -> order is fixed (one side, then the other) and only appended lines are joined; any edit of a line refuses.
- [Clearing files as another account] -> only the accounts named by the worktree's own `_build/as-USER` folders, only through `lagrange-as`, only for a worktree the prune judges landed and clean.

## Forward review

### Related changes

- `speed-up-the-lane-gate-and-record-every-run`: lands lanes through the same `mix lagrange.ship`; this change only adds what a failed merge may still settle.
- The `po` merge driver of `coding-loop/FR-2690` is reused, not changed.

### Options

Two-way door: each part is a branch on a failure path (a failed merge, a refused removal, an unknown marker form) and can be reverted alone.

### Load and time budget

One `git show` per stage of each unmerged path on a failed merge; one walk of a landed worktree's files before its removal.

### Complexity

One new internal module (`Gatehouse.MergeDrivers.Append`), `Gatehouse.WorktreeRemoval.clear/2` split out of `remove/3`.

### Resource bounds

Bounded by the conflicted files of one merge and the files of one worktree.

### Recursion and re-entry

None. A rerun of a landing after a union finds the merge done; a rerun of the prune finds the worktree gone.

### Failure and degraded mode

A conflict that is not a pure append aborts the merge and names the files, as before. A build copy that cannot be cleared keeps the worktree whole and names the files.

### Security and tenancy

Files are removed as another account only through `lagrange-as`, only for accounts the worktree's own `_build/as-USER` folders name, and only in a worktree judged landed and clean. No tenant data is read.

### Public interface

`Gatehouse.Worktrees.remove/3` and `Gatehouse.Worktrees.Prune.run/2` take a `:removal` option; `Gatehouse.WorktreeRemoval.clear/2` is new (internal tier). The public API snapshots do not change.

### Observability

The hotfix route's merge line names each file taken by union; the prune report names each worktree removed or kept with its reason.

### Second and third step

Run the prune for every landed lane from the loop's landing, then retire 178's host landing scripts.

## Test ceiling

`packages/gatehouse/test.ceiling` raises its `sync` row from 20 to 22: `hotfix_land_gates_module_test.exs` compiles a fixture product on the code path, which cannot run async, and no smaller shape tests that a gates module on the project compile path is read. Measured 22 sync tests (standing grant 25).
