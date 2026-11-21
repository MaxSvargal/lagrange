## ADDED Requirements

### Requirement: `deployment/FR-512` - a loop row's env reaches its prepush runs

When a repository row marked `prepush: true` carries `env`
(`deployment/FR-301`), the `loop_host` role SHALL name the row's env file in
that repository's prepush settings, and `lagrange-prepush` SHALL start the
prepush unit with every variable of that file. A variable the prepush
helper sets itself SHALL keep the helper's value, and the run's log SHALL
name each row variable dropped for that reason, without its value. A row
without `env` SHALL add nothing to the unit.

#### Scenario: the row's variables reach the prepush unit {#deployment/FR-512/S1}
- **GIVEN** a converged account whose `resher` row is marked `prepush: true` and carries `env` `RESHER_TEST_PG: container` and `MIX_TEST_PARTITION: _dev1`
- **WHEN** `lagrange-prepush BRANCH` starts a run
- **THEN** the unit is started with both variables and their values, and a run for a row without `env` is started with none of them

#### Scenario: the helper's own variables win over the row's {#deployment/FR-512/S2}
- **GIVEN** the same row whose `env` also sets `DOCKER_HOST` and a value holding a space and a quote
- **WHEN** `lagrange-prepush BRANCH` starts a run
- **THEN** the unit's `DOCKER_HOST` is the account's engine socket, the log names `DOCKER_HOST` as dropped without its value, and the quoted value reaches the unit unchanged
