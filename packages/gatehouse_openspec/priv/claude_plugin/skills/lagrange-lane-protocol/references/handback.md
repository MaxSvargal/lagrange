# Hand-back and task commits

## Task commit shape

A lane makes one commit at its end,
`mix gatehouse.openspec.task_commit CHANGE --ticked`, for every task the
staged `tasks.md` ticks and HEAD leaves open; a checkpoint of one task is
`task_commit CHANGE TASK`. By hand, only while that command is missing,
one task:

```
--subject TEXT, else the task's {subject:} marker, else the change's title and the task id, at most 50 characters

Change: CHANGE
Task: TASK
Co-Authored-By: <model> <address>
```

Several tasks: the subject is the change's title and `<first id> to
<last id>`, at most 50 characters in all, then `Change:` and one `Task:`
line per task, in task order.

Subject first, one blank line, then the trailers, nothing else. Write
the message to a file and pass it with `git -C <wt> commit -F <file>`,
so no shell quoting changes it.

## The report under the hand-back

Each lane has a report, `lagrange/handback.json` under the worktree's
own git directory, which no commit holds. `mix gatehouse.lane.report`
writes and prints it from git and the verdict record: head, base,
commits, uncommitted paths, ticked tasks with their evidence lines, ids
added and verdicts. Add what only you know as it happens, one note
each: `mix gatehouse.lane.note KIND "TEXT"`, KIND `decision`,
`question`, `base-finding` or `blocker`. The hand-back below is a
summary of the report, not its only copy, so a refused last call loses
nothing. `mix gatehouse.handback --cheap` writes the report on every exit.

## The push

The last command of a lane is `mix gatehouse.lane.push`. It is the push
the orchestrator requests: it pushes `HEAD` to your `lane/NAME` branch on
`server` once the tree is clean, the precommit verdict on it is green
(the lane's commit recorded it) and `mix gatehouse.handback --cheap` passed on
a merge with the current base, and prints the hand-back block with the pushed head. Use that head in the
final message. It is the only push a lane makes.

## A contract test after approval

Write a contract test that the approved contract names and lacks to the
change's proposed tests folder (`proposed/contract/`), never to
`contract/`. Name the command for the orchestrator under **Open
questions**: `mix gatehouse.openspec.approve CHANGE --by orchestrator
--reapprove --commit`. It moves the file and keeps the status; it refuses
a file no contract names and one that would overwrite an approved test.
(check: `approve.late_test`)

## Hand-back, field by field

- **Head**: the full sha of your last commit and the branch. Check it
  with `git -C <wt> rev-parse HEAD` just before you write it.
- **Tasks**: each task you ticked, its verify step, and for a behaviour
  task its `Fault-injection:` and `Caught-by:` lines as written in
  `tasks.md`. A task you started and did not finish: its state and
  where its work is.
- **Ids taken**: every requirement and scenario id you added, so the
  orchestrator can keep lanes' ranges apart.
- **Lines**: `lib` and `test` lines added and removed per ticked task, from
  the report. It informs; no number refuses work.
- **Gates**: each command you ran last and its result, on the head you
  report. "Green" without the command is not a result. A lane ends it with
  `prepush=skipped`: lanes and agents never run a prepush, the train runs it.
  (advisory: the hand-back text is read by the orchestrator; the prepush itself is refused by `Gatehouse.PrepushGrant`)
- **Decisions**: each choice the specs left to you, one line, and the
  file where you recorded it (design, SCR, commit message, a lane
  note). A decision only in chat is lost.
- **Open questions**: product questions for a person, each with
  options, the consequence of each, and a line "Recommended:".
- **Base findings**: failures that also happen on the base alone.
- **Budget**: tokens used against the session budget, and whether you
  stopped at the soft share.

## Example

```
## Hand-back: add-a-host-profile
Head: 3f2a9c1e0b7d4a6f8e2c1b0a9d8e7f6a5b4c3d2e on loop/add-a-host-profile/lane-1
Tasks: 1.1 - host_profile_test.exs S1, S2 pass - Fault-injection: lib/host_profile.ex -- accept unknown keys / Caught-by: S1
Ids taken: none
Lines: lib +120 -0, test +48 -0, ticked tasks 1, 120 lib lines per task, 0.4 test lines per lib line
Gates: task_commit --ticked ok (precommit on the staged tree); openspec validate --strict ok; mix gatehouse.openspec.ids 0 collisions; prepush=skipped
Decisions: default root is the checkout's sibling _loop (design D1)
Open questions: none
Base findings: none
Budget: 96000 of 220000
```
