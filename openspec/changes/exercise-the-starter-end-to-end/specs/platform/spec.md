## ADDED Requirements

### Requirement: `platform/FR-076` — the starter is exercised end to end

The gate SHALL generate the starter product, install one extension with its
installer, pass the doctor, boot the release, run one pipeline to a settled
state, and rehearse the generated host playbook. A failure SHALL name the
stage that failed.

#### Scenario: the starter runs a pipeline after an install {#platform/FR-076/S1}
- **WHEN** the starter is generated and storage is installed into it
- **THEN** the doctor passes, the release boots and `summarize` settles

#### Scenario: the starter's playbook rehearses {#platform/FR-076/S2}
- **WHEN** `mix lagrange.host.playbook` writes the starter's playbook
- **THEN** `mix host.rehearse` passes over it
