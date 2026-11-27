## ADDED Requirements

### Requirement: `coding-loop/FR-809` - a refused, timed-out, connection-starved or seatless park reads as a host park

A park SHALL read as cause `host` when its recorded reason is a gate refused for load, a gate timeout while the host load per core is over `load_per_core`, database connection exhaustion, or no free seat, whether or not a load figure was recorded with it. A gate timeout while the load is at or under `load_per_core` SHALL stay an own park.

#### Scenario: a gate refused for load {#coding-loop/FR-809/S1}
- **GIVEN** a park whose reason is a gate refused for load and no recorded load figure
- **WHEN** the breaker reads its cause
- **THEN** the cause is `host` with class `refused_for_load` and the park is left out of the own share

#### Scenario: a gate timeout under overload {#coding-loop/FR-809/S2}
- **GIVEN** a park whose reason is a gate timeout, recorded while the load per core was over `load_per_core`
- **WHEN** the breaker reads its cause
- **THEN** the cause is `host` with class `gate_timeout_overload`

#### Scenario: a gate timeout on a calm host stays own {#coding-loop/FR-809/S3}
- **GIVEN** a park whose reason is a gate timeout, recorded while the load per core was under `load_per_core`
- **WHEN** the breaker reads its cause
- **THEN** the cause is `own` and the park counts in the share

#### Scenario: database connection exhaustion {#coding-loop/FR-809/S4}
- **GIVEN** a park whose reason is database connection exhaustion
- **WHEN** the breaker reads its cause
- **THEN** the cause is `host` with class `db_connections`

#### Scenario: no free seat {#coding-loop/FR-809/S5}
- **GIVEN** a park whose reason is that no seat was free
- **WHEN** the breaker reads its cause
- **THEN** the cause is `host` with class `no_seat`

### Requirement: `coding-loop/FR-1502` - the host item counts each fault class on its own

The host item of `coding-loop/FR-716` SHALL list each class of `coding-loop/FR-809` it holds with the number of parks of that class, and a new park of a listed class SHALL update that count on the same item.

#### Scenario: two classes on one host {#coding-loop/FR-1502/S1}
- **GIVEN** three parks of class `refused_for_load` and one of class `db_connections` on host `dev1`
- **WHEN** the steward opens the host item
- **THEN** one item keyed for `dev1` lists `refused_for_load` 3 and `db_connections` 1
