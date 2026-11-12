## Context

See proposal.md, "Why". `Ops.Land` (`coding-loop/FR-249`, `FR-251`) already
makes the land tree, merges, gates and checks the ancestor; it stops at
printing the push.

## Decisions

- **Ship wraps the land, it does not repeat it.** `Ops.Land` gains public
  `dir/3`, `env/1`, `keepalive/0` and `ancestor/2`; `Ops.Ship` calls
  `Ops.Land.run/3` and only then fetches, checks, pushes and confirms. A
  `:land` option replaces the land function in tests, so a main that
  moves after the land is reproducible.
- **A moved main stops the ship.** A second run reuses the land tree,
  merges `origin/main` and reruns the gates. Rebasing would push a tree no
  gate ran on in this command.
- **The log row has the decisions log's seven columns** (date, session,
  repo, what, why, evidence, undo). The undo is the reverse diff of the
  push applied with `--3way`, not `git revert SHA`: the pushed head is a
  merge, and when the land merged a moved `main` its first parent is not
  the old `main`, so no single `revert -m` undoes it.
- **`lane.done` deletes with `git branch -D` after its own check.** `-d`
  compares with the invoking checkout's `HEAD`, which need not be `main`.
  `git worktree remove` runs without `--force`, so uncommitted work keeps
  the worktree.
- **The lane table reads the worktree's files for status.** A change the
  lane has not committed yet still shows; one the lane removed shows
  `removed`.

## Reuse record

- `Ops.Land`: adopted whole, four helpers made public.
- `Gatehouse.OpenSpec.LaneNew.default_dir/2`: adopted as the lanes root
  for `lane.done` and `lagrange.lanes`.
- `mix gatehouse.push` (`verification/FR-1166`): not adopted; it rebases
  over a moved main, which this command refuses.
- `see-the-unlanded-lanes` (draft, `testing/FR-1026`): plans `mix
  gatehouse.branches` aliased `mix lagrange.lanes`, reading branches, not
  worktrees, and unbuilt. This change takes the `lagrange.lanes` name for
  the worktree table; that draft keeps `gatehouse.branches` and drops or
  renames its alias.

## Risks / Trade-offs

- The push runs the `pre-push` hook of the land tree; a red hook stops
  the ship after the land with the hook's report. → The fix line says to
  fix it in the tree and run again.
- `lagrange.lanes` runs five git commands per lane. → Tens of lanes take
  a second or two; no cache.
