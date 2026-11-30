## ADDED Requirements

### Requirement: `coding-loop/FR-924` - a new loop turn is held on one load figure

The ceiling hold of `coding-loop/FR-618` SHALL compare, for a new loop
turn, the figure the bound of `coding-loop/FR-412` compares: the
five-minute load net of steal (`coding-loop/FR-523`) times the loop's own
share of busy CPU time when that share reads (`coding-loop/FR-859`), else
the machine load. The hold line SHALL name that figure, the machine load
and the ceiling. The orchestrator's spawn check (`coding-loop/FR-619`)
SHALL keep the seat's five-minute load.

#### Scenario: a busy host with a quiet loop starts a turn {#coding-loop/FR-924/S1}
- **GIVEN** 16 CPUs, a seat ceiling of 24, a five-minute load of 50, an own share of 0.1 and one running turn
- **WHEN** the loop ticks with a queued change and a free slot
- **THEN** the turn starts

#### Scenario: the loop's own load reaches the ceiling {#coding-loop/FR-924/S2}
- **GIVEN** a seat ceiling of 24, a five-minute load of 50 and an own share of 0.6
- **WHEN** the loop ticks
- **THEN** no turn starts and the hold says `waiting: load 30 (machine 50) over ceiling 24`

#### Scenario: no share reads {#coding-loop/FR-924/S3}
- **GIVEN** a seat ceiling of 24, a five-minute load of 30 and no own share
- **WHEN** the loop ticks
- **THEN** no turn starts and the hold names the machine load 30

#### Scenario: a spawn reads the machine {#coding-loop/FR-924/S4}
- **GIVEN** a seat ceiling of 24, a five-minute load of 50 and an own share of 0.1
- **WHEN** the orchestrator asks for room before a local spawn
- **THEN** it is told to wait, naming load 50 over ceiling 24
