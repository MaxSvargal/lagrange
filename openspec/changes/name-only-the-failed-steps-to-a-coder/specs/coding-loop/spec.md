## MODIFIED Requirements

### Requirement: `coding-loop/FR-525` - a red the JSON lines do not name is classified before it reaches a coder

When a gate exits non-zero, ends no step `environment` and its JSON lines
name no failing step, the check SHALL take its findings from the gate's
summary line `GATE: N failed, M skipped: STEP, ...`, whose first N names
are the failed steps, one agent-owned finding per failed step carrying the message the gate printed under
`STEP failed:`, or `STEP failed` when it printed none. With no summary
line, output showing a compile failure SHALL give one agent-owned finding
of step `compile` with the output's last 20 lines, and any other output
SHALL end the check as environment kind `harness`, which the runner parks
on as on any environment kind (`testing/FR-1059`), naming the log and the
output's last line. The M skipped steps SHALL NOT be findings; the coder's
resume SHALL list them as not run. No check SHALL carry the finding "named no finding".

#### Scenario: the summary names the step {#coding-loop/FR-525/S1}
- **GIVEN** gate output whose JSON lines all say `passed`, then `registries failed:` followed by `registries peaked at 197 MB against its baseline of 17 MB`, and `precommit: 1 failed, 0 skipped: registries`, with exit 1
- **WHEN** the loop parses it
- **THEN** the check holds one finding of step `registries` whose message holds `197 MB`, and no finding of step `gate`

#### Scenario: two steps in the summary {#coding-loop/FR-525/S2}
- **GIVEN** a summary line `precommit: 1 failed, 1 skipped: credo, dialyzer` and no JSON line failing
- **WHEN** the loop parses it
- **THEN** the check holds one finding, of step `credo`, with its own message, and `dialyzer` is not a finding

#### Scenario: a compile failure before any step {#coding-loop/FR-525/S3}
- **GIVEN** output holding `== Compilation error in file lib/a.ex ==` and no JSON line or summary line, with exit 1
- **WHEN** the loop parses it
- **THEN** the check holds one finding of step `compile` whose message holds `lib/a.ex`

#### Scenario: anything else is a harness fault {#coding-loop/FR-525/S4}
- **GIVEN** output `** (Mix) Could not start application gatehouse` with no JSON line, summary line or compile failure, and exit 1
- **WHEN** the runner judges the check after a turn
- **THEN** the check is environment kind `harness` with no finding, the task parks `waiting` with a reason naming the log and that line, and no repair is counted

#### Scenario: skipped steps reach the coder as not run {#coding-loop/FR-525/S5}
- **GIVEN** a summary line `precommit: 1 failed, 10 skipped: deps.unlock, quarantine, ...`
- **WHEN** the runner resumes the coder on that check
- **THEN** the prompt names `deps.unlock` as failing and the ten others as not run
