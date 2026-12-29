## ADDED Requirements

### Requirement: `testing/FR-9330` - one measured decision admits every start on a host

`Gatehouse.HeavyRun.Room.held/3` SHALL answer, for a start of kind `turn`,
`lane`, `gate` or `heavy`, nil or the reason it does not fit, in this order:
for a `gate` or `heavy` start CPU pressure `some avg60` at or over 20; idle vCPUs, the vCPUs times the
idle share of the `cpu` ticks between two readings with steal and IO wait
busy, under the kind's cores; for a `gate` or `heavy` start IO pressure
`full avg60` at or over 10, for a `lane` at or over 35 (`deployment/FR-9362`),
never for a `turn`, which writes no build; `MemAvailable` less the swap in
use and a 4096 MB reserve under the kind's MB. A reading that is missing SHALL hold nothing. `mix gatehouse.heavy room
--kind KIND` (default `turn`) and the heavy queue's local admission SHALL
ask it after the load ceiling.

#### Scenario: each pressed resource holds and names itself {#testing/FR-9330/S1}
- **GIVEN** a quiet reading, then CPU pressure 32.45, IO pressure 11.76, or 9000 MB available with 6400 MB of swap in use
- **WHEN** `held/3` is asked
- **THEN** the quiet reading answers nil and each other names its resource and bound for a `gate` start; IO pressure 44.03 holds no turn, and CPU pressure 27.02 holds none while a core is idle

#### Scenario: steal counts as busy {#testing/FR-9330/S2}
- **GIVEN** the two `/proc/stat` lines read on 178, 21.8% of the ticks stolen
- **WHEN** a heavy start asks on 32 vCPUs
- **THEN** it is held with `5.3 idle cores of 32`, and a turn on 64 vCPUs is not

#### Scenario: room holds on IO pressure under the load ceiling {#testing/FR-9330/S3}
- **GIVEN** a load under the ceiling and a `GATEHOUSE_PROC` whose IO pressure `full avg60` is 11.76
- **WHEN** `mix gatehouse.heavy room --kind gate` runs
- **THEN** it prints `held: io pressure 11.76 at or over 10.0 (full avg60)` and exits 75

### Requirement: `testing/FR-9331` - starts wait in one host-wide room ranked by value

A start that does not fit SHALL wait in the host's waiting room, never fail.
The room SHALL admit the best-ranked live waiter first, first come among
equals: class 0 a landing or a fix of a red main or a broken loop, 1 a
change another open change waits on, 2 product work by its roadmap
`priority`, 3 the rest. A deferred or held change SHALL take no place. A
waiter whose process is gone SHALL hold nothing. Running work SHALL never be
stopped or reniced.

#### Scenario: a better-ranked waiter goes first {#testing/FR-9331/S1}
- **GIVEN** a live class 1 waiter
- **WHEN** a class 2 start and a class 0 start ask
- **THEN** the class 2 start is held `behind` it and the class 0 start is not

#### Scenario: a waiter is let in once the better one left {#testing/FR-9331/S2}
- **GIVEN** a live class 0 waiter that leaves after one pause
- **WHEN** a class 2 lane waits on a quiet host
- **THEN** it is told it waits behind the class 0 waiter, then admitted, and its file is gone

### Requirement: `testing/FR-9332` - a new lane waits its turn in the room

`mix gatehouse.lane.new` SHALL wait in the room as a `lane` start, ranked by
its `--change`, before it creates the worktree and its first compile.

#### Scenario: a lane on a pressed host waits {#testing/FR-9332/S1}
- **GIVEN** the task's source
- **WHEN** it is read
- **THEN** `Gatehouse.HeavyRun.Room.wait("lane", ...)` runs before `LaneNew.create`
