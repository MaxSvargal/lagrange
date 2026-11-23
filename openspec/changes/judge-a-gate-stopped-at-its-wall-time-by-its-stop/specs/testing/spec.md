## ADDED Requirements

### Requirement: `testing/FR-1515` - a run stopped at its wall time enters the seat history

`Gatehouse.HeavyRun.Seat.duration/3` SHALL take, with the green rows of a kind, each row of that kind that exited 124 at the larger of its seconds and its wall, so a stop raises the median the route reads. A row with any other non-zero exit SHALL stay out.

#### Scenario: a stop raises the prediction {#testing/FR-1515/S1}
- **GIVEN** five green `precommit` rows of 219 s and then two rows that exited 124 at 3600 s
- **WHEN** the duration of `precommit` is read
- **THEN** it is the median of the last five samples, which holds both 3600 s rows

#### Scenario: a red row stays out {#testing/FR-1515/S2}
- **GIVEN** five green rows of 219 s and one row that exited 1 at 3000 s
- **WHEN** the duration is read
- **THEN** it is 219 s
