## ADDED Requirements

### Requirement: `coding-loop/FR-605` - an aged heavy run lowers the bound for new turns

While a heavy run of the machine is aged (`testing/FR-1408`), read from what
the queue publishes, the bound of `coding-loop/FR-412` SHALL be half its
value, as `coding-loop/FR-413` halves it for a running proof, and halved
once when both hold. The loop's load hold SHALL name the aged run. Running
turns SHALL NOT be stopped, and a loop with no running turn SHALL still
start one (`coding-loop/FR-412/S3`). A published aged run older than 60 s
without a refresh SHALL be ignored.

#### Scenario: an aged run holds a new turn {#coding-loop/FR-605/S1}
- **GIVEN** 16 cores, `load_per_core` 2.0, load 20, one running turn, a free slot, a queued change, no proof and an aged heavy run
- **WHEN** the loop ticks
- **THEN** it starts no turn, and its hold names the aged run, the load 20 and the bound 16

#### Scenario: no aged run, the turn starts {#coding-loop/FR-605/S2}
- **GIVEN** the state of S1 with the aged run admitted
- **WHEN** the loop ticks
- **THEN** a turn starts under the bound 32

#### Scenario: a stale publication is ignored {#coding-loop/FR-605/S3}
- **GIVEN** the state of S1 with the aged run's publication last refreshed 90 s ago
- **WHEN** the loop ticks
- **THEN** a turn starts under the bound 32
