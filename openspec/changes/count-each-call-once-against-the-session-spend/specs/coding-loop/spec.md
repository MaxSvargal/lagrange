## ADDED Requirements

### Requirement: `coding-loop/FR-376` - the spend cap counts each call once

The session spend of `coding-loop/FR-285` SHALL count the context of
each model call once, by the call's message id, however many stream
events that call emits, so the sum that halts a turn is the sum its turn
event reports. A turn halted by the cap SHALL record its overflow with
the kind `total`, and its ask SHALL name the sum and the cap.

#### Scenario: a call of several events counts once {#coding-loop/FR-376/S1}
- **GIVEN** `session_tokens: 100000`, `session_spend: 2`, and a fake agent whose calls each have a context of 90000 tokens and emit three assistant events with one message id
- **WHEN** a coder turn runs
- **THEN** the turn halts at its third call, not its first, and the run parks blocked with an ask naming 270000 and 200000 and an overflow event of kind `total`

#### Scenario: under the cap {#coding-loop/FR-376/S2}
- **GIVEN** the settings of S1 and a fake agent with two calls of 90000 tokens, each emitting three events, and a closing note
- **WHEN** a coder turn runs
- **THEN** the turn is not halted and the task closes

### Requirement: `coding-loop/FR-377` - a note-less halt at the context budget continues once

When a coder turn halts at its context budget without a closing note,
and the kept tree holds no more blocking findings than `repairs`, the
run SHALL continue the task once in a fresh session from the kept tree
with the handoff, recording the overflow outcome `continue`. A second
such halt of the same task in the run SHALL park with the outcome
`choose` and its ask, as before. A halt by the spend cap, or a prompt
that starts over the budget, SHALL park blocked as before.

#### Scenario: the first halt continues {#coding-loop/FR-377/S1}
- **GIVEN** a fake agent whose first turn on task 1.1 edits a file and halts at the context budget with no note, and whose second turn closes 1.1 with a passing check
- **WHEN** the loop runs 1.1
- **THEN** the overflow event's outcome is `continue`, the second turn starts in a new session with the first turn's edit in its tree, and 1.1 closes

#### Scenario: the second halt asks {#coding-loop/FR-377/S2}
- **GIVEN** a fake agent whose turns on task 1.1 both halt at the context budget with no note
- **WHEN** the loop runs 1.1
- **THEN** the second overflow event's outcome is `choose`, the run parks waiting with the choose ask, and no third turn runs
