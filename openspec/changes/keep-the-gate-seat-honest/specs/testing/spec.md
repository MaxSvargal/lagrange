## MODIFIED Requirements

### Requirement: `testing/FR-935` — heavy runs on one machine take turns

A full run of the test lanes, a push gate, a Molecule scenario and a test's image build SHALL run
across every worktree on the machine no more than `GATEHOUSE_HEAVY_RUNS` at a time (default 1;
an unset value, a non-integer or a value below 1 is 1), the next waiting and printing who holds
the lock. Inside a run, its container scenarios and image builds SHALL take turns with each
other, so the Docker VM's peak is the largest of them and not their sum, while its lanes still
run side by side. The lock SHALL be held only by the process doing the work, and the kernel SHALL
free it the moment that process dies, with nothing left for anyone to kill or clean up. A light
run, `mix test`, `mix test.affected` without `--gate` and `mix precommit` among them, SHALL start
and finish while a heavy run holds the machine and SHALL NOT wait on one. A holder SHALL refresh
the record of its seat with the step it is in and the time of its last output, at least every
15 seconds. A waiter SHALL reprint the holder, with pid, directory, step and minutes of silence,
every minute, and once the silence passes `GATEHOUSE_HEAVY_SILENT_MINUTES` (default 20; an unset
value, a non-integer or a value below 1 is 20) SHALL say "holder silent" in that line. A waiter
SHALL NOT stop, signal or take the seat from a silent holder. A reader SHALL remove a record
whose pid is dead or whose port does not listen, and a record it cannot remove SHALL be named
by its port.

#### Scenario: a second test while one runs {#testing/FR-935/S1}
- **WHEN** a caller holds the lock and a second caller asks for it
- **THEN** the second waits until the first is out, and a first caller that raises still frees it

#### Scenario: a waiter says who it waits for {#testing/FR-935/S2}
- **WHEN** a heavy run asks for the lock another process holds
- **THEN** it prints the holder's label, pid and directory before the holder is out

#### Scenario: a killed holder frees the lock {#testing/FR-935/S3}
- **WHEN** a holder running a fake heavy command is killed with `SIGKILL` while that command lives on
- **THEN** a waiter takes the lock at once, and nothing killed the command or removed a file for it

#### Scenario: a run's children do not wait on the run {#testing/FR-935/S4}
- **WHEN** a child of a holder asks for a whole run, and two of its children each ask for a turn
- **THEN** the first runs at once, and the two turns run one after the other

#### Scenario: a child that outlived its holder queues {#testing/FR-935/S5}
- **WHEN** a holder is dead and a process it started asks for a turn while another run holds the lock
- **THEN** that process waits for the other run

#### Scenario: the heavy commands take it {#testing/FR-935/S6}
- **WHEN** `mix gatehouse.heavy`, `mix test.lanes`, `mix test.lanes --full` or `mix prepush` runs while another run holds the lock
- **THEN** each waits, a `--dry-run` or a lane set does not, and `mix gatehouse.heavy` exits with its command's status

#### Scenario: a Molecule scenario takes a turn and a stub does not {#testing/FR-935/S7}
- **WHEN** `LagrangeHost.Molecule.run/4` runs while another run holds the lock
- **THEN** with a fake `docker` on the path it calls nothing until the lock frees, and with a stub `:runner` it does not wait

#### Scenario: a light run waits on no heavy run {#testing/FR-935/S19}
- **WHEN** a heavy run holds the machine and a test suite starts, and a `mix precommit` runs
- **THEN** the suite starts at once and every step of the precommit runs, each without waiting

#### Scenario: the count of heavy runs is configurable {#testing/FR-935/S20}
- **WHEN** `GATEHOUSE_HEAVY_RUNS` is 2 and three heavy runs ask for the lock, and again with the variable unset, 0 or not an integer and two ask
- **THEN** the first two of the three run side by side, the third waits until one is out, a child of the second holder is inside its run, and with the variable unset, 0 or not an integer the second waits for the first

#### Scenario: the holder refreshes its record {#testing/FR-935/S21}
- **WHEN** a holder runs a fake step that prints, then a step that prints nothing for a while
- **THEN** its record names the current step and the time of its last output, and the time stops moving while the step is silent

#### Scenario: a waiter reprints the holder every minute {#testing/FR-935/S22}
- **WHEN** a waiter waits for a live holder with a clock that moves a minute at a time
- **THEN** it prints the holder's pid, directory, step and silent minutes once per minute, and the pid is the live holder's

#### Scenario: a silent holder is named and left alone {#testing/FR-935/S23}
- **WHEN** a holder prints nothing past `GATEHOUSE_HEAVY_SILENT_MINUTES`, and again with the variable unset
- **THEN** the waiter's line says "holder silent" at the set threshold, and at 20 minutes with the variable unset, and the holder is still running and still holds the seat

#### Scenario: a stale record is removed {#testing/FR-935/S24}
- **WHEN** a seat's record names a dead pid, and another names a live pid whose port does not listen
- **THEN** the next reader removes each record and a waiter takes the free seat at once

### Requirement: `testing/FR-1275` — a worktree has one gate run at a time

A gate run (`mix gatehouse.run`, `mix prepush`) SHALL take a marker for its worktree before it asks
for a seat. When a live run of the same gate and flags holds the marker, the new run SHALL join it,
wait for it and exit with its status, printing its pid and log path. When the live run is of
another gate or other flags, the new run SHALL refuse with that run's pid and exit with a status
that is not 0. A marker whose pid is dead SHALL be removed by the next run. A run SHALL NOT queue a
second copy of a run that is queued or running in its worktree.

#### Scenario: the same gate twice {#testing/FR-1275/S1}
- **WHEN** a precommit runs in a worktree and a second precommit with the same flags starts there
- **THEN** the second names the first's pid, waits for it and exits with its status, and no second seat request is made

#### Scenario: another gate in the same worktree {#testing/FR-1275/S2}
- **WHEN** a precommit runs in a worktree and a prepush starts there
- **THEN** the prepush refuses naming the precommit's pid and exits non-zero

#### Scenario: a dead run's marker {#testing/FR-1275/S3}
- **WHEN** a worktree's marker names a pid that is dead
- **THEN** the next run removes it and runs

#### Scenario: another worktree is not blocked {#testing/FR-1275/S4}
- **WHEN** a gate runs in one worktree and a gate of the same name starts in another
- **THEN** the second is not joined and not refused

### Requirement: `testing/FR-1276` — each gate run writes its log under its own path

A gate run SHALL write its log to `runs/<worktree-hash>/<run-id>.log` under the account's state
directory, SHALL print that path when it starts and when it ends, and SHALL NOT take the log name
from the caller. Two runs SHALL NOT write the same file.

#### Scenario: the path is printed {#testing/FR-1276/S1}
- **WHEN** a gate run starts and ends
- **THEN** it prints the same log path at both, and the file holds the run's output

#### Scenario: two runs, two files {#testing/FR-1276/S2}
- **WHEN** two runs in two worktrees, and then two runs in one worktree one after the other, write their logs
- **THEN** each log holds only its own run's output

#### Scenario: no caller-chosen name {#testing/FR-1276/S3}
- **WHEN** a caller sets a log name in the environment or in the arguments
- **THEN** the run ignores it for the log's path and still prints its own
