# Hand-back and task commits

## Task commit shape

`mix gatehouse.openspec.task_commit CHANGE TASK` writes it. By hand,
only while that command is missing:

```
First sentence of the task text, cut at a word to 50 characters

Change: CHANGE
Task: TASK
Co-Authored-By: <model> <address>
```

Subject first, one blank line, then the trailers, nothing else. Write
the message to a file and pass it with `git -C <wt> commit -F <file>`,
so no shell quoting changes it.

## Hand-back, field by field

- **Head**: the full sha of your last commit and the branch. Check it
  with `git -C <wt> rev-parse HEAD` just before you write it.
- **Tasks**: each task you ticked, its verify step, and for a behaviour
  task its `Fault-injection:` and `Caught-by:` lines as written in
  `tasks.md`. A task you started and did not finish: its state and
  where its work is.
- **Ids taken**: every requirement and scenario id you added, so the
  orchestrator can keep lanes' ranges apart.
- **Gates**: each command you ran last and its result, on the head you
  report. "Green" without the command is not a result.
- **Decisions**: each choice the specs left to you, one line, and the
  file where you recorded it (design, SCR, commit message). A decision
  only in chat is lost.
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
Gates: mix precommit ok; openspec validate --strict ok; mix gatehouse.openspec.ids 0 collisions
Decisions: default root is the checkout's sibling _loop (design D1)
Open questions: none
Base findings: none
Budget: 96000 of 220000
```
