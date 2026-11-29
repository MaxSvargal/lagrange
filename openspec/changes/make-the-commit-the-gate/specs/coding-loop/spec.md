## ADDED Requirements

### Requirement: `coding-loop/FR-521` - a lane commits its ticked tasks in one commit

`mix gatehouse.openspec.task_commit CHANGE --ticked` SHALL commit what is
staged as every task that the staged `tasks.md` of CHANGE ticks and the
`tasks.md` of HEAD leaves open, in task order. The message SHALL carry one
`Change:` trailer and one `Task:` trailer per such task, then the trailers
given with `--trailer`. With one such task the subject SHALL be that task's
subject under `coding-loop/FR-237`; with more, it SHALL be the several-task
subject of `coding-loop/FR-237`: a subject given by `--subject`, else the
change's title followed by `<first id> to <last id>`, at most 50
characters. It SHALL refuse, naming the cause and committing
nothing, when the staged `tasks.md` ticks no task that HEAD leaves open, or
when a ticked task that changed behaviour lacks its `Fault-injection:` or
`Caught-by:` line (`verification/FR-1004`). `TASK` and `--ticked` SHALL NOT
be given together. A commit through `task_commit TASK` keeps its shape.

#### Scenario: three ticks, one commit {#coding-loop/FR-521/S1}
- **GIVEN** a fixture change `add-a-profile-reader` whose HEAD `tasks.md` leaves 1.1, 1.2 and 2.1 open, and a staged `tasks.md` ticking all three, each with its two lines
- **WHEN** `task_commit CHANGE --ticked` runs
- **THEN** one commit is made whose message holds one `Change:` trailer, the `Task:` trailers 1.1, 1.2 and 2.1 in that order, and the subject `Add a profile reader 1.1 to 2.1`

#### Scenario: nothing newly ticked {#coding-loop/FR-521/S2}
- **GIVEN** a staged `tasks.md` equal to HEAD's
- **WHEN** `task_commit CHANGE --ticked` runs
- **THEN** it exits non-zero naming that no task is newly ticked, and HEAD is unchanged

#### Scenario: a tick without its evidence {#coding-loop/FR-521/S3}
- **GIVEN** a staged `tasks.md` ticking a behaviour task with no `Caught-by:` line
- **WHEN** `task_commit CHANGE --ticked` runs
- **THEN** it exits non-zero naming the task and the missing line, and HEAD is unchanged

#### Scenario: the lane report reads ticks from tasks.md {#coding-loop/FR-521/S4}
- **GIVEN** a lane whose one commit ticks 1.1, 1.2 and 2.1
- **WHEN** `Gatehouse.OpenSpec.Lane.report/1` runs
- **THEN** its `tasks` items name all three with their verify steps and their two lines
