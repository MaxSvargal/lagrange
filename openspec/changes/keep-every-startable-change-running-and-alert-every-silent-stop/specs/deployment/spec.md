## ADDED Requirements

### Requirement: `deployment/FR-1686` - the health collector reads restarts, agent sessions and the check hosts' load

The loop host's collector (`deployment/FR-1616`) SHALL write, besides its failed units and timers, `restarts-ACCOUNT.txt` for each loop account (one line per `lagrange-loop-*` unit that restarted in the last 15 min: the unit, the count and its last error line), `agents-host.txt` (`agents N`, the `claude` processes in a loop or answer unit) and `checkload-HOST.txt` for the check host of `/etc/lagrange/mix.env` (`coding-loop/FR-1920`) (`load L CPUS`). It SHALL read that load through `lagrange-lane-gate REPO load` with the check-host key, and that verb SHALL print the host's one-minute load and its CPUs and take no seat.

#### Scenario: the collector writes restarts, agents and the check host's load {#deployment/FR-1686/S1}
- **GIVEN** a journal with four restarts of a loop unit and an error line, one `claude` process in a loop unit and one outside, and a check host whose gate answers `3.5 64`
- **WHEN** the collector runs for dev1
- **THEN** it writes the unit, 4 and the error line, `agents 1` and `load 3.5 64`, and the lane gate's `load` prints the load and the CPUs
