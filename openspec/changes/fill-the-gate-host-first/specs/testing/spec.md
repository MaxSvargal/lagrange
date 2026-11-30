## ADDED Requirements

### Requirement: `testing/FR-1616` - every check fills the gate host first and overflows here

Whenever a remote seat exists and `GATEHOUSE_LOCAL_ONLY` is not 1, `Gatehouse.HeavyRun.Route.decide/4` SHALL choose a remote seat with room, one whose load is under its ceiling or unknown and, for a heavy kind, that holds fewer runs than its heavy seats, the one with the most free cores first, whatever the duration estimates; only when no remote seat has room or answers SHALL it choose local, the route line ending `-> local (overflow: no seat has room)`. A seat that refuses a run at start SHALL send it here as an overflow. A run whose connection drops after the seat started it SHALL be sent to that seat once more, and run here after a second loss. `mix precommit`, with no arguments or only `--json`, SHALL go to the gate host before it takes a local slot, and the commit hook's gate worker SHALL run `mix precommit --json`. The heavy queue and the host prepush SHALL take the same decision. The edit hook SHALL run no test per edit.

#### Scenario: a seat with room wins although the local estimate is faster {#testing/FR-1616/S1}
- **GIVEN** a local seat that finishes a `prepush` in 100 s and a remote seat `dev1` under its ceiling that finishes it in 9000 s
- **WHEN** the route decides
- **THEN** it chooses `dev1`, and the line shows `local mac 100 s` and ends `-> dev1`

#### Scenario: every seat full overflows here {#testing/FR-1616/S2}
- **GIVEN** a seat over its ceiling and a seat whose one heavy seat is held, then a seat that does not answer
- **WHEN** the route decides a `prepush`, and a `mix precommit` against the held seat
- **THEN** the `prepush` stays local with the line ending `(overflow: no seat has room)` both times, and the `mix precommit` goes to the held seat

#### Scenario: a lost host is asked once more, then the run overflows here {#testing/FR-1616/S3}
- **GIVEN** a lane's `mix precommit` with a free local slot and a gate host that starts the run and exits 255 each time
- **WHEN** the precommit runs
- **THEN** the host is called twice, the line `lost the connection twice; overflow; mix gatehouse.run precommit takes a local slot` is printed, and the run passes here
