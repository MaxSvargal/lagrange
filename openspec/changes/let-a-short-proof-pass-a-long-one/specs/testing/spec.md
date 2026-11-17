## ADDED Requirements

### Requirement: `testing/FR-1314` - a heavy run is predicted from its product's last runs

A heavy run's predicted wall time SHALL be the median of the admitted-to-end seconds of the last 5 runs of the same product and command on this host that ended with exit 0 or 1, and a run with fewer than 3 such runs SHALL have no prediction. A waiting run SHALL print its prediction, or `no prediction`, beside the labels of the runs it waits for.

#### Scenario: a product with a short history {#testing/FR-1314/S1}
- **GIVEN** 5 ended `prepush` runs of one product of 98, 105, 113, 120 and 400 s, and a later one of exit 124 at 3,600 s
- **WHEN** a sixth `prepush` run of that product reads its prediction
- **THEN** it is 113 s

#### Scenario: too little history {#testing/FR-1314/S2}
- **GIVEN** 2 ended `prepush` runs of a product
- **WHEN** a third waits for a seat
- **THEN** its waiting line reads `no prediction`

### Requirement: `testing/FR-1315` - a run predicted short takes a short seat instead of waiting behind long ones

When `GATEHOUSE_HOST_SHORT_RUNS` is a positive integer, a heavy run whose prediction is under `GATEHOUSE_SHORT_RUN_SECONDS` (600 when unset) and which, after its own turn, finds every host seat of `testing/FR-1231` busy SHALL take one of that many short seats, held and freed as a host seat is, and SHALL start its first step. A run with no prediction, or one at or above the threshold, SHALL never take a short seat. A run on a short seat that passes 3 times the threshold SHALL go on to its end, and its log SHALL name the overrun. When the variable is unset, no short seat SHALL exist.

#### Scenario: a short run passes two long ones {#testing/FR-1315/S1}
- **GIVEN** `GATEHOUSE_HOST_HEAVY_RUNS=2`, `GATEHOUSE_HOST_SHORT_RUNS=1`, two long runs of product A holding both host seats, and a run of product B predicted at 113 s
- **WHEN** B's run starts
- **THEN** it takes the short seat and starts its first step within 5 s, and both A runs go on

#### Scenario: a long run does not take the short seat {#testing/FR-1315/S2}
- **GIVEN** the host of S1 with a free short seat, and a third run of A predicted at 6,000 s
- **WHEN** it starts
- **THEN** it waits for a host seat and the short seat stays free

#### Scenario: no prediction is not short {#testing/FR-1315/S3}
- **GIVEN** the host of S1 and a run of product C with no prediction
- **WHEN** it starts
- **THEN** it waits for a host seat

#### Scenario: a short run that overruns {#testing/FR-1315/S4}
- **GIVEN** a run on the short seat with a threshold of 600 s
- **WHEN** it is still running at 1,800 s
- **THEN** it is not ended, and its log names the overrun of the 600 s threshold

#### Scenario: no short seats declared {#testing/FR-1315/S5}
- **GIVEN** `GATEHOUSE_HOST_HEAVY_RUNS=2`, no `GATEHOUSE_HOST_SHORT_RUNS`, both host seats held, and a run predicted at 113 s
- **WHEN** it starts
- **THEN** it waits for a host seat, as under `testing/FR-1231`
