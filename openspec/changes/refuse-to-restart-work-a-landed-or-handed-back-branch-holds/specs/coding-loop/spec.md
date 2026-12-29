## ADDED Requirements

### Requirement: `coding-loop/FR-10011` - work a branch already holds is not started again

`mix gatehouse.lane.new NAME --change CHANGE` SHALL, before it creates a branch, worktree or claim, refuse CHANGE when it
is carried, and `mix lagrange.loop run CHANGE` SHALL refuse it only when a hand-back branch carrying it can land
(`coding-loop/FR-10159`), and SHALL take up a landed commit carrying an open task (`coding-loop/FR-10158`) and a
hand-back that conflicts with `main` (`coding-loop/FR-10159`) instead of refusing. A change is carried: by a hand-back branch, a `lane/*` branch of `origin` whose
head `origin/main` does not hold, other than the branch the command would create, with a commit outside
`origin/main` naming CHANGE in its `Change:` trailer; or by a commit on `origin/main` that changes a path outside
`openspec/`, names CHANGE in its `Change:` trailer and names in a `Task:` trailer a task of CHANGE that `main`'s `tasks.md` leaves open, or names
CHANGE in a `Change:` trailer with no `Task:` trailer while no task of CHANGE is ticked on `main`, unless `main`'s
`tasks.md` names that commit in a `Progress: SHA` line (a part of an open task, not its whole). The refusal SHALL
name each branch with its head and `mix lagrange.ship BRANCH`, and each commit with its short sha, subject and task
ids. A ref that cannot be read SHALL be skipped.

#### Scenario: an unlanded hand-back carries the change {#coding-loop/FR-10011/S1}
- **GIVEN** a repository whose `origin` holds `lane/fix-1` with a commit carrying `Change: fix-it` that `main` lacks
- **WHEN** `mix gatehouse.lane.new again --change fix-it` runs, and the reader runs for `mix lagrange.loop run fix-it`
- **THEN** each refuses naming `lane/fix-1`, its head and `mix lagrange.ship lane/fix-1`, and no branch, worktree or claim exists

#### Scenario: a landed commit carries an open task {#coding-loop/FR-10011/S2}
- **GIVEN** `main` holds a commit changing `lib/a.ex` with `Change: fix-it` and `Task: 1.1`, and `fix-it`'s `tasks.md` on `main` leaves 1.1 open
- **WHEN** the reader runs for `fix-it`
- **THEN** it names that commit's short sha, its subject and task 1.1

#### Scenario: a commit tasks.md names as progress carries nothing {#coding-loop/FR-10011/S4}
- **GIVEN** `main` holds a commit changing `lib/a.ex` with `Change: fix-it` and `Task: 1.1`, and `fix-it`'s `tasks.md` on `main` leaves 1.1 open with a line `Progress: SHA` naming that commit
- **WHEN** the reader runs for `fix-it`
- **THEN** it names nothing and the command goes on

#### Scenario: nothing carries the change {#coding-loop/FR-10011/S3}
- **GIVEN** a hand-back of another change, a landed `lane/*` branch carrying `fix-it`, and a commit on `main` that only edits `openspec/changes/fix-it/`
- **WHEN** the reader runs for `fix-it`
- **THEN** it names nothing and the command goes on

### Requirement: `coding-loop/FR-10012` - every unlanded hand-back is listed and an old one alerts

`mix lagrange.loop status` SHALL print one line per hand-back branch of `coding-loop/FR-10011`, `handback BRANCH: SHORT,
AGE old, CHANGES`, its age counted from the committer time of its head, and `--json` SHALL hold the same under
`handbacks`. At each tick the watch SHALL keep one open `handback:BRANCH` alert item, for the orchestrator, for each
hand-back older than 30 minutes, announced once, and SHALL close it once the branch is held by `origin/main` or gone.
On a host whose profile names `lane_reports`, the watch SHALL count a branch `lane/NAME` for the alert only when
`NAME.report` there holds a `NAME-READY` or `NAME-DONE` line. The status line and the refusal of `coding-loop/FR-10011`
SHALL still name every unlanded branch.

#### Scenario: status lists a hand-back with its age {#coding-loop/FR-10012/S1}
- **GIVEN** `origin` holds `lane/fix-1`, unlanded, whose head was committed 45 minutes ago with `Change: fix-it`
- **WHEN** the status lines are built
- **THEN** one line names `handback lane/fix-1:`, its short head, `45 min old` and `fix-it`

#### Scenario: an old hand-back alerts until it lands {#coding-loop/FR-10012/S2}
- **GIVEN** the hand-back of S1, and `lane/new-1` committed 10 minutes ago
- **WHEN** the watch's hand-back step runs, then `lane/fix-1` is merged into `origin/main` and it runs again
- **THEN** the first run opens one `handback:lane/fix-1` item and none for `lane/new-1`, and the second closes it

#### Scenario: a branch without a hand-back in its lane's report alerts nobody {#coding-loop/FR-10012/S3}
- **GIVEN** `lane/base-1` and `lane/fix-1`, both unlanded for 45 minutes, and a report of `fix-1` with a `READY` line
- **WHEN** the watch's hand-back step runs
- **THEN** one item stands, for `lane/fix-1`

### Requirement: `coding-loop/FR-10013` - the orchestrator lands before it re-briefs

The `lagrange-orchestrator` skill SHALL tell the orchestrator, before it briefs any new fix lane, to list the unlanded
hand-backs (`mix lagrange.loop status`) and the landed commits for the symptom (`git log --grep`, the change's task
records), and to land or tick what it finds instead of re-briefing; and to land with `mix lagrange.ship`, which waits
on no heavy check (`coding-loop/FR-256`).

#### Scenario: the skill text says it {#coding-loop/FR-10013/S1}
- **GIVEN** the `lagrange-orchestrator` skill source
- **WHEN** it is read
- **THEN** it names `unlanded hand-backs`, `git log --grep` and `mix lagrange.ship` before any new fix lane
