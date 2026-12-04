## ADDED Requirements

### Requirement: `coding-loop/FR-1503` - a refused remote gate does not fall back to a busier host

After a remote seat refuses a gate run of `coding-loop/FR-723` or `coding-loop/FR-729` (exit 75, no seat line), the check SHALL compare the five-minute load per core of the local seat and of the refusing seat, each as the `load` of its report over its `cpus`. When the local figure is above the seat's, the check SHALL NOT run the gate locally. It SHALL read the seat's report every 60 seconds and run the remote command again once the seat is under its ceiling, and SHALL run the gate locally when `route_wait` seconds (host profile, default 900, 0 for none) have passed, with the wait and both figures in the log. When the local figure is at or under the seat's, or the remote run was lost after it started (exit 255), the gate SHALL run locally at once as before. A refusal is a remote command that exits with the seat's status after a `gatehouse.remote: SEAT refused the run` line; `mix gatehouse.remote` SHALL exit with the status the seat refused with, not 1. A remote command that ends with neither a seat line nor that refusal line failed on this host before it reached the seat: the log SHALL say `route: SEAT not sent: mix gatehouse.remote failed here (exit N); running here`, never `refused`, and the gate SHALL run locally at once.

#### Scenario: a refused gate waits for the lighter host {#coding-loop/FR-1503/S1}
- **GIVEN** a local seat at load 100 on 16 cores (6.25 per core) and a remote seat `check-178` at load 18 on 32 cores (0.56 per core) that refuses once with exit 75 and no seat line
- **WHEN** the run's check runs `precommit` and the seat's second report is under its ceiling
- **THEN** the local gate did not run, the remote command ran twice, and the log names 6.25 and 0.56 per core

#### Scenario: a lighter local host takes the gate at once {#coding-loop/FR-1503/S2}
- **GIVEN** a local seat at load 8 on 16 cores and a remote seat at load 40 on 32 cores that refuses with exit 75
- **WHEN** the run's check runs `precommit`
- **THEN** the local gate runs with no wait, as in `coding-loop/FR-723/S3`

#### Scenario: the wait is bounded {#coding-loop/FR-1503/S3}
- **GIVEN** the hosts of S1 and a remote seat that refuses every time, with `route_wait` 120
- **WHEN** the run's check runs `precommit`
- **THEN** the gate runs locally after 120 seconds, and the log says the wait ended at the bound

#### Scenario: a lost connection never waits {#coding-loop/FR-1503/S4}
- **GIVEN** the hosts of S1 and a remote command that exits 255 after the run started
- **WHEN** the run's check runs `precommit`
- **THEN** the gate runs locally at once, as in `coding-loop/FR-723`

#### Scenario: a busy seat's refusal keeps its exit status {#coding-loop/FR-1503/S5}
- **GIVEN** a remote seat whose lane gate refuses with exit 75 and the line `all 8 lane-gate seats of product are busy`
- **WHEN** `mix gatehouse.remote precommit --seat check-178` runs
- **THEN** it exits 75 and prints `gatehouse.remote: check-178 refused the run (exit 75: ...)`

#### Scenario: a failure before the send is not a refusal {#coding-loop/FR-1503/S6}
- **GIVEN** the hosts of S1 and a remote command that prints a compile error and exits 1 with no seat line and no refusal line
- **WHEN** the run's check runs `precommit`
- **THEN** the gate runs locally at once, and the log says `route: check-178 not sent: mix gatehouse.remote failed here (exit 1); running here` and not `refused`
