## ADDED Requirements

### Requirement: `deployment/FR-308` - the cutover account may start each slot's sandbox probe

The cutover account's sudoers file SHALL grant `systemctl start <product>-probe@<slot>.service` for each release slot, because `release.sh` starts that unit through `sudo -n` before it switches slots.

#### Scenario: the probe of each slot is granted {#deployment/FR-308/S1}
- **GIVEN** the cutover sudoers file rendered for a product
- **WHEN** it is read
- **THEN** it grants `/usr/bin/systemctl start <product>-probe@a.service` and `/usr/bin/systemctl start <product>-probe@b.service`

### Requirement: `deployment/FR-309` - a check converge enables no drift unit it has not installed

Under `--check`, the `drift` role SHALL report a drift service, timer or path unit missing from `/etc/systemd/system` as changed, and SHALL skip enabling and starting a timer or path unit whose file is absent, because systemd cannot enable a unit it does not have and the check run installs nothing.

#### Scenario: a host without the drift units passes the check {#deployment/FR-309/S1}
- **GIVEN** a host whose systemd has no drift unit
- **WHEN** the drift role's units run under `--check`
- **THEN** the play exits 0, reports the path unit as changed, and never asks systemd to enable a unit it cannot find

### Requirement: `deployment/FR-333` - a product that lists its own tenants runs the host play and its tenant play

A product's inventory that lists `lagrange_tenants` and sets no `lagrange_host` SHALL select the host play and then the tenant play, as a product alone on a machine does. Only a host repo (`kind: :host`) listing `lagrange_tenants` SHALL select the host play alone, because it has no release to converge.

#### Scenario: a product listing itself as a tenant converges itself {#deployment/FR-333/S1}
- **GIVEN** a product declaration whose inventory lists itself in `lagrange_tenants`
- **WHEN** its plays are selected
- **THEN** they are the host play and then the tenant play, and a host repo listing tenants still selects the host play alone
