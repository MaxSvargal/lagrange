## ADDED Requirements

### Requirement: `coding-loop/FR-12423` - a stopped loop's parked run holds no task and no change

A run that `stop` or `pause --change` parked SHALL hold neither its task nor its change: the watch and a new run SHALL take the task again once no hold stands on the change and its claim is free, whether the change is approved or in progress. The run and its ask SHALL stay in `status` until a later run supersedes them.

#### Scenario: a lifted hold starts an approved change {#coding-loop/FR-12423/S1}
- **GIVEN** a loop on an approved change stopped with `--hold` and `--release`
- **WHEN** `resume --change` runs and the watch ticks
- **THEN** the watch starts the change from the stopped loop's branch

#### Scenario: a lifted hold starts a change in progress {#coding-loop/FR-12423/S2}
- **GIVEN** the same on a change in progress
- **WHEN** `resume --change` runs and the watch ticks
- **THEN** the watch starts the change
