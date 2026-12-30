## Context

Related changes, and what each leaves to this one:

- `review-and-land-a-finished-change` (approved) owns the runner's
  landing: `coding-loop/FR-020` archives and merges, `FR-032` lands one
  branch at a time by a compare-and-swap of the base, `FR-043` writes the
  review record. Its one-at-a-time rule holds inside one runner; this
  change makes it hold across every orchestrator on the repository.
- `give-each-loop-role-a-versioned-skill` (`coding-loop/FR-145`, `FR-146`)
  wrote `lagrange-reviewer/references/landing.md`, the lane landing in
  six steps. The lander runs those steps; this change does not reorder
  them.
- `hand-back-a-lane-after-a-trial-merge` (`testing/FR-1034`) owns the
  verdict record keyed by tree. The lander runs the hand-back as a step.
- `Gatehouse.HeavyRun` (`testing/FR-935`) seats the lander's finish
  gate like any heavy run.
- `mix lagrange.land` (`coding-loop/FR-249`, `FR-251`) lands named
  branches by hand and merges a moved `origin/main`; `mix gatehouse.push`
  (`verification/FR-1166`) pushes. The lander adds the queue and
  pushes nothing.

### Measurements

- Not measured: how often two finish gates overlap on one repository.

## Decisions

### D1. The queue is files in the common git directory

`git rev-parse --git-common-dir` is the one directory every worktree of
a repository shares. The queue is `lagrange/land/queue/` there, one file
per entry named `<sequence>-<branch with slashes as dashes>.json`,
written by a temporary file and `rename`. The land log is
`lagrange/land/log.jsonl`, appended. Rejected: a git ref per
entry (`refs/land/*`), which orders by name only and carries no lane
path; a server process, which is a daemon to keep alive.

### D2. The lander lock is a file created exclusively, with the start time

`lagrange/land/lander.json` is created with `File.open(path, [:write,
:exclusive])`, so only one creator wins. It holds the pid and the start
time `ps -o lstart= -p PID` prints, as the heavy-run tickets do. A reader
that finds the pid dead, or alive with another start time, removes the
file and tries the exclusive create again; two readers racing on a stale
lock both remove it and only one create succeeds. The lander rewrites the
lock's `heartbeat` after each step so `status` can show what it is doing.

### D3. The lander runs the reference's steps as functions

`Gatehouse.OpenSpec.Land` implements the six steps of `landing.md` as
functions over git and mix, in that order: rebase, `mix gatehouse.handback`, `mix prepush` holding a heavy-run seat,
the ancestry check and `merge --no-ff`, the tree check, the review note.
The runner's
`Lagrange.Loop` landing enqueues its change's branch and calls `run`.

## Reuse record

- `landing.md`'s steps, `mix gatehouse.handback`, `mix prepush`,
  `Gatehouse.Base` and the review note writer of `coding-loop/FR-043`.
- `Gatehouse.HeavyRun` (`testing/FR-935`).
- Rejected: GitHub merge queues (the work is local; the owner pushes by
  hand); `git rerere` for repeated rebases (hides a conflict the lane
  must see).

## Enforcement

- `coding-loop/FR-155`: tests in `gatehouse_openspec` over a
  fixture repository with two linked worktrees and a fast
  stand-in for `mix gatehouse.handback` and `mix prepush`, a seam the
  lander takes as its step runner.

## Risks / Trade-offs

- [A long queue] one lander serializes every landing. That is the point;
  the finish gate is the cost a landing pays anyway, and two in parallel
  on one machine were slower than two in a row.
- [A wedged lander] a lander stuck on a step holds the lock. Its
  heartbeat shows the step and time; a person kills it, and the next
  `run` recovers the lock by D2.

## Migration Plan

The queue and lock with the steps run by the lander, then the runner.
Landing by hand keeps working while no lander holds the lock.

## Open Questions

None open.
