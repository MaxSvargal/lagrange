## ADDED Requirements

### Requirement: `verification/FR-1342` - a draft's contract is the agent's to write

The `readonly` step and every plugin hook that refuses an agent's write
to a read-only path SHALL pass a write to a change's `contract.yaml`
when that change's `.openspec.yaml` reads `status: draft` in the working
tree and the compared commit holds the change as a draft or not at all;
the step compares with its base, a hook with `HEAD`. Every other write
to a change's `contract.yaml`, an archived change's included, SHALL be
judged as before.

#### Scenario: a new draft writes its contract {#verification/FR-1342/S1}
- **GIVEN** `readonly:` holding `openspec/changes/*/contract.yaml`, and an agent's diff that adds the change `x` at `status: draft` with its `contract.yaml`
- **WHEN** the `readonly` step runs
- **THEN** it finds nothing for `openspec/changes/x/contract.yaml`

#### Scenario: an approved change's contract {#verification/FR-1342/S2}
- **GIVEN** the same setting, a base that holds the change `x` at `status: approved`, and an agent's diff that changes its `contract.yaml`
- **WHEN** the `readonly` step runs
- **THEN** it blocks naming `openspec/changes/x/contract.yaml` and the glob

#### Scenario: a status moved back to draft {#verification/FR-1342/S3}
- **GIVEN** the base of S2, and an agent's diff that sets `x` to `status: draft` and changes its `contract.yaml`
- **WHEN** the `readonly` step runs
- **THEN** it blocks naming `openspec/changes/x/contract.yaml`

#### Scenario: a shell write to a draft's contract {#verification/FR-1342/S4}
- **GIVEN** the same setting and a checkout whose `HEAD` holds the change `x` at `status: draft` and the change `y` at `status: approved`
- **WHEN** an agent's Bash call writes `openspec/changes/<x>/contract.yaml` and another writes `openspec/changes/<y>/contract.yaml` by a redirection
- **THEN** the plugin's Bash guard passes the first and refuses the second

#### Scenario: an archived change's contract {#verification/FR-1342/S5}
- **GIVEN** `readonly:` holding `openspec/changes/**/contract.yaml`, and an agent's diff that changes `openspec/changes/archive/<x>/contract.yaml` whose `.openspec.yaml` reads `status: draft`
- **WHEN** the `readonly` step runs
- **THEN** it blocks naming `openspec/changes/archive/<x>/contract.yaml`
