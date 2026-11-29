## ADDED Requirements

### Requirement: `coding-loop/FR-618` - a new turn also waits while the seat's load is at its ceiling

Before a new turn takes a slot on a machine that runs turns already, the
loop SHALL compare the seat's five-minute load with the seat's ceiling
(`testing/FR-1348`) through `Gatehouse.HeavyRun.Seat.over/2`, as
`testing/FR-1409` requires of every comparison with that ceiling. While
`over/2` names a reason, no new turn SHALL start, whatever the bound of
`coding-loop/FR-412` says, and the loop's load hold SHALL say `waiting:
load L over ceiling C` with the five-minute figure and the ceiling. The
bound of `coding-loop/FR-412` SHALL still apply, with its halving under
`coding-loop/FR-413` and `coding-loop/FR-605`. Running turns SHALL NOT be
stopped, and when no turn runs on the machine a turn SHALL start whatever
the load. The loop SHALL NOT write the ceiling, the load per CPU, the
CPU count, `load_per_core` or any slot count. An unreadable load SHALL hold
nothing.

#### Scenario: a turn waits at the ceiling under the old bound {#coding-loop/FR-618/S1}
- **GIVEN** 16 CPUs, `load_per_core` 2.0, a seat ceiling of 24, a five-minute load of 30 and a one-minute load of 20, one running turn, a free slot and a queued change
- **WHEN** the loop ticks
- **THEN** it starts no turn, its hold says `waiting: load 30 over ceiling 24`, and the ceiling still reads 24

#### Scenario: the turn starts when the five-minute load falls {#coding-loop/FR-618/S2}
- **GIVEN** the state of S1
- **WHEN** the five-minute load reads 20 on a later tick
- **THEN** the turn starts and the hold is lifted

#### Scenario: an idle machine still starts one turn {#coding-loop/FR-618/S3}
- **GIVEN** a five-minute load of 50 under a ceiling of 24 and no running turn on the machine
- **WHEN** the loop ticks
- **THEN** one turn starts
