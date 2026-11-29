## ADDED Requirements

### Requirement: `deployment/FR-562` - a lane-gate copier ends with its entry

The copier a lane-gate entry starts to send its run log to the client SHALL end, without writing, within one `LANE_GATE_POLL_S` after its entry is no longer alive or no longer its parent. When the log it follows no longer exists after the run's exit was written, it SHALL end once it has sent what it had read.

#### Scenario: an entry killed without its trap leaves no copier {#deployment/FR-562/S1}
- **GIVEN** an entry running a precommit on a seat with its copier sending the run log to the client
- **WHEN** the entry is killed with SIGKILL
- **THEN** within `LANE_GATE_POLL_S` plus one second no process of that entry remains and the client's standard output reaches end of file

#### Scenario: a joined copier ends after the run's log is moved {#deployment/FR-562/S2}
- **GIVEN** an entry attached to another entry's run on the same tree, and the attached entry killed with SIGKILL
- **WHEN** the run ends and its log is moved to the seat's last log
- **THEN** the attached entry's copier has ended and wrote nothing after its entry died

### Requirement: `deployment/FR-563` - a new lane-gate entry sweeps the leftovers of a killed one

Before it claims, a lane-gate entry SHALL end every process of its own account whose command is `lagrange-lane-gate` with the same repository, whose parent is pid 1 or the account's user manager, and whose session id is the pid of an `incoming-PID.bundle` of that repository whose process no longer lives. It SHALL remove those bundles and print one line per process it ended, naming the pid and the dead entry. It SHALL NOT signal a process whose entry lives.

#### Scenario: a leftover copier and bundle are swept {#deployment/FR-563/S1}
- **GIVEN** a stale `incoming-PID.bundle` of a dead entry and a reparented `lagrange-lane-gate` process in that session, beside a live entry of another session with its copier
- **WHEN** a new entry of the same repository starts
- **THEN** the leftover process is gone, the stale bundle is removed, one line names both, and the live entry and its copier still run
