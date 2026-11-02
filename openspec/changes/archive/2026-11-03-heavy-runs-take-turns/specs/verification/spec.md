## ADDED Requirements

### Requirement: `verification/FR-911` — `mix gatehouse.fix` exits non-zero when a fix fails

`mix gatehouse.fix` SHALL run every step's `{:run, command}` fix, and SHALL exit non-zero naming
each command that exited non-zero.

#### Scenario: one fix of two fails {#verification/FR-911/S1}
- **WHEN** two steps failed and the first's fix command exits non-zero
- **THEN** the second's fix still ran, and `mix gatehouse.fix` raises naming the first command

#### Scenario: every fix succeeds {#verification/FR-911/S2}
- **WHEN** each failed step's fix command exits 0
- **THEN** `mix gatehouse.fix` returns normally
