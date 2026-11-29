## ADDED Requirements

### Requirement: `testing/FR-1614` - the gate admits test slices by free memory, connections and cores, and holds the port it gives docker

A gate SHALL admit a test slice only when the slices already running plus it stay within the least of the cores bound, the free memory (less a reserve) divided by the slice's measured peak, and the database's `max_connections` (less a margin) divided by the slice's pool. A gate that cannot admit any slice SHALL fail with an `environment: no slice fits` reason, not hang. The starter SHALL take the port of its throwaway database from a socket the gate holds until docker has bound it, and SHALL retry a bind failure with a new port up to 3 times.

#### Scenario: memory bounds the slices {#testing/FR-1614/S1}
- **GIVEN** a host with free memory for 3 slices at their measured peak, 20 cores and a database that holds 10 slices
- **WHEN** a gate with 8 slices starts
- **THEN** at most 3 slices run at once and the rest wait, and all 8 finish

#### Scenario: a taken port is not given to docker {#testing/FR-1614/S2}
- **GIVEN** a port taken by another socket when docker tries to bind it, then a free one
- **WHEN** the starter starts its database
- **THEN** it retries with a new port and succeeds, and each attempt is recorded

### Requirement: `testing/FR-1615` - a gate retries only the named environment classes, records the class and alerts when a class repeats

A gate SHALL classify a failed unit by its log as one of `oom_137`, `port_bind`, `pg_connections_53300`, `pg_deadlock_40P01` or `load_timeout`, or as none. It SHALL rerun a unit with a class once and any other unit never, SHALL append a row naming the class, step, slice, log line and attempt to its verdict stream for each rerun, and SHALL report a second failure of the same class as that environment class and not as the tree's finding. The health pass SHALL raise one alert item for a class recorded 3 or more times in a UTC day, naming the rows.

#### Scenario: a classed failure is retried once and recorded {#testing/FR-1615/S1}
- **GIVEN** a slice that fails once with exit 137 and then passes
- **WHEN** the gate runs
- **THEN** the gate is green, and one row names class `oom_137`, the step, the slice and attempt 1

#### Scenario: an unclassed failure is final {#testing/FR-1615/S2}
- **GIVEN** a slice that fails with an assertion
- **WHEN** the gate runs
- **THEN** the slice is not rerun by class and the gate is red on the assertion

#### Scenario: the third repeat in a day alerts {#testing/FR-1615/S3}
- **GIVEN** three rows of class `pg_deadlock_40P01` on one UTC day
- **WHEN** the health pass runs
- **THEN** one item `gate_env:pg_deadlock_40P01:DAY` exists naming the three rows, and with two rows none exists
