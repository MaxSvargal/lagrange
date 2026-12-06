## ADDED Requirements

### Requirement: `coding-loop/FR-2069` - a coder turn ends at its own tests and the full gate runs off the turn by default

A coder turn SHALL end once the task's own tests are green. A loop with no `task_gate:` setting SHALL check a coder turn in the slot only with the guard steps of `coding-loop/FR-2026` (`readonly`, `test_integrity`, `task_ledger`), commit the task and start the next turn, and SHALL run the full gate (`loop: [gate:]`) on that commit off the slot: `task_gate:` defaults to `:async`. `task_gate: :sync`, the full gate in the slot, SHALL run only where a loop names it; any other value SHALL be refused. A plan run keeps its own gate.

#### Scenario: the default loop checks a turn with its guards and gates the commit off the slot {#coding-loop/FR-2069/S1}
- **GIVEN** a loop with no `task_gate:` setting, a change with tasks 1.1 and 1.2 and a full gate that never answers
- **WHEN** the runner runs the change
- **THEN** both tasks close, each turn's `check` event is the guards' (`front`), each task commit has a `task_gate_started` event, and no full gate ran in the slot

#### Scenario: the default is off the slot and an unknown mode is refused {#coding-loop/FR-2069/S2}
- **GIVEN** no `task_gate:` setting, and `task_gate: :later`
- **WHEN** the settings are validated
- **THEN** the first holds `:async` and the second fails naming `task_gate: :later`

### Requirement: `coding-loop/FR-2066` - a coder turn never polls a gate

A coder turn SHALL NOT wait on or poll a gate. The turn-waits hook (`coding-loop/FR-481`) SHALL refuse `mix gatehouse.heavy` and `mix gatehouse.passed` in a coder turn, and its refusal SHALL tell the coder to end the turn with its closing note, since the runner gates the task's commit after the turn and a red comes back as the next prompt. No refusal and no line of the coder's system prompt SHALL name a way to wait on a gate.

#### Scenario: a gate poll is refused and told to end the turn {#coding-loop/FR-2066/S1}
- **GIVEN** a coder Bash call `mix gatehouse.heavy wait 41`, `mix gatehouse.heavy status` or `mix gatehouse.passed HEAD`
- **WHEN** the turn-waits hook reads it
- **THEN** the call is refused by the `gate-poll` rule, whose line tells the coder to end the turn with its closing note and says a red comes back as the next prompt with its failing output

#### Scenario: nothing tells a coder how to wait on a gate {#coding-loop/FR-2066/S2}
- **GIVEN** the turn-waits rules file and the coder's system prompt
- **WHEN** every rule's instead text and the prompt are read
- **THEN** none names `mix gatehouse.heavy`

### Requirement: `coding-loop/FR-2067` - a red task commit leads the next turn of its change with its failing output

When the off-slot gate of a task commit ends red with findings the agent owns, the first prompt of the next coder turn of that change SHALL carry them and SHALL tell the coder to fix them first: the task and commit they belong to, and for each finding its file, line and the failure text as the gate printed it, cut only at 2000 characters per finding (`coding-loop/FR-279` cuts other findings at 300), so one repair turn can fix it without running the gate again.

#### Scenario: the red leads the next prompt with its whole failure text {#coding-loop/FR-2067/S1}
- **GIVEN** task 1.1's commit gated red by a test failure whose text is longer than 300 characters, while 1.2 is coded
- **WHEN** the next turn of the change starts
- **THEN** its prompt holds the red of task 1.1 naming its commit, the test file and line and the whole failure text, and tells the coder to fix it first

### Requirement: `coding-loop/FR-2068` - the round cap is fixed and each turn records its first-edit round

The round cap of `coding-loop/FR-1650` SHALL default to 22 model rounds whatever the session budget. Each coder `turn` event SHALL record `first_edit_round`, the 1-based model round of the turn's first edit tool, or nil when the turn made no edit, so the cap can be read against the turns that do edit.

#### Scenario: a turn records the round of its first edit {#coding-loop/FR-2068/S1}
- **GIVEN** a stream whose third model call is the first to use an edit tool, and a stream with no edit
- **WHEN** their figures are read
- **THEN** `first_edit_round` is 3 for the first and nil for the second
