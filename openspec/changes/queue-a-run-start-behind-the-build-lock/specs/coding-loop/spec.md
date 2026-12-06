## ADDED Requirements

### Requirement: `coding-loop/FR-2035` - a run start queues behind a held build lock and returns

When the checkout's Mix build lock is held by another live process, `mix lagrange.loop run CHANGE` and `mix lagrange.loop resume TARGET` without `--wait` SHALL append one entry naming the command, its arguments and the time to the checkout's start queue under its git directory, print `queued: position N, build lock held by PID CMD`, make sure exactly one detached drainer runs for the checkout, and exit 0. The drainer SHALL start the entries in queue order, one at a time, each as its command would have started it once it holds the lock, record one `start_dequeued` event per entry naming its wait, and exit when the queue is empty. An entry for a change already queued or running SHALL be refused with a line naming the existing entry or run. With `--wait` the command SHALL block on the lock as before. `status` and `status --json` SHALL list each queued start with its position, its age and the lock holder.

#### Scenario: a start behind a compile {#coding-loop/FR-2035/S1}
- **GIVEN** a fixture checkout whose build lock is held by a live process
- **WHEN** `run CHANGE` runs
- **THEN** it exits 0 within 5 seconds, prints `queued: position 1` with the holder's pid and command, and the queue holds one entry for CHANGE

#### Scenario: the drainer starts entries in order {#coding-loop/FR-2035/S2}
- **GIVEN** two queued entries, `run A` then `resume B`, and a lock that is then released
- **WHEN** the drainer runs
- **THEN** A starts before B, one `start_dequeued` event is recorded per entry, the queue is empty and the drainer exits

#### Scenario: a duplicate start is refused {#coding-loop/FR-2035/S3}
- **GIVEN** a queued entry for CHANGE
- **WHEN** `run CHANGE` runs again while the lock is held
- **THEN** it adds no entry and prints a line naming the queued entry's position

#### Scenario: a free lock starts at once {#coding-loop/FR-2035/S4}
- **GIVEN** a fixture checkout whose build lock is free
- **WHEN** `run CHANGE` runs
- **THEN** the queue stays empty and the run starts as before
