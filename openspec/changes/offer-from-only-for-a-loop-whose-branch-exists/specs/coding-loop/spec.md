## ADDED Requirements

### Requirement: `coding-loop/FR-1598` - `--from` is offered only for an existing branch

The loop's hints (`inbox`, stalls, failures, crashes, stop) SHALL name `run CHANGE --from LOOP` only when the branch `loop/CHANGE/LOOP` exists, and SHALL name `run CHANGE` otherwise. `mix lagrange.loop run CHANGE --from LOOP` with a missing branch or an unknown loop SHALL end with a one-line error and a non-zero exit, and SHALL NOT print a stack trace.

#### Scenario: a gone branch gets no --from hint {#coding-loop/FR-1598/S1}
- **GIVEN** an in-progress loop row whose branch was deleted
- **WHEN** the inbox is rendered
- **THEN** the line holds `run CHANGE` and not `--from`

#### Scenario: run refuses a missing branch in one line {#coding-loop/FR-1598/S2}
- **GIVEN** `--from` naming a loop with no branch
- **WHEN** `run` starts
- **THEN** it prints one error line naming the missing branch, exits non-zero, and prints no stack trace
