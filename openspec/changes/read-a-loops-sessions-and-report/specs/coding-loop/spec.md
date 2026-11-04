## ADDED Requirements

### Requirement: `coding-loop/FR-023` — a person or an agent reads a session as a digest

`mix lagrange.loop transcript RUN` SHALL print, from the turn streams the
loop recorded, a digest of each turn: tool calls counted by name, each
failed tool call with its message, each denial, the files changed, the
check's verdict and the tokens spent. `--task` SHALL narrow it to one
task, `--full` SHALL print the recorded stream, and `--search TEXT` SHALL
find turns across runs whose stream holds the text, naming run, task and
turn. The MCP server SHALL serve the same digest.

#### Scenario: a turn that kept failing {#coding-loop/FR-023/S1}
- **GIVEN** a task whose coder ran the same failing command four times
- **WHEN** a person reads its digest
- **THEN** the digest names the command, its count and its last error in one line, and its size does not grow with the command's output

#### Scenario: search across runs {#coding-loop/FR-023/S2}
- **WHEN** a person searches for a finding's message
- **THEN** each turn whose stream holds it is named by run, task and turn

### Requirement: `coding-loop/FR-024` — a report across runs says whether the loop pays

`mix lagrange.loop report` SHALL print, for runs in a period: tasks
converged and parked by reason, repairs per converged task, reviewer
rounds per change, denials by tool, tokens and cost per converged task,
and changes archived. A number whose turns did not report usage SHALL be
marked incomplete.

#### Scenario: a week {#coding-loop/FR-024/S1}
- **GIVEN** recorded runs of a week with two converged tasks and one parked
- **WHEN** a person runs `report --since 7d`
- **THEN** it shows two converged, one parked with its reason, and the repairs and tokens per converged task
