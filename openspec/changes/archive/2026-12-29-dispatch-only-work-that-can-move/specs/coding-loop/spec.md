## ADDED Requirements

### Requirement: `coding-loop/FR-10400` - a task whose last stop waited on an unmet prerequisite gets no turn

Before the turns of a loop, the runner SHALL read each picked task's last `held` verdict in the store. When its hold is `after:ID`, `after:CHANGE ID` or `change:NAME` and is met neither at the loop's base nor on the head of the loop's branch, the runner SHALL skip the task with a `skipped` event naming the hold and the base, start no turn for it, and hold the later tasks of its change as a held run's wait holds them (`coding-loop/FR-1984`).

#### Scenario: an unmet change wait starts no turn until the change is archived on the base {#coding-loop/FR-10400/S1}
- **GIVEN** task 1.1 of change `c` whose last `held` verdict holds on `change:other-change`, and `other-change` open on the base
- **WHEN** the loop runs `c`, then again after `other-change` is archived on the base
- **THEN** the first loop sends no turn and records `skipped` naming `change:other-change`, and the second converges task 1.1

#### Scenario: a task wait met on the base runs at once {#coding-loop/FR-10400/S2}
- **GIVEN** task 1.1 of change `c` whose last `held` verdict holds on `after:other-change 1.1`, and a commit with `Change: other-change` and `Task: 1.1` on the base
- **WHEN** the loop runs `c`
- **THEN** task 1.1 gets its turn

### Requirement: `coding-loop/FR-10401` - a task whose own check already passes on the base is ticked from its output

A task that names scenario ids, each cited by a tracked `_test.exs` file of the checkout, and carries its record (`Fault-injection:` and `Caught-by:` lines, or `{no-behavior: R}`) SHALL run its `Verify:` commands as a `gate` task does (`coding-loop/FR-2158`) before any coder turn: green SHALL tick and commit the task with the commands' output in its closing note and no model turn; red SHALL start the coder turn with the failing command and its output. A task with an uncited scenario or no scenario SHALL run no command first.

#### Scenario: a cited scenario whose check passes is ticked with no turn {#coding-loop/FR-10401/S1}
- **GIVEN** task 1.1 naming a fixture scenario id with its record and `Verify: mix test test/a_test.exs`, and `test/a_test.exs` citing that id
- **WHEN** the loop runs and the command exits 0
- **THEN** no agent request is sent, the branch ticks 1.1, and the closing note carries the command's output

#### Scenario: an uncited scenario goes to the coder with no pre-run {#coding-loop/FR-10401/S2}
- **GIVEN** the same task with no tracked test citing its scenario id
- **WHEN** the loop runs
- **THEN** no command runs before the coder's turn

### Requirement: `coding-loop/FR-10402` - a canned stop is answered in its session

When a turn ends partial with a closing note that names no block, the runner SHALL, before it opens any ask, give the session the line `Lagrange.Loop.Settle` would answer the ask `blocked: task ID: REASON` with, record a `settled` event with its class and `in_session: true`, and open no inbox item. The answered stop SHALL be recorded as a stop, so a second stop with no edit holds as `coding-loop/FR-10295` says. A stop the settle pass would hold or escalate, or the same stop again in the session, SHALL park as before.

#### Scenario: a canned stop is answered in its session {#coding-loop/FR-10402/S1}
- **GIVEN** a turn that stops partial with "let the runner's check judge the tree", and one that stops with "I stopped here"
- **WHEN** the runner judges the turn
- **THEN** the next request resumes the same session with "this is not a blocker" or "name the block", one `settled` event has `in_session: true`, and the inbox is empty

#### Scenario: the same stop again parks with its ask {#coding-loop/FR-10402/S2}
- **GIVEN** a turn that stops with "let the runner's check judge the tree", and its answered turn that edits and stops with it again
- **WHEN** the runner judges the second turn
- **THEN** the run parks with the ask `blocked: task 1.1: let the runner's check judge the tree`
