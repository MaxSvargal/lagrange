## Context

See proposal.md, Why. `Lagrange.Loop.Git.start_point/3` picks `origin/green`
when `git diff --quiet origin/green main -- openspec/changes/<change>` holds
for each change of the loop. The picker (`Lagrange.Loop.Tasks.pick/3`) then
reads the dependencies on the loop's worktree, cut from that start point.

## Evidence

- `packages/lagrange_loop/lib/lagrange/loop/git.ex`, `start_point/3`, compared
  `openspec/changes/<change>` alone.
- RESHER's loop checkout: `refs/remotes/origin/green` last fetched forward on
  2026-12-07 (its reflog); `openspec/changes/archive/2026-12-11-174-speed-up-and-stabilize-tests`
  and `INDEX.tsv` line 38 on main; `Gatehouse.OpenSpec.Roadmap.build/1` over
  a copy of main's `openspec/` gives 175 and 211 no unmet dependency and no
  held task.

## Decisions

- D1. The same `git diff` takes, besides the change's directory, the
  directory of each change its `depends_on` on the base names: the name as
  given, or `<number>-*` for a number. A dependency archived, ticked or edited
  on the base since green differs and keeps the base; one that is the same,
  or names no change on either side, keeps green.
- D2. The picker is unchanged: on a start point whose dependencies match the
  base, it judges them as the watch does.

## Forward review

### Related changes

- `hold-only-the-tasks-a-dependency-touches` (`verification/FR-9123`, `coding-loop/FR-2104`): its held reason is what the loop logged.

### Options

Two-way door: judging held dependencies on the base inside `Tasks.pick/3` was the other
option; it leaves the coder on a tree whose dependency is still open.

### Load and time budget

One `git show` of the change's metadata per change at loop start; the diff
takes more paths in the same command.

### Complexity

One private function in `Lagrange.Loop.Git`.

### Resource bounds

Bounded by the change's `depends_on` list.

### Recursion and re-entry

None.

### Failure and degraded mode

Metadata that does not read leaves the change's own directory alone, as
before.

### Security and tenancy

None: reads the checkout's refs only.

### Public interface

None changed.

### Observability

The runner already prints "the loop starts from origin/green" only when it
does.

### Second and third step

None planned.
