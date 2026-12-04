## ADDED Requirements

### Requirement: `coding-loop/FR-1989` - an archive refusal whose every reason is a task record gets a repair turn

When a code loop finds every task of a change ticked and the archive
check refuses it, and every reason is a task record the coder owns (a
ticked task without a required note, a note of the wrong shape, a
`{no-behavior:}` marker without a reason), the runner SHALL give the coder
a repair turn naming each task and the line it lacks, up to the config's
`repairs`, and SHALL ask the archive check again. When a reason is not a
task record, or the repairs are spent, the run SHALL park with key
`archive_ready` and an ask naming every reason.

#### Scenario: a missing note gets a repair turn {#coding-loop/FR-1989/S1}
- **GIVEN** a change whose every task is ticked, task 1.1 without a `Fault-injection:` line, `repairs: 2`, and a scripted coder that adds the line
- **WHEN** the loop runs the change
- **THEN** one `repair` row names task 1.1 and the change is archived

#### Scenario: a reason the coder does not own parks {#coding-loop/FR-1989/S2}
- **GIVEN** the change of S1 with an undecided SCR as well
- **WHEN** the loop runs the change
- **THEN** no coder is started and the run parks with key `archive_ready` naming the SCR and task 1.1

#### Scenario: spent repairs park {#coding-loop/FR-1989/S3}
- **GIVEN** the change of S1 and a scripted coder that adds nothing
- **WHEN** the loop runs the change
- **THEN** the run parks with key `archive_ready`, its ask names task 1.1 and the repairs that ran
