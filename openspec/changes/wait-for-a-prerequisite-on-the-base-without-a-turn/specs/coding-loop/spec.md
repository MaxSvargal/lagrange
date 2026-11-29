## ADDED Requirements

### Requirement: `coding-loop/FR-713` - a task starts only when its prerequisites are on the loop's base

Before it starts a task, the loop SHALL read the task's prerequisites
against the head of the loop's base, never against the worktree: the
predecessors of `coding-loop/FR-465`; each change in the change's
`depends_on`, each `{after: NAME}` marker and each "after `NAME` lands"
phrase, met only when NAME is archived on the base; each
`{after: NAME#ID}` marker, met only when task ID of change NAME is ticked
on the base; and the change's own approval, met only when its
`.openspec.yaml` and `contract.yaml` read `approved` on the base. A
change named by a leading number SHALL resolve to the one change
directory whose name starts with that number. A task with an unmet
prerequisite SHALL be `queued`: the loop SHALL create no run, spend no
turn, record no park, open no ask and add nothing to the breaker window,
and the wait line SHALL name the prerequisite and the base sha read.

#### Scenario: a dependency archived only on a branch does not start the task {#coding-loop/FR-713/S1}
- **GIVEN** change `b` with `depends_on: [a]`, where `a` is archived in the loop's worktree but open on the base
- **WHEN** the watch ticks
- **THEN** no run of `b` starts, no turn is recorded, and `b`'s wait line names `a` and the base sha

#### Scenario: a task of another change is read by its marker {#coding-loop/FR-713/S2}
- **GIVEN** task 5.2 of change `154` marked `{after: 151#1.5}`, and task 1.5 of change `151` ticked on the base
- **WHEN** the watch ticks
- **THEN** task 5.2 starts, and with 1.5 unticked on the base it stays `queued` naming `151#1.5`

#### Scenario: an approval held only on a train starts nothing {#coding-loop/FR-713/S3}
- **GIVEN** change `203` whose `contract.yaml` reads `approved` on a train branch and `draft` on the base
- **WHEN** the watch ticks
- **THEN** no task of `203` starts and its wait line reads that its approval is not on the base

### Requirement: `coding-loop/FR-714` - a run that names an unmet prerequisite is withdrawn

When a running task's park or closing note names a prerequisite of
`coding-loop/FR-713` that the base does not hold, the loop SHALL record
the cause `dependency`, end the run `withdrawn` as `coding-loop/FR-467`
does, open no ask, add nothing to the breaker window or the stall count,
and queue the task until the prerequisite is on the base.

#### Scenario: a park on another change's landing is a withdrawal {#coding-loop/FR-714/S1}
- **GIVEN** a running task of change `184` that parks with "waits for 151 to land", and `151` open on the base
- **WHEN** the run closes
- **THEN** the run ends `withdrawn` with cause `dependency`, no ask opens, and the task is `queued` naming `151`

#### Scenario: withdrawals do not hold the stream {#coding-loop/FR-714/S2}
- **GIVEN** a stream whose last ten runs are four withdrawals of `coding-loop/FR-714/S1` and six converged runs, and `park_ceiling` 0.3
- **WHEN** the breaker reads the window
- **THEN** the stream is not held
