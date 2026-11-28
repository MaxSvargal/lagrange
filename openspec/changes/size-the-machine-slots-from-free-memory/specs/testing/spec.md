## ADDED Requirements

### Requirement: `testing/FR-1602` - the machine's test lane slots fit its free memory

The machine's test lane slots of `testing/FR-901` SHALL be the smaller of the
schedulers and the free memory of the run's control group chain less the
reserve, over a lane's cost (its `unit:lane` memory baseline row, else the
fallback), and at least one. A run SHALL size them once, before its own lanes
start. `GATEHOUSE_MACHINE_SLOTS` SHALL pin the count, and a pinned count SHALL
not wait on memory. The ports past the lane
slots SHALL keep a span the schedulers or the pin set, so a smaller count
moves no other port. A slot taker of an unpinned count that reads
free memory under the reserve SHALL wait while another slot is held, and SHALL start when none is. The
queue's plan line SHALL name the bound that set its lane count.

#### Scenario: memory binds the slots before the schedulers {#testing/FR-1602/S1}
- **GIVEN** 64 schedulers, 43.7 GB free in the run's group chain, a 6.2 GB reserve and a 2 GB lane
- **WHEN** a run sizes the machine's slots and plans its queue
- **THEN** it gets 18 slots, and the plan line says "on 18 lanes (mem-bound: 43.7 GB free - 6.2 GB reserve / 2.0 GB per lane)"

#### Scenario: the env var pins the slots {#testing/FR-1602/S2}
- **GIVEN** `GATEHOUSE_MACHINE_SLOTS=44` and 4 GB free
- **WHEN** a run sizes the machine's slots and a lane asks for one while another is held
- **THEN** it gets 44 slots, pinned, and the lane starts at once

#### Scenario: a taker under the reserve waits {#testing/FR-1602/S3}
- **GIVEN** free memory 5 GB under a 6.2 GB reserve, one slot held and another free
- **WHEN** a lane asks for a slot
- **THEN** it waits, and starts once free memory is back above the reserve; with no slot held it starts at once

#### Scenario: a run sizes its slots once {#testing/FR-1602/S4}
- **GIVEN** a run that sized 18 slots at 43.7 GB free
- **WHEN** its own lanes bring free memory down to 20 GB
- **THEN** it still counts 18 slots
