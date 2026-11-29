## ADDED Requirements

### Requirement: `testing/FR-1433` - one read-only check says whether new work may start on this machine

`mix gatehouse.heavy room --running N` SHALL read the seat's five-minute
load and its ceiling (`testing/FR-1348`) and compare them through
`Gatehouse.HeavyRun.Seat.over/2`. Under the ceiling, or with `N` equal to
0, it SHALL print `room: load L under ceiling C` (or `room: nothing
running`) and exit 0. At or over the ceiling with `N` above 0 it SHALL print
`held: load L over ceiling C (one minute O)` and exit 75. `--json` SHALL
print one object with `room`, `five`, `one`, `ceiling`, `cpus` and
`running`. It SHALL take no seat, slot or lock, join no queue and write no
file. A missing `--running` SHALL count as 1. An unreadable load SHALL
answer `room` and name the failed reading.

#### Scenario: an over-loaded Mac holds a fourth agent {#testing/FR-1433/S1}
- **GIVEN** `GATEHOUSE_SEAT_CPUS=14`, the load override at 28 and no `heavy:` section
- **WHEN** `mix gatehouse.heavy room --running 3` runs
- **THEN** it prints `held: load 28 over ceiling 21` with the one-minute figure and exits 75, and the queue directory and seat files are unchanged

#### Scenario: under the ceiling there is room {#testing/FR-1433/S2}
- **GIVEN** the setup of S1 with the load override at 12
- **WHEN** `mix gatehouse.heavy room --running 3 --json` runs
- **THEN** it exits 0 and prints `{"room": true, "five": 12, "ceiling": 21, "cpus": 14, "running": 3, ...}`

#### Scenario: nothing running always has room {#testing/FR-1433/S3}
- **GIVEN** the setup of S1 with the load override at 60
- **WHEN** `mix gatehouse.heavy room --running 0` runs
- **THEN** it prints `room: nothing running` and exits 0
