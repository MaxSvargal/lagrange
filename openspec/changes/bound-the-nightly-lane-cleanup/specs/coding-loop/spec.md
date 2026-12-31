## ADDED Requirements

### Requirement: `coding-loop/FR-12477` - a failed unit the loop does not name reaches the inbox

The watch SHALL record and reset every failed transient `lagrange-*` unit whose main process is gone. One that is not a
loop, answer or prepush unit SHALL also raise one open inbox item for its name, with its result, exit status and time,
for the orchestrator.

#### Scenario: a hand-started unit that failed becomes an item {#coding-loop/FR-12477/S1}
- **GIVEN** a failed `lagrange-redeliver-*` unit and a failed answer unit
- **WHEN** the watch ticks
- **THEN** one item names the first with its reason, and it is recorded and reset
