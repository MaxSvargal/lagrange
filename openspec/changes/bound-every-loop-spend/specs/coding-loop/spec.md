## ADDED Requirements

### Requirement: `coding-loop/FR-281` - a plan run that did not land runs once per change text

The watch SHALL NOT start a plan run for a change whose newest ended
plan run did not land, while the change's directory on the base is the
tree that run started from, unless a person answered that run and it
does not wait again. The change SHALL wait with a reason that names the
run, its outcome and the directory. A replan whose resumed planner
session faults before its first call SHALL go on once in a new session
from the last closing note.

#### Scenario: a plan run that ended without landing {#coding-loop/FR-281/S1}
- **GIVEN** an approved change without a plan under `plan_approval: :auto` whose plan run stalled
- **WHEN** the watch ticks twice on the same base
- **THEN** neither tick plans the change, and its waiting reason names the run and `openspec/changes/c/`

#### Scenario: the change's text changes {#coding-loop/FR-281/S2}
- **GIVEN** that change held by its stalled plan run
- **WHEN** a commit on the base edits `openspec/changes/c/proposal.md` and the watch ticks
- **THEN** the tick plans the change

#### Scenario: a resumed planner session that faults {#coding-loop/FR-281/S3}
- **GIVEN** change C planned by session P in an earlier plan run
- **WHEN** a replan resumes P and the agent answers that it has no such session
- **THEN** the run goes on in a new session whose prompt holds the earlier closing note

### Requirement: `coding-loop/FR-282` - every end of a task counts, and a change that spends without closing a task is held

The stream breaker SHALL count each task run once in its window, SHALL
count every verdict and harness fault besides converged tasks, and SHALL
read a change without `stream:` as its own stream. When the turns of a
change spent more than `change_spend` (default 3) times
`session_tokens` in input, cache-creation and output tokens since its
last closed task, landing or the last lift of its hold, the loop SHALL
place the hold `change:<id>`, open one alert, and start no turn of the
change until `mix lagrange.loop resume --change NAME` lifts it.

#### Scenario: ten parks of one task in ten runs {#coding-loop/FR-282/S1}
- **GIVEN** a change without `stream:` whose task `plan` parked in ten task runs
- **WHEN** the watch ticks
- **THEN** the change's stream is held naming its parked share

#### Scenario: a change over its spend {#coding-loop/FR-282/S2}
- **GIVEN** `session_tokens: 220000` and turns of change C that spent 700000 fresh tokens since its last closed task
- **WHEN** the watch ticks and a loop of C reaches its next turn
- **THEN** the hold `change:C` stands with one alert naming 700000 and 660000, the tick does not start C, and the loop parks C's task without a turn

### Requirement: `coding-loop/FR-283` - an answer to an overflow starts a new session

An answer other than `rewrite:` to a parked task whose ask starts with
`overflow:` SHALL start a new session with the continue prompt, the
handoff and the answer, and SHALL NOT resume the session that overflowed.

#### Scenario: continue after an overflow {#coding-loop/FR-283/S1}
- **GIVEN** a task parked on `overflow: choose continue, split or rewrite`
- **WHEN** a person answers `continue`
- **THEN** the next turn resumes no session and its prompt holds the earlier session's partial note and the answer

### Requirement: `coding-loop/FR-284` - a reviewer turn runs under the coder's guards

A reviewer turn SHALL halt a call at `session_tokens`, SHALL take the
machine's turn slot, SHALL be recorded as a `turn` event with role
`reviewer`, and SHALL NOT be asked again after a harness error.

#### Scenario: a reviewer turn {#coding-loop/FR-284/S1}
- **GIVEN** a reviewer whose first turn fails with a harness error
- **WHEN** the finish reviews the change
- **THEN** one reviewer turn ran, with the machine slot and a budget halt, and the review is `unknown` naming the error

#### Scenario: a reviewer turn is recorded {#coding-loop/FR-284/S2}
- **GIVEN** a reviewer that passes the change in one turn
- **WHEN** the finish reviews the change
- **THEN** a `turn` event with role `reviewer` holds the turn's tokens

### Requirement: `coding-loop/FR-285` - a session's total spend is bounded

A turn SHALL halt once the contexts of its session's calls sum to
`session_spend` (default 20) times `session_tokens`, and the task SHALL
park `blocked` with an ask that names the total and the cap.

#### Scenario: a session over its total {#coding-loop/FR-285/S1}
- **GIVEN** `session_tokens: 100000` and `session_spend: 2`
- **WHEN** a turn's calls of 90000 tokens each sum past 200000
- **THEN** the turn halts at its third call and the run parks blocked naming the total and 200000

### Requirement: `coding-loop/FR-286` - runs waiting on the same ask alert once

When three or more runs of a change wait on the same ask, ids and
numbers aside, the watch SHALL open one alert and SHALL place the hold
`change:<id>`. A usage-limit refusal repeated past its reset SHALL keep
one open item per change.

#### Scenario: three runs on one ask {#coding-loop/FR-286/S1}
- **GIVEN** three parked runs of change C whose asks differ only in their run ids
- **WHEN** the watch ticks twice
- **THEN** one alert names the ask and the three runs, and the hold `change:C` stands

#### Scenario: a repeated limit fault {#coding-loop/FR-286/S2}
- **GIVEN** a usage-limit refusal repeated past its reset twice for change C
- **WHEN** the loop records both
- **THEN** one open item names the fault

### Requirement: `coding-loop/FR-287` - a restarted unit resumes the task's session

The runner SHALL record each turn's session on its running task run,
and a start of the same task in the same loop SHALL resume that session.

#### Scenario: exit 75 after a turn {#coding-loop/FR-287/S1}
- **GIVEN** a task whose first turn ran in session S and whose check then exits 75
- **WHEN** the loop starts again
- **THEN** the task's next turn resumes S

### Requirement: `coding-loop/FR-288` - the finish rehearses once per tree

The finish SHALL NOT run a rehearsal turn when the change's
`rehearsal.txt` records outcome `converged` for the current
`packages/lagrange_loop/lib` tree.

#### Scenario: a rehearsal already recorded {#coding-loop/FR-288/S1}
- **GIVEN** a change whose `rehearsal.txt` records the current lib tree and the finish gate asks for a rehearsal
- **WHEN** the finish grades the change
- **THEN** no rehearsal turn runs

### Requirement: `coding-loop/FR-289` - a task whose check already passes is told so

When a task's start check passes with nothing failing, the task's first
prompt SHALL say that the check already passes and ask the coder to
prove the task done by its verify step, or name what is still missing,
before changing code.

#### Scenario: a passing start check {#coding-loop/FR-289/S1}
- **GIVEN** a task whose start check passes with no findings
- **WHEN** the runner starts the task
- **THEN** the first prompt says the check already passes and asks for the proof or the missing part

### Requirement: `coding-loop/FR-290` - a loop diffs against the commit its worktree was cut from

The runner SHALL grade, hand off and review a branch against the fork
point of the branch and the start point the worktree was cut from, and
SHALL NOT diff against the base branch's name, which a host's checkout
may hold at an older commit.

#### Scenario: a local base older than the start point {#coding-loop/FR-290/S1}
- **GIVEN** a repository whose local `main` lags `origin/green` by a commit that adds `lib/other.ex`, and the plan worktree cut from `origin/green`
- **WHEN** the plan run checks its plan of change C
- **THEN** no finding names `lib/other.ex` and the plan converges
