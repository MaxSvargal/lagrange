## ADDED Requirements

### Requirement: `coding-loop/FR-236` - a loop run prints a line per phase

`Lagrange.Loop.Runner.run/3` SHALL take a `progress:` function of one
argument and, when given, SHALL call it with one short line for each of: a
task started (its id and its title cut to 60 characters), a coder session
started or resumed, a coder turn ended (tokens, or unknown when the CLI
reported none), a check passed or failed (the findings count), a task
ticked, a task overflowed, a task parked with its ask, stalled or refused,
a harness fault, and the loop ended with its outcome and exit code. Each line
SHALL come from the event the runner records for that phase. Without the
function the runner SHALL print nothing. `mix lagrange.loop run` SHALL pass
`Mix.shell().info/1`.

#### Scenario: a converging run {#coding-loop/FR-236/S1}
- **GIVEN** a task whose first turn fails the check and whose second passes it
- **WHEN** the loop runs with a `progress:` function
- **THEN** it receives the task line with its title cut to 60 characters, the session line, a turn line, `check failed: 1 findings`, `check passed`, the ticked line and last `loop ended: converged, exit 0`

#### Scenario: a parked task {#coding-loop/FR-236/S2}
- **GIVEN** a task whose closing note is blocked
- **WHEN** the loop runs with a `progress:` function
- **THEN** it receives the overflow line, the parked line with the ask, and last `loop ended: waiting, exit 10`

#### Scenario: no function, no output {#coding-loop/FR-236/S3}
- **WHEN** the loop runs with no `progress:` function
- **THEN** it prints nothing

### Requirement: `coding-loop/FR-237` - a task commit's subject is a short sentence

The subject of a task commit, written for the loop and for a lane by
`Gatehouse.OpenSpec.TaskCommit.message/3`, SHALL be `CHANGE TASK: TEXT`,
TEXT being the first sentence of the task's first line, cut at a word
boundary to at most 50 characters; the trailers `Change:` and `Task:` SHALL
follow as before.

#### Scenario: the sentence is cut at a word {#coding-loop/FR-237/S1}
- **GIVEN** a task "Prove the test kit under rootless, after 3.5. As each account starts it runs more"
- **WHEN** its commit message is built
- **THEN** the subject is `c 3.6: Prove the test kit under rootless, after 3.5`, and a longer sentence ends at the last whole word within 50 characters

#### Scenario: the loop writes it {#coding-loop/FR-237/S2}
- **GIVEN** a loop run of a task with a long text
- **WHEN** the task commits
- **THEN** the commit subject is the short subject
