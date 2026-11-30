## ADDED Requirements

### Requirement: `testing/FR-1582` - a test lane quiet on an idle seat is stopped with a stack dump

A test lane that has printed nothing for `gates: [lane_quiet_minutes:]` (10 when unset, no bound at 0) while at least half of its seat's cores are idle SHALL be stopped. Before it is stopped the seat SHALL write the current stack of each of the lane BEAM's non-idle processes to the lane's log, within 20 s. The lane's process group SHALL then be ended (TERM, then KILL 10 s on), its report SHALL end with `hung: lane NAME printed nothing for N minutes with K idle cores`, and the verdict SHALL name the fault `lane_hung`. The gate SHALL go on to its verdict without waiting for the seat wall.

#### Scenario: a silent lane on an idle seat is stopped {#testing/FR-1582/S1}
- **GIVEN** `lane_quiet_minutes` set to a few seconds, a lane that prints one line and then sleeps, and an idle seat
- **WHEN** the gate runs
- **THEN** the lane's log holds a stack listing, the report ends with the hung line naming the lane and the idle cores, the verdict names `lane_hung`, and no process of the lane's group is left

#### Scenario: a silent lane on a busy seat is not stopped {#testing/FR-1582/S2}
- **GIVEN** the setting of S1 and a seat with fewer than half its cores idle
- **WHEN** the gate runs
- **THEN** the lane runs to its end and no `lane_hung` is named

#### Scenario: a lane that prints is not stopped {#testing/FR-1582/S3}
- **GIVEN** the setting of S1 and a lane that prints a line each second for twice the bound
- **WHEN** the gate runs
- **THEN** the lane ends on its own and no `lane_hung` is named

#### Scenario: a dump that cannot be taken is said {#testing/FR-1582/S4}
- **GIVEN** the setting of S1 and a lane whose BEAM does not answer the dump request
- **WHEN** the gate runs
- **THEN** the log says the dump failed after 20 s, and the lane is stopped and named `lane_hung`
