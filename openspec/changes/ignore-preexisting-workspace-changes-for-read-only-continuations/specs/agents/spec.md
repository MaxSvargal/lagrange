## ADDED Requirements

### Requirement: `agents/FR-1951` - workspace changes only justify continuation for a writing role

The engine SHALL infer that a successful harness invocation ran out of room from workspace status only when the stage role may write that workspace. The engine SHALL continue to interpret explicit harness turn limits under the current continuation rules.

#### Scenario: a read-only role sees pre-existing changes {#agents/FR-1951/S1}

- **WHEN** a non-writing role returns a failed result with a successful harness status and the workspace is already dirty
- **THEN** the engine settles the stage on that actual result without spending a continuation or modifying the existing files

#### Scenario: a writer may continue its work {#agents/FR-1951/S2}

- **WHEN** a writing role finishes with a successful harness status and workspace changes under the existing out-of-room contract
- **THEN** the engine can continue according to the configured budget and probes

#### Scenario: the harness explicitly reports a turn limit {#agents/FR-1951/S3}

- **WHEN** a stage harness explicitly reports that it reached the maximum turns
- **THEN** the current continuation semantics remain available for that role
