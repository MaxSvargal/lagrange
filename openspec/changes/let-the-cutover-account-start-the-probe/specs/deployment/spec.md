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
