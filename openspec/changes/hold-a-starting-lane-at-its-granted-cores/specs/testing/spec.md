## ADDED Requirements

### Requirement: `testing/FR-1492` - a starting lane holds its granted cores through its start overhead

A lane in the settle window SHALL count, for admission, the larger of the cores its processes used since it started and the cores its granted cases were computed from. A lane's settle window SHALL be the longest start overhead recorded for its directory, or the configured window before any is recorded.

#### Scenario: the first pass admits within the idle cores {#testing/FR-1492/S1}
- **GIVEN** 16 idle cores, a headroom of 2, memory to spare, and seven sized lanes waiting with no recorded start overhead
- **WHEN** the pool admits
- **THEN** the lanes it starts together hold no more cores than 16 less the headroom

#### Scenario: a quiet start keeps its cores until its overhead passes {#testing/FR-1492/S2}
- **GIVEN** a directory whose recorded start overhead is 90 s, and one of its lanes that has used 0.2 cores for 40 s
- **WHEN** a further lane waits
- **THEN** the starting lane still counts its granted cores
