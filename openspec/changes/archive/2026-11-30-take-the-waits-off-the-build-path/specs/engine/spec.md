## ADDED Requirements

### Requirement: `engine/FR-607` — a flow step can start its child detached and join it at a later step

A flow step declared `detached: true` SHALL start its child run and let the parent go on without waiting. The step it names in `joins_at:` SHALL read the child's outcome when the parent reaches it and SHALL NOT wait. A child that has finished gives its outcome. A child still running SHALL be cancelled, and the join reads the last result the child recorded, or none. A signal the parent receives while the child runs, and that the step names in `forwards:`, SHALL be delivered to the child. A detached child's failure SHALL be recorded on the parent and SHALL NOT fail it. The parent's end SHALL cancel a detached child that is still running. A flow step without `detached:` SHALL behave as before.

#### Scenario: the parent goes on while the child runs {#engine/FR-607/S1}

- **WHEN** a step starts a detached child, and the parent's next stage opens a gate
- **THEN** the gate opens while the child is still running

#### Scenario: the join takes the last result of a running child {#engine/FR-607/S2}

- **WHEN** the parent reaches the join while the child is running and has recorded one result
- **THEN** the child is cancelled, and the join reads that result

#### Scenario: a named signal is forwarded {#engine/FR-607/S3}

- **WHEN** the step forwards `plan_revised` and the parent receives `plan_revised` while the child runs
- **THEN** the child receives `plan_revised` with the same payload

#### Scenario: a failed child does not fail the parent {#engine/FR-607/S4}

- **WHEN** a detached child fails
- **THEN** the parent records the child's failure, keeps running, and its join reads the failure
