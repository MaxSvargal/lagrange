## ADDED Requirements

### Requirement: `deployment/FR-315` — the host package rehearses the push deploy it ships

The host package SHALL ship a Molecule scenario that runs its own `deploy.sh` and `gateway-switch.sh` against a product's commit on a real machine, with every product path taken from the product's host config. A product SHALL be able to add a database fixture to the rehearsal without copying the scenario.

#### Scenario: a product without a scenario of its own {#deployment/FR-315/S1}
- **GIVEN** a product whose `ops/ansible/molecule` has no `push_deploy` directory
- **WHEN** `mix host.rehearse push_deploy` runs
- **THEN** the package's scenario builds and seals the product's release without starting it, under the product's own directory and build account, and the verify step checks the gateway refuses a failing probe and survives a second deploy

#### Scenario: a product's fixture {#deployment/FR-315/S2}
- **GIVEN** a product whose `ops/host.exs` names a rehearsal fixture and a release module
- **WHEN** the scenario's verify step runs
- **THEN** the fixture loads into a scratch platform database and setup migrates past it; with neither set, the step is reported as skipped
