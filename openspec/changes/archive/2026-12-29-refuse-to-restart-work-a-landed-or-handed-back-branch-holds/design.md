## Context

See `proposal.md`, "Evidence". The task commit writes `Change: CHANGE` and one `Task: ID` per task
(`Gatehouse.OpenSpec.TaskCommit`); a lane pushes `lane/NAME` (`mix gatehouse.lane.push`).

## Decisions

- **D1. One reader, two callers.** `Gatehouse.OpenSpec.Carried.of(root, change)` lists what carries a change: each
  hand-back branch (`refs/remotes/origin/lane/*` whose head `origin/main` does not hold) with a commit outside
  `origin/main` that names the change in its `Change:` trailer (a `Task:` trailer holds only the task id), and each
  commit on `origin/main` that changes a path outside `openspec/`, names the change in its `Change:` trailer and
  names a task of it in a `Task:` trailer that `main`'s `tasks.md`
  leaves open, or names the change in a `Change:` trailer with no `Task:` trailer while no task of it is ticked on
  `main`. `lane.new` and `loop run` call it after their own fetch, so it reads refs and fetches nothing.
- **D2. Refuse with the way forward.** The refusal names each branch with its head and the command that lands it
  (`mix lagrange.ship BRANCH`), or each commit with its subject and the task ids, and says to tick or land instead
  of starting again. A change that a hand-back carries for the same branch the lane would create is not refused
  (a lane that resumes its own branch).
- **D3. Age by the head's committer time.** A hand-back's age is the time since the committer time of its head:
  `lane.push` pushes the commit the lane just made. 30 min is the alert line (owner, 2026-12-12).
- **D4. Items by prefix.** The watch keeps the `handback:` items with `Lagrange.Loop.Inbox.sync/3` and announces the
  new ones with `Inbox.announce/3`, so a landed branch closes its item at the next tick with no extra read.

## Risks

- A branch that will never land (an abandoned lane) blocks its change until it is deleted on `origin`: the refusal
  names it, and deleting or landing it is one command.

## Forward review

### Related changes

`land-each-ready-branch-the-moment-it-merges` (`coding-loop/FR-256`: landing at once, so a hand-back is short-lived).

### Options

Two-way door: the refusal and the alert are removed by one revert. Rejected: a flag that skips the refusal; the refusal names the one command that clears it.

### Load and time budget

One `git for-each-ref` and one `git log` per hand-back branch over its commits outside `main`, plus one `git log
--grep` on `main`, per call and per tick.

### Complexity

Linear in hand-back branches and their unlanded commits.

### Resource bounds

Reads refs only; no fetch beyond the caller's own.

### Recursion and re-entry

None.

### Failure and degraded mode

A ref that cannot be read is skipped, never refused on: the caller goes on as before.

### Security and tenancy

Unchanged: reads the repository's own refs.

### Public interface

The refusal text of `mix gatehouse.lane.new --change` and `mix lagrange.loop run`; the hand-back lines and `handbacks`
JSON field of `mix lagrange.loop status`; the `handback:BRANCH` inbox items.

### Observability

The inbox items and the status lines.

### Second and third step

Land a hand-back from the watch once it compiles (`coding-loop/FR-256`) instead of alerting.
