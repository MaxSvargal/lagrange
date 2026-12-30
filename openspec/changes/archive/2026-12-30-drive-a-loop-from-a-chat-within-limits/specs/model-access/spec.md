## ADDED Requirements

### Requirement: `model-access/FR-066` — the CLI tier reads a spent subscription as a refusal

The `:delegated_cli` tier SHALL classify a `result` event whose answer is
the harness's usage-limit message as refused for `:quota`, with
`retry_after_ms` up to the reset time the message names, or none when it
names none, and SHALL NOT classify it as a success. A rate limit the
harness reports the same way SHALL be refused for `:rate_limit`.

#### Scenario: a limit with a reset time {#model-access/FR-066/S1}
- **WHEN** a recorded `result` event carries the harness's usage-limit message with a reset time
- **THEN** the turn is refused for `:quota`, and `retry_after_ms` runs to that time

#### Scenario: a limit with no reset time {#model-access/FR-066/S2}
- **WHEN** a recorded `result` event carries the usage-limit message with no reset time
- **THEN** the turn is refused for `:quota` with no `retry_after_ms`, not counted a success
