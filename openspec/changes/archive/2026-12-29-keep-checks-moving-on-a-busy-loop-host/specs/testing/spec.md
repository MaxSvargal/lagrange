## ADDED Requirements

### Requirement: `testing/FR-2076` - the lane pool's load hold ends after a bound

While at least one lane runs, the lane pool SHALL hold a further lane for the
seat's load (`testing/FR-1420`) for at most `load_hold` milliseconds (default
300 000), counted from the first admission the load held. Past that, the load
SHALL NOT hold the next admission, the pool's other limits still apply, and
the run SHALL print `lanes: REASON held a lane S s; starting it`. Each such
admission, and each reading under the ceiling, SHALL restart the count.

#### Scenario: a lane held past the bound starts, the next waits again {#testing/FR-2076/S1}
- **GIVEN** a pool of four lanes, a five-minute load of 25 over a ceiling of 24, a `load_hold` of 300 000 ms and one lane running
- **WHEN** a second and a third lane ask, and the clock passes 300 000 ms after the first held admission
- **THEN** the second lane starts, the third waits until another 300 000 ms pass

#### Scenario: a fall under the ceiling restarts the count {#testing/FR-2076/S2}
- **GIVEN** the pool of S1 holding a second lane for 200 000 ms
- **WHEN** the load reads under the ceiling and the second lane starts, then the load rises again and a third lane asks
- **THEN** the third lane waits a full 300 000 ms
