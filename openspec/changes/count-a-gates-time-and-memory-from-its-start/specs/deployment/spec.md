## ADDED Requirements

### Requirement: `deployment/FR-12258` - a waiting run promises no memory and no cost

`lagrange-lane-gate` SHALL count the cost and the expected peak memory of a
heavy gate with `--wait` only from the moment its heavy run is admitted.
While the run waits for the heavy queue, a lock, a server or another
process before that, no other claim SHALL be refused for its promised
memory or cost.

#### Scenario: a queued run promises no memory {#deployment/FR-12258/S1}
- **GIVEN** a gate with `--wait` whose heavy run is queued, and an expected peak that alone fills the free memory
- **WHEN** another gate claims a free seat
- **THEN** it is admitted, and the refusal for memory still due is not printed

#### Scenario: an admitted run counts {#deployment/FR-12258/S2}
- **GIVEN** the same gate after its log says `heavy run ID: running`
- **WHEN** another gate claims a free seat
- **THEN** it is refused for the memory still due to admitted runs

### Requirement: `deployment/FR-12259` - a run's time limit counts from its admission

The wall time of a gate SHALL count from its admission, never from the
moment it began to wait. A run ended at its wall SHALL say in its end line
how many seconds it waited and how many it worked.

#### Scenario: a cut run names its wait and its work {#deployment/FR-12259/S1}
- **GIVEN** a wall time of 3 seconds and a gate that queues for 5 seconds before its heavy run starts
- **WHEN** the run works past its wall
- **THEN** it is ended about 3 seconds after its start, not during the wait, and its end line names about 5 seconds waited and 3 worked
