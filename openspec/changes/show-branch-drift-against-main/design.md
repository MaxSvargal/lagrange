## Context

`Gatehouse.Branches.unlanded/1` lists the tips of `lane/*` branches, local
and remote, that `main` does not hold. The drift report reads them with
three git calls and writes nothing. The measurements of 2026-11-05 (83
branches, 15 unlanded, `lane/gates` 18 ahead, 302 behind, 10 conflicting
paths) come from the retired `see-the-unlanded-lanes`.

## Decisions

1. **One read module, one task.** `Gatehouse.Branches` owns the reads and
   the pure row shape, and `mix gatehouse.branches` prints. The module is
   the seam a later consumer can call.
2. **Conflicts by `git merge-tree --write-tree`.** It names the conflicting
   paths with no ref, index or worktree change. A lane older than the
   threshold is flagged by its tip commit time, not its branch time.
3. **A remote twin counts once.** A branch present locally and on a remote
   at the same tip is one row.
4. **Landed lanes are counted, not listed.** The summary line prints a
   `git branch -d` for each and runs none.

## Reuse record

- `mix lagrange.lanes` (`coding-loop/FR-258`) stays the worktree table and
  is named by the report's last line.
- `Gatehouse.Base` for the `main` ref.
- Rejected: extending `mix lagrange.lanes` with behind and conflict
  columns, since a branch with no worktree has no row there.

## Risks / Trade-offs

- A squash-landed lane looks unlanded; the conflict count against `main`
  shows it, and the report does not guess.
- `merge-tree` cost grows with the number of unlanded branches; the report
  reads each once.

## Migration Plan

Additive. No product changes.
