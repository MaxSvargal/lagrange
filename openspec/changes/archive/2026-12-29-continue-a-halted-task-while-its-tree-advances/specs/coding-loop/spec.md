## MODIFIED Requirements

### Requirement: `coding-loop/FR-376` - the spend cap counts each call once

The session spend of `coding-loop/FR-285` SHALL count the context of
each model call once, however many stream events that call emits, so
the sum that halts a turn is the sum its turn event reports. A call
SHALL be identified by its message id together with its input,
cache-creation and cache-read tokens: the events of one call share all
four, and a later call that reuses the message id, as the agent CLI
does within a turn, carries other figures and SHALL count as a call of
its own. The turn's figures, its peak and the spend counter SHALL read
calls by this one identity. A turn halted by the cap SHALL record its
overflow with the kind `total`, and its ask SHALL name the sum and the
cap.

#### Scenario: a call of several events counts once {#coding-loop/FR-376/S1}
- **GIVEN** `session_tokens: 100000`, `session_spend: 2`, and a fake agent whose calls each have a context of 90000 tokens and emit three assistant events with one message id
- **WHEN** a coder turn runs
- **THEN** the turn halts at its third call, not its first, and the run parks blocked with an ask naming 270000 and 200000 and an overflow event of kind `total`

#### Scenario: under the cap {#coding-loop/FR-376/S2}
- **GIVEN** the settings of S1 and a fake agent with two calls of 90000 tokens, each emitting three events, and a closing note
- **WHEN** a coder turn runs
- **THEN** the turn is not halted and the task closes

#### Scenario: a reused message id is two calls {#coding-loop/FR-376/S3}
- **GIVEN** a stream fixture of the probe sequence: two assistant events of message id `msg_011Ch2u8` with input 2, cache creation 12545 and cache read 11382, two user tool results, then an assistant event of the same id with input 2, cache creation 234 and cache read 23927
- **WHEN** the stream's calls and figures are read
- **THEN** there are two calls with contexts 23929 and 24163, the figures sum cache creation 12779 and cache read 35309, the peak is 24163, and the events give two call keys

#### Scenario: reused ids count against the cap {#coding-loop/FR-376/S4}
- **GIVEN** the settings of S1 and a fake agent whose calls all carry one message id, with contexts 80000, 85000, 90000 and 95000, each emitting two events
- **WHEN** a coder turn runs
- **THEN** the turn halts at its third call, its turn event's input is 255000, and its overflow event has kind `total` and outcome `blocked`

#### Scenario: a halted turn peaks at the context that halted it {#coding-loop/FR-376/S5}
- **GIVEN** `session_tokens: 220000`, `repairs: 0`, and a fake agent whose calls all carry one message id, with contexts 100000, 150000, 230000 and 240000
- **WHEN** a coder turn runs
- **THEN** the turn halts at its third call, its turn event's peak is 230000 and its input 480000, and its overflow event has kind `hard`

### Requirement: `coding-loop/FR-377` - a note-less halt at the context budget continues while its session moves the tree

When a coder turn halts at its context budget without a closing note,
the run SHALL continue the task in a fresh session from the kept tree
with the handoff, recording the overflow outcome `continue`, while the
task has continued fewer than `repairs` times in the run and the kept
tree differs from the tree the halted session started from: the task's
tree when it started, or the kept tree the last continue restored. A
commit and a changed diff both count. The kept tree's blocking findings
SHALL NOT decide it. The run SHALL park with the outcome `choose` and
its ask when the session moved no line or the continues are used up. A
halt by the spend cap, or a prompt that starts over the budget, SHALL
park blocked as before.

#### Scenario: the first halt continues {#coding-loop/FR-377/S1}
- **GIVEN** a fake agent whose first turn on task 1.1 edits a file and halts at the context budget with no note, and whose second turn closes 1.1 with a passing check
- **WHEN** the loop runs 1.1
- **THEN** the overflow event's outcome is `continue`, the second turn starts in a new session with the first turn's edit in its tree, and 1.1 closes

#### Scenario: the second halt asks {#coding-loop/FR-377/S2}
- **GIVEN** `repairs: 1`, a `change_spend` that does not hold the change, and a fake agent whose turns on task 1.1 each edit a file and halt at the context budget with no note
- **WHEN** the loop runs 1.1
- **THEN** the first overflow event's outcome is `continue`, the second is `choose`, the run parks waiting with the choose ask, and no third turn runs; with `repairs: 2` two continue, the third is `choose`, and no fourth turn runs

#### Scenario: a session that moved no line asks {#coding-loop/FR-377/S3}
- **GIVEN** a fake agent whose first turn on task 1.1 halts at the context budget with no note and writes no file
- **WHEN** the loop runs 1.1
- **THEN** the overflow event's outcome is `choose`, its reason says the session moved no line, and no second turn runs

#### Scenario: blocking findings do not stop the continue {#coding-loop/FR-377/S4}
- **GIVEN** `repairs: 1`, a check that reports three blocking findings, and a fake agent whose first turn on task 1.1 edits a file and halts at the context budget with no note
- **WHEN** the loop runs 1.1
- **THEN** the first overflow event's outcome is `continue` and a second turn starts in a new session

## RENAMED Requirements

- FROM: `### Requirement: `coding-loop/FR-377` - a note-less halt at the context budget continues once`
- TO: `### Requirement: `coding-loop/FR-377` - a note-less halt at the context budget continues while its session moves the tree`
