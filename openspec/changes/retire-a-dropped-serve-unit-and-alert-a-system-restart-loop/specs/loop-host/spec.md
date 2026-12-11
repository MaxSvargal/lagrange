## ADDED Requirements

### Requirement: `deployment/FR-2628` - a row that no longer serves loses its unit

On every converge, one with no serving row included, the loop host role SHALL
stop, disable, clear the failed state of and remove each `NAME-serve.service`
in the unit directory whose first line starts with `# Written by the loop_host
role` and whose NAME is no current serving row, and SHALL reload the daemon
once after the last one. A serve unit file without that header SHALL stay and
the converge SHALL name it. The row's account, database, release directory
and secrets SHALL stay.

#### Scenario: a dropped row's unit is retired {#deployment/FR-2628/S1}
- **GIVEN** a unit directory holding `lagrange-console-serve.service` with the
  role's header, no longer a serving row, and `mine-serve.service` without it
- **WHEN** `lagrange-serve-units DIR` runs with no kept rows, as the role runs
  it outside the serving rows' condition
- **THEN** systemctl gets `disable --now`, then `reset-failed` for the first
  unit and one `daemon-reload`, the first file is gone, the second stays, and
  the output holds `retired` for the first and `kept-foreign` for the second

#### Scenario: a current row's unit is not touched {#deployment/FR-2628/S2}
- **GIVEN** `shop-serve.service` with the role's header and `shop` a serving row
- **WHEN** `lagrange-serve-units DIR shop` runs
- **THEN** the file stays, systemctl is not called and the output is empty

### Requirement: `deployment/FR-2629` - a system unit in a restart loop is an alert

The health collector SHALL write `restarts-system.txt`, one line `UNIT COUNT
LINE` for each system unit named `lagrange-*.service` or `*-serve.service`
that systemd scheduled a restart of in the last 15 min, LINE its last journal
line naming an error or an exit status. The health pass SHALL raise such a
unit past the restart limit of `coding-loop/FR-1962` with an act that names
`journalctl -u UNIT`, without `--user`.

#### Scenario: the collector writes a restarting system unit {#deployment/FR-2629/S1}
- **GIVEN** a system whose `lagrange-console-serve.service` is
  `activating (auto-restart)` with four restarts in 15 min, each after
  `status=203/EXEC`
- **WHEN** the collector runs
- **THEN** `restarts-system.txt` reads
  `lagrange-console-serve.service 4` and the `status=203/EXEC` line

#### Scenario: the pass raises it with the system journal {#deployment/FR-2629/S2}
- **GIVEN** `restarts-system.txt` naming a unit with 4 restarts
- **WHEN** the health pass runs
- **THEN** the finding `restarts:system:UNIT` names the count and the exit
  status, and its act names `journalctl -u UNIT` without `--user`
