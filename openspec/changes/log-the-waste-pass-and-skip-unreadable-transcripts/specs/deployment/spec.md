## ADDED Requirements

### Requirement: `deployment/FR-1931` - the waste unit logs to a file the loop group reads

The loop_host role SHALL make `lagrange-waste.service` append its stdout and stderr to one log file in a directory of the loop group (mode 2770, `UMask=0027`), and SHALL give the health unit `LAGRANGE_UNIT_LOGS` naming that file, so the root collector writes the last non-empty line of the log of each failed system unit it is given a log for as `lasterr-system.txt` and no other unit's.

#### Scenario: the service logs to a file {#deployment/FR-1931/S1}
- **GIVEN** the role with a log directory and the loop group
- **WHEN** it plays `waste.yml`
- **THEN** the directory has mode 2770 and the service appends both streams to its `waste.log` under `UMask=0027`

#### Scenario: the collector names the last line {#deployment/FR-1931/S2}
- **GIVEN** a failed system unit with a log and a second pair whose unit did not fail
- **WHEN** the collector runs with `LAGRANGE_UNIT_LOGS`
- **THEN** `lasterr-system.txt` holds the failed unit and its last non-empty line only
