## Context

An answer resumes a parked task in its worktree. The worktree is the loop's,
owned by the loop's account, so the person or orchestrator answering
usually cannot clean it by hand. Today the answer's restore assumes a clean
worktree (`packages/lagrange_loop/lib/lagrange/loop/worktree.ex:259-264`) and
gives up when it is not
(`packages/lagrange_loop/lib/lagrange/loop/runner.ex:1135-1147`).

## Evidence

REPORTED 2026-11-23 by the orchestrator: `mix lagrange.loop answer` for RESHER
runs `f787e304` (`203-pick-precommit-tests-by-the-diff` 1.1) and `be564f44`
(203 6.1) failed restoring `refs/loop/RUN/TASK` because each worktree held an
uncommitted `tasks.md` edit. The answers queued for them are rows in
`~/orch/answers-1123.tsv` on 130.17.17.61 (dev2), read 2026-11-23.

MEASURED 2026-11-23, read on `origin/main`: the only place the answer path
handles a dirty worktree is the error text of `restore_kept/4`
(`packages/lagrange_loop/lib/lagrange/loop/runner.ex:1141-1147`); the base
merge is skipped on a dirty tree
(`packages/lagrange_loop/lib/lagrange/loop/runner.ex:1106-1107`), so the
restore is the step that fails.

## Goals / Non-Goals

Goals: an answer never refuses for files it can keep, never loses one, and
says what it kept. Non-goals: the answer's transport and who answers (see
the proposal).

## Decisions

### D1. Set the files aside under a ref, as a parked diff is kept (`coding-loop/FR-790`)

`Worktree.set_aside(path, ref)` does what `Worktree.keep/2`
(`packages/lagrange_loop/lib/lagrange/loop/worktree.ex:247-255`) does: a
snapshot tree with untracked files, a commit on HEAD, `update-ref`, then a
hard reset and clean. The answer calls it first, before
`Worktree.switch/2`, so the switch and the restore meet a clean tree. The
ref name ends in `-uncommitted` so `gc` and `reap` treat it as they treat
`refs/loop/RUN/TASK`. Alternative: `git stash` (rejected: the stash stack is
shared by every worktree of the clone, and a stash entry has no name the
loop can find again).

### D2. Put them back on top, and send conflicts to the turn (`coding-loop/FR-790`)

After the kept diff is restored, the answer runs `cherry-pick --no-commit`
of the saved commit and `reset -q`, as `Worktree.restore/2` does. A clean
apply names the files. A conflict goes through the existing `in_turn/5`
path of `coding-loop/FR-382`, with the conflict text naming the saved ref, so
the coder resolves it in the answer's turn.

### D3. A restore that already happened (`coding-loop/FR-790`)

When the snapshot tree equals the tree of the kept ref, the files are the
kept diff from an earlier answer that failed after its restore. The answer
skips the cherry-pick and says so instead of stacking the diff twice.

## Risks / Trade-offs

- An edit a person meant as a correction to the run lands in the coder's
  tree. That is today's intent of an uncommitted edit; the answer names it.
- One more ref per answered run, removed by `gc` with the run's other refs.

## Forward review

### Related changes
- Approved `cut-the-orchestrators-load-found-on-1122` (`coding-loop/FR-757`):
  the served `answer` runs this same code.
- Approved `close-every-ask-its-run-can-no-longer-take` (`coding-loop/FR-740`).

### Options
Set aside and reapply (chosen); refuse and name the files (today); discard
them (rejected: loses work).

### Load and time budget
Two git commands more per answer on a dirty tree, none on a clean one.

### Complexity
About 40 lines in `runner.ex` and `worktree.ex`.

### Resource bounds
One ref per answered run.

### Recursion and re-entry
A second answer finds the ref of the first; `update-ref` replaces it after
its tree was applied, so nothing is lost (S3).

### Failure and degraded mode
A failed set-aside leaves the worktree as it was and returns today's error.

### Security and tenancy
None: the same worktree and account.

### Public interface
One line on the answer's output, one field in `worktree_restored`, one
setting.

### Observability
The event names the files and the ref.

### Second and third step
Use the same set-aside wherever the runner restores a kept diff.
