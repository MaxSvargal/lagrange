## ADDED Requirements

### Requirement: `platform/FR-076` — the starter is exercised end to end

The gate SHALL generate the starter product, install one extension with its
installer, pass the doctor, boot the release, run one pipeline to a settled
state, and syntax-check the host playbook it generates. A failure SHALL
name the stage that failed.

#### Scenario: the starter runs a pipeline after an install {#platform/FR-076/S1}
- **WHEN** the starter is generated and storage is installed into it
- **THEN** the doctor passes, the release boots and `summarize` settles

#### Scenario: the starter's playbook passes the syntax check {#platform/FR-076/S2}
- **WHEN** `mix lagrange.host.playbook` writes the starter's playbook
- **THEN** `mix host.converge --dry-run -- --syntax-check` passes over it
