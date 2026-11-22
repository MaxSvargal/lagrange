## ADDED Requirements

### Requirement: `testing/FR-1414` - a queued run waiting on a held seat names the holder

When the head of a heavy-run queue (`testing/FR-1239`) is under the load
ceiling (`testing/FR-1348`) and finds no free seat, its `waiting` text SHALL
name the holder of the first busy seat from that seat's record:
`seat P held by LABEL, pid N, ACCOUNT REPO, for M min`. A record it cannot
read SHALL give `seat P held, no record`. A load text SHALL appear only on a
pass where the load keeps the run back. A `waiting` text from an earlier pass
SHALL NOT stay once the cause has changed.

#### Scenario: the holder outside the queue is named {#testing/FR-1414/S1}
- **GIVEN** a load under the ceiling, and seat 47047 held through `Gatehouse.HeavyRun.hold/3` by another OS process labelled `mix prepush` in directory D
- **WHEN** a run is enqueued and its runner has made a pass
- **THEN** its `waiting` text reads `seat 47047 held by mix prepush, pid N` with that process's pid, the account, D's repo and its minutes held, and the text holds no `load`

#### Scenario: a stale load text is replaced {#testing/FR-1414/S2}
- **GIVEN** a queued head whose `waiting` text reads `load 24 over ceiling 24`, and seat 47047 held outside the queue
- **WHEN** the load falls to 12 and the runner makes a pass
- **THEN** the `waiting` text names the seat's holder

### Requirement: `testing/FR-1415` - status lists every held seat

`mix gatehouse.heavy status` SHALL list under `holders:` every held heavy
seat of the account and every held host seat (`testing/FR-1231`), whether or
not a ticket of the queue holds it. A seat a running ticket holds SHALL keep
the ticket's line. Any other held seat SHALL get the line `seat P  LABEL  pid
N  ACCOUNT REPO  M min` from its record, or `seat P  held, no record`. A seat
SHALL NOT be listed once its holder is gone, and listing SHALL take no seat
that a waiter could have taken.

#### Scenario: a holder outside the queue is listed {#testing/FR-1415/S1}
- **GIVEN** seat 47047 held through `hold/3` by another OS process, and an empty queue
- **WHEN** `mix gatehouse.heavy status` runs
- **THEN** `holders:` lists `seat 47047` with that process's label and pid, and not `none`

#### Scenario: a seat with no record is still listed {#testing/FR-1415/S2}
- **GIVEN** a process listening on the account's first seat port with no record beside it
- **WHEN** `mix gatehouse.heavy status` runs
- **THEN** `holders:` lists `seat P  held, no record`

### Requirement: `testing/FR-1416` - a heavy seat holder ends itself at a bound

A run that holds a heavy seat through `Gatehouse.HeavyRun.hold/3` SHALL end
itself when either of these is true:

- it has held the seat for `heavy_run: [hold_max_minutes: N]` in
  `.gatehouse.exs` of its root (180 when absent; 0 turns the bound off);
- it and every process it started printed nothing and used under 1% of one
  core for `hang_minutes` (`testing/FR-1356`).

To end, it SHALL stop every process it started as a cancel does
(`testing/FR-1354`), free its seat and exit 124. Its last line SHALL name
the bound and the time held. It SHALL append a `heavy_end` event with `end:
wall_time` or `end: hung` to its root's event file. No process other than
the holder SHALL end a holder.

#### Scenario: a holder past the wall time ends {#testing/FR-1416/S1}
- **GIVEN** `hold_max_minutes: 0.05`, `hang_minutes: 0`, and a held run whose command prints a line every 0.2 s for a minute
- **WHEN** 3 seconds pass
- **THEN** the run exits 124 with a line naming the bound, its command is gone, the seat is free, and a `heavy_end` event with `end: wall_time` is in the root's event file

#### Scenario: a silent idle holder ends {#testing/FR-1416/S2}
- **GIVEN** `hold_max_minutes: 0`, `hang_minutes: 0.05`, and a held run whose command blocks on a read
- **WHEN** 3 seconds pass
- **THEN** the run exits 124 with a line saying it printed nothing and used no CPU, and a waiter takes the seat

#### Scenario: a working holder within its bound is left alone {#testing/FR-1416/S3}
- **GIVEN** `hold_max_minutes: 1`, `hang_minutes: 0.05`, and a held run whose command prints a line every 0.2 s
- **WHEN** 3 seconds pass
- **THEN** the run still holds its seat

### Requirement: `testing/FR-1417` - a seat record names its account and repo

The record of a held heavy seat or host seat SHALL hold the holder's
`account` (its user name) and `repo` (the top level of the git work tree of
its directory, else the directory), beside its label, pid, directory and
start time. A waiter's line of `testing/FR-935/S2` SHALL show both. A reader
SHALL accept a record without them.

#### Scenario: the record and the waiter name the product {#testing/FR-1417/S1}
- **GIVEN** a holder started in a subdirectory of git work tree W
- **WHEN** a second run waits on its seat
- **THEN** the seat's record holds `account` and `repo` W, and the waiter's line names both

### Requirement: `testing/FR-1490` - every ticket of a queue admits on the same seats

A heavy-run queue's runner SHALL admit its ticket on the seats the queue records (`seats.json` beside the tickets: the first port and the count), not on `GATEHOUSE_HEAVY_RUNS` and `GATEHOUSE_HEAVY_PORT` of its own environment. A runner whose environment names a count SHALL write it there under the queue lock; a runner whose environment names none SHALL read it; with no record the count stays 1 as today. The head of the queue SHALL take any free seat of that count. Its `waiting` text (`testing/FR-1414`) SHALL end `, N of M seats held`.

#### Scenario: a head started without the count takes the free seat {#testing/FR-1490/S1}
- **GIVEN** a queue whose record says 2 seats, seat 47047 held outside the queue, and a head ticket whose runner's environment has no `GATEHOUSE_HEAVY_RUNS`
- **WHEN** the runner makes a pass under the ceiling
- **THEN** the ticket runs on seat 47045, and the tickets behind it wait for it, not for 47047

#### Scenario: no record keeps one seat {#testing/FR-1490/S2}
- **GIVEN** a queue with no seat record and runners with no `GATEHOUSE_HEAVY_RUNS`
- **WHEN** seat 47047 is held
- **THEN** the head waits, and its `waiting` text ends `1 of 1 seats held`

