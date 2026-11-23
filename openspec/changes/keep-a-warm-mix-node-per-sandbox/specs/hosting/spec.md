## ADDED Requirements

### Requirement: `sandbox/FR-341` - read-only mix steps of one sandbox run on a warm node

A read-only mix step of a sandbox SHALL run on a node kept warm for that sandbox and build directory, started by the first such step of a turn and stopped when the sandbox stops, reachable only with a secret held for that sandbox. A step whose task is `test`, `compile`, `ash.codegen` or not on the read-only list SHALL run cold. A warm step SHALL give the output and exit status a cold run gives, and when the node misses its health check or its code changed since it started, the step SHALL run cold.

#### Scenario: a second read-only step reuses the node {#sandbox/FR-341/S1}

- **WHEN** two read-only mix steps run in one sandbox's turn
- **THEN** the second runs on the node the first started, with the output and exit status of a cold run

#### Scenario: steps that change the node's code stay cold {#sandbox/FR-341/S2}

- **WHEN** a `test`, `compile` or `ash.codegen` step runs while a warm node is up
- **THEN** it runs in a fresh VM

#### Scenario: a broken node falls back to cold {#sandbox/FR-341/S3}

- **WHEN** the warm node does not answer its health check, or a source file changed since it started
- **THEN** the node is stopped and the step runs cold with the same output and status
