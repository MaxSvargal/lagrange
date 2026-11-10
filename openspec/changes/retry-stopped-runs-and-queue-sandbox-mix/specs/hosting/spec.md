## ADDED Requirements

### Requirement: `sandbox/FR-312` — the mix commands of one sandbox run one at a time

The mix commands sent to one sandbox SHALL run one at a time, in the order they get the sandbox's turn, so two never race for one build directory. A command that is not a mix command, and a command for another sandbox, SHALL NOT wait for that turn. A mix command run while the same caller holds the turn SHALL run at once.

#### Scenario: two mix commands for one sandbox take turns {#sandbox/FR-312/S1}

- **WHEN** two mix commands are sent to one sandbox at the same time
- **THEN** the second starts only after the first ended

#### Scenario: other sandboxes and other commands do not wait {#sandbox/FR-312/S2}

- **GIVEN** a mix command holds a sandbox's turn, and runs a nested mix command itself
- **WHEN** a command that is not mix is sent to that sandbox, and a mix command to another sandbox
- **THEN** the nested command and both others run without waiting for the turn
