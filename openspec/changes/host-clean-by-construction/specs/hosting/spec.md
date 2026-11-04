## ADDED Requirements

### Requirement: `hosting/FR-001` — reconciliation destroys only sandboxes hosting provisioned

Reconciliation SHALL terminate or stop only a sandbox that hosting provisioned for a hosting record, and a sandbox any other platform part starts SHALL be invisible to it. The gate SHALL fail framework or product code that builds a sandbox outside hosting's provisioning without stating that it is unlisted.

#### Scenario: a browser sandbox {#hosting/FR-001/S1}
- **GIVEN** a browser capture sandbox running on the host
- **WHEN** both reconciliation passes run
- **THEN** it is still running and no operation record names it

#### Scenario: a real orphan {#hosting/FR-001/S2}
- **GIVEN** a sandbox hosting provisioned whose record no longer exists
- **WHEN** reconciliation runs
- **THEN** it is terminated and the termination is recorded

#### Scenario: two products on one host {#hosting/FR-001/S3}
- **GIVEN** two products on one host, each with its own sandboxes
- **WHEN** one product's reconciliation runs
- **THEN** the other product's sandboxes are still running

#### Scenario: a new sandbox builder {#hosting/FR-001/S4}
- **WHEN** code outside hosting's provisioning builds a sandbox without stating that it is unlisted
- **THEN** the gate fails naming the file and line
