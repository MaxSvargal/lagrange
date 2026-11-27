## ADDED Requirements

### Requirement: `testing/FR-1526` - every ticket of a queue admits on the same seats

A heavy-run queue's runner SHALL admit its ticket on the seats the queue records (`seats.json` beside the tickets: the first port and the count), not on `GATEHOUSE_HEAVY_RUNS` and `GATEHOUSE_HEAVY_PORT` of its own environment. A runner whose environment names a count SHALL write it there under the queue lock; a runner whose environment names none SHALL read it; with no record the count stays 1 as today. The head of the queue SHALL take any free seat of that count. Its `waiting` text (`testing/FR-1414`) SHALL end `, N of M seats held`.

#### Scenario: a head started without the count takes the free seat {#testing/FR-1526/S1}
- **GIVEN** a queue whose record says 2 seats, seat 47047 held outside the queue, and a head ticket whose runner's environment has no `GATEHOUSE_HEAVY_RUNS`
- **WHEN** the runner makes a pass under the ceiling
- **THEN** the ticket runs on seat 47045, and the tickets behind it wait for it, not for 47047

#### Scenario: no record keeps one seat {#testing/FR-1526/S2}
- **GIVEN** a queue with no seat record and runners with no `GATEHOUSE_HEAVY_RUNS`
- **WHEN** seat 47047 is held
- **THEN** the head waits, and its `waiting` text ends `1 of 1 seats held`
