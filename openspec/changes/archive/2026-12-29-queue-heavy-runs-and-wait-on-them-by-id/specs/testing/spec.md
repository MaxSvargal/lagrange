## ADDED Requirements

### Requirement: `testing/FR-1239` - heavy runs queue first come, first served

`mix gatehouse.heavy enqueue [--after ID] -- CMD...` SHALL record the run,
print its id and return at once. The host SHALL admit queued runs to free
seats in the order they were enqueued, skipping only a run whose `--after`
run has not ended, and a run SHALL hold its seat until its command exits.
An `--after` naming an unknown id SHALL be refused at enqueue.

#### Scenario: order of admission {#testing/FR-1239/S1}
- **GIVEN** one seat, held, and runs A, B and C enqueued in that order
- **WHEN** the seat frees three times
- **THEN** A, B and C start in that order

#### Scenario: run after another {#testing/FR-1239/S2}
- **GIVEN** two seats, run P running, and run R enqueued with `--after P`, then run S
- **WHEN** the second seat is free
- **THEN** S starts, and R starts only after P ended

#### Scenario: an unknown predecessor {#testing/FR-1239/S3}
- **GIVEN** no run with id `zz`
- **WHEN** `enqueue --after zz -- mix prepush` runs
- **THEN** it exits non-zero naming `zz` and queues nothing

### Requirement: `testing/FR-1240` - a caller waits on a run by id

`mix gatehouse.heavy wait ID [--deadline MIN]` SHALL return when run ID ends,
with the run's exit code and the last 40 lines of its log, or exit 124 at
the deadline leaving the run queued or running. A run's `--timeout` SHALL
count from its admission, not from its enqueue. `mix gatehouse.heavy status`
SHALL list each holder with its command and run time, and each queued run in
admission order with its wait time and `--after` run.

#### Scenario: wait returns the exit code {#testing/FR-1240/S1}
- **GIVEN** run A that exits 3
- **WHEN** `wait A` runs before A starts
- **THEN** it returns when A ends, exits 3 and prints A's log tail

#### Scenario: the timeout starts at admission {#testing/FR-1240/S2}
- **GIVEN** run B with `--timeout 30` that waits 50 minutes in the queue and then runs 20
- **WHEN** it ends
- **THEN** it ended by its own exit, not by the timeout

#### Scenario: status shows the queue {#testing/FR-1240/S3}
- **GIVEN** one holder and two queued runs, the second with `--after` the first
- **WHEN** `status` runs
- **THEN** it lists the holder with its run time and both queued runs in order with their wait times and the `--after` id

### Requirement: `testing/FR-1241` - the queue outlives a reboot and a dead holder

Queued runs SHALL stay queued across a host reboot and be admitted in their
order after it. A run that was running at the reboot SHALL end with status
`lost`, and a waiter on it SHALL return exit 75. A seat whose holder process
died SHALL be free for the next run within five seconds.

#### Scenario: a reboot with a queue {#testing/FR-1241/S1}
- **GIVEN** run A running and runs B and C queued when the host reboots
- **WHEN** the host is up again
- **THEN** A is `lost`, B starts, then C, and `wait A` returns 75

#### Scenario: a killed holder {#testing/FR-1241/S2}
- **GIVEN** run A holding the only seat and run B queued
- **WHEN** A's process is killed with SIGKILL
- **THEN** B starts within five seconds and A's status is `lost`
