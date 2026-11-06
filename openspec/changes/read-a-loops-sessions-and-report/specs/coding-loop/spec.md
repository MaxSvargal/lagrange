## ADDED Requirements

### Requirement: `coding-loop/FR-023` — a person or an agent reads a session as a digest

`mix lagrange.loop transcript RUN` SHALL print a digest of each turn,
read from the stream the engine captured for it (every run the loop
starts sets `capture_raw_stream?`), or, once that capture is swept, from
the harness's own session file: tool calls counted by name, each
failed tool call with its message, each denial, the files changed, the
check's verdict and the tokens spent. `--task` SHALL narrow it to one
task, `--full` SHALL print the recorded stream, and `--search TEXT` SHALL
find turns across runs whose stream holds the text, naming run, task and
turn. A turn whose stream is gone from both SHALL show as gone, with
the verdict and tokens its run events hold. The loop SHALL keep no
stream of its own. The MCP server SHALL serve the same digest.

#### Scenario: a turn that kept failing {#coding-loop/FR-023/S1}
- **GIVEN** a task whose coder ran the same failing command four times
- **WHEN** a person reads its digest
- **THEN** the digest names the command, its count and its last error in one line, and its size does not grow with the command's output

#### Scenario: search across runs {#coding-loop/FR-023/S2}
- **WHEN** a person searches for a finding's message
- **THEN** each turn whose stream holds it is named by run, task and turn

#### Scenario: a swept capture {#coding-loop/FR-023/S3}
- **GIVEN** a turn whose captured stream was swept, and a second turn whose session file is gone too
- **WHEN** a person reads the run's digest
- **THEN** the first turn's digest is read from its session file, and the second shows as gone with its verdict and tokens

### Requirement: `coding-loop/FR-024` — a report across runs says whether the loop pays

`mix lagrange.loop report` SHALL print, for runs in a period, from the
same run events `status` reads (`coding-loop/FR-022`,
`coding-loop/FR-034`): tasks converged and parked by reason, repairs and
restarts per converged task, reviewer rounds per change, denials by
tool, input, cache-read and output tokens and cost per converged task,
and changes archived. A number whose turns did not report usage SHALL be
marked incomplete.

#### Scenario: a week {#coding-loop/FR-024/S1}
- **GIVEN** recorded runs of a week with two converged tasks and one parked
- **WHEN** a person runs `report --since 7d`
- **THEN** it shows two converged, one parked with its reason, and the repairs, cache-read tokens and tokens per converged task
