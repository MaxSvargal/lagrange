## ADDED Requirements

### Requirement: `coding-loop/FR-823` - the loop gate route estimates a rerun of a red tree by the unpassed files each seat holds

A seat's report SHALL carry `remaining`: for each of the last 20 trees whose
gate on that seat ended red, the recorded seconds of the test files with no
recorded pass (`mix gatehouse.affected --unpassed --seconds`), a file without a
duration counting the store's median. `Lagrange.Loop.Gate.Route.choose/3` SHALL
take the tree of the run and, for each seat whose report holds `remaining` for
it, take as the run's duration there that figure plus the seat's median
overhead; every other seat SHALL keep the duration of the gate kind. The
decision SHALL stay `Gatehouse.HeavyRun.Route.decide/4`, so the lowest expected
finish wins and `testing/FR-1347` and `testing/FR-1348` stand. The route line
SHALL name the tree and each seat's estimate.

#### Scenario: a seat holding the passes wins a rerun {#coding-loop/FR-823/S1}
- **GIVEN** two seats with equal load and a kind duration of 3900 s, the first reporting `remaining` of 120 s for tree T
- **WHEN** `Route.choose/3` decides a rerun of T
- **THEN** it picks the first seat and the line reads `rerun of T: seat A est` with the 120 s figure plus overhead

#### Scenario: a busy seat with the passes still loses to an idle one {#coding-loop/FR-823/S2}
- **GIVEN** the seats of S1, the first holding 4000 s of remaining work and the second idle with no entry for T
- **WHEN** `Route.choose/3` decides a rerun of T
- **THEN** it picks the second seat, whose expected finish of 3900 s is lower than the first's 4000 s plus 120 s

#### Scenario: a first run takes the kind's duration {#coding-loop/FR-823/S3}
- **GIVEN** the seats of S1 and a tree that no seat has gated
- **WHEN** `Route.choose/3` decides
- **THEN** every seat's estimate is the kind's duration and the decision is as before this requirement

#### Scenario: a red gate end writes the figure {#coding-loop/FR-823/S4}
- **GIVEN** a seat whose gate of tree T ended red with two files unpassed of recorded 40 s and 80 s
- **WHEN** the seat answers `heavy seat --json`
- **THEN** the report holds `remaining` with `T` at 120
