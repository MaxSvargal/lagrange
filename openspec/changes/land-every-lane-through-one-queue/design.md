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
  (`verification/FR-1166`) pushes. The lander adds the queue and the
  archive, and pushes nothing.
- `start-and-hand-back-a-lane-by-command` adds the lane report
  (`coding-loop/FR-153`); a returned entry's findings are written there.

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
functions over git and mix, in that order: archive (when D4 says so),
rebase, `mix gatehouse.handback`, `mix prepush` holding a heavy-run seat,
the ancestry check and `merge --no-ff`, the tree check, the review note.
`landing.md` keeps the steps as text for a person landing by hand and
names `mix gatehouse.land` as the normal route. The runner's
`Lagrange.Loop` landing enqueues its change's branch and calls `run`.

### D4. Archive when every task is ticked, except critical

The task ledger (`Gatehouse.OpenSpec.TaskLedger`) reads the lane
branch's `tasks.md`. All ticked and not `critical`: archive in the lane
before the rebase, so a refused archive returns the entry before any
merge. `critical`: land the code; the sweep archives after the review
record holds the person's accept. The sweep enqueues a synthetic entry
for the base itself, so its archive commit goes through the same lock
and gates.

## Reuse record

- `landing.md`'s steps, `mix gatehouse.handback`, `mix prepush`,
  `Gatehouse.Base` and the review note writer of `coding-loop/FR-043`.
- `Gatehouse.HeavyRun` (`testing/FR-935`).
- `Gatehouse.OpenSpec.TaskLedger` and `Gatehouse.OpenSpec.PersonQueue`
  (the critical archive waits there).
- `Gatehouse.LaneReport` from `start-and-hand-back-a-lane-by-command`.
- Rejected: GitHub merge queues (the work is local; the owner pushes by
  hand); `git rerere` for repeated rebases (hides a conflict the lane
  must see).

## Enforcement

- `coding-loop/FR-155` and `FR-157`: tests in `gatehouse_openspec` over a
  fixture repository with two linked worktrees and a fast
  stand-in for `mix gatehouse.handback` and `mix prepush`, a seam the
  lander takes as its step runner.
- The skill text: a plugin test, and the `prompt_names` step.

## Risks / Trade-offs

- [A long queue] one lander serializes every landing. That is the point;
  the finish gate is the cost a landing pays anyway, and two in parallel
  on one machine were slower than two in a row.
- [A wedged lander] a lander stuck on a step holds the lock. Its
  heartbeat shows the step and time; a person kills it, and the next
  `run` recovers the lock by D2.
- [Archive too early] a lane may tick its last task while another lane
  of the same change still runs. The ledger reads the lane's branch, so
  a change split over lanes archives with its last lane only when the
  other lanes' tasks are ticked on that branch; otherwise it stays open
  and the sweep archives it after.

## Migration Plan

The queue and lock with the steps run by the lander, then the returned
entry's report, then the archive and sweep, then the skill text and
the runner. Landing by hand keeps working while
no lander holds the lock; `landing.md` says to check `mix gatehouse.land
status` first.

## Open Questions

None open. The proposal's Q1 was decided by the orchestrator on 2026-11-06
as the proposal records it, and the tasks follow those
answers.
