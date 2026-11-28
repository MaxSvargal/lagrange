## ADDED Requirements

### Requirement: `deployment/FR-1525` - the host tiers pass on the loop host

The host tiers of `packages/lagrange_host` SHALL pass on the loop host as on
the workstation: a scenario container SHALL hold every file and package its
converge, check mode and verify read, so no failure depends on whether the
host's Docker is rootless.

#### Scenario: the loop_host scenario converges on the loop host {#deployment/FR-1525/S1}
- **GIVEN** the loop host's rootless Docker and a checkout of main
- **WHEN** `molecule test -s loop_host` runs from `packages/lagrange_host/test/host_loop_molecule_test.exs`
- **THEN** every step passes, with no missing `authorized_keys` of an account

#### Scenario: the pg upgrade scenario provisions without pin errors {#deployment/FR-1525/S2}
- **GIVEN** the loop host's rootless Docker and a checkout of main
- **WHEN** `packages/lagrange_host/test/pg_upgrade_scenario_test.exs` provisions its demo host in check mode
- **THEN** `provision_pin_errors` is `0`
