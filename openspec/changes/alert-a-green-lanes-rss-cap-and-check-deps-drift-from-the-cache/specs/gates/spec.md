## MODIFIED Requirements

### Requirement: `testing/FR-904` — a runaway test VM is stopped and named

The lane runner SHALL sample the resident memory of each OS process it starts
and of that process's children, and SHALL kill one whose total passes a cap
(`GATEHOUSE_LANE_RSS_CAP`, default 4 GB). The lane SHALL fail with a message
naming the lane, its peak and the cap, unless the lane's test run had printed
its summary with 0 failures before the kill: then the lane SHALL pass and the
run SHALL record one alert naming the lane, its peak and the cap. The run
SHALL record each lane's peak for the budget.

#### Scenario: a lane over the cap fails naming it {#testing/FR-904/S1}
- **WHEN** a lane's process grows past a 100 MB cap
- **THEN** it is killed and the run fails naming the lane, its peak and the cap

#### Scenario: a green lane over the cap is an alert {#testing/FR-904/S2}
- **GIVEN** a lane whose test run prints `3 tests, 0 failures` and then grows past a 100 MB cap
- **WHEN** the runner kills it
- **THEN** the lane passes and the run records one alert naming the lane, its peak and the cap
