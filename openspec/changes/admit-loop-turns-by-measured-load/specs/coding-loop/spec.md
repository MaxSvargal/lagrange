## ADDED Requirements

### Requirement: `coding-loop/FR-412` - a new turn waits while the machine's load is over a bound

Before it takes a turn slot, the loop SHALL read the one-minute load average.
While it exceeds `load_per_core` (default 2.0) times the number of cores, no
new turn SHALL start, and the loop's status SHALL say it is waiting and give
the load and the bound. Running turns SHALL NOT be stopped. When no turn runs,
a turn SHALL start whatever the load. A `nil` `load_per_core` SHALL turn the
check off.

#### Scenario: a turn waits for the load {#coding-loop/FR-412/S1}
- **GIVEN** 4 cores, load 9.5, a free slot, a queued change and one running turn
- **WHEN** the loop ticks
- **THEN** it starts no turn and status says `waiting: load 9.5 over 8`

#### Scenario: the turn starts when the load falls {#coding-loop/FR-412/S2}
- **GIVEN** the state of S1
- **WHEN** the load reads 3.0 on the next tick
- **THEN** the turn starts

#### Scenario: an idle loop is never starved {#coding-loop/FR-412/S3}
- **GIVEN** load 50 on 4 cores and no running turn
- **WHEN** the loop ticks
- **THEN** one turn starts

### Requirement: `coding-loop/FR-413` - a running proof lowers the bound for new turns

While a `prepush.slice` unit is active, the bound of `coding-loop/FR-412` SHALL
be half its value.

#### Scenario: a proof halves the bound {#coding-loop/FR-413/S1}
- **GIVEN** 4 cores, load 5.0, a running turn, a free slot and an active proof unit
- **WHEN** the loop ticks
- **THEN** no turn starts (bound 4), and with no proof unit one starts (bound 8)
