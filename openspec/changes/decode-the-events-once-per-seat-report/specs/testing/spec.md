## ADDED Requirements

### Requirement: `testing/FR-1509` - a seat report reads the events store at most once

When `Gatehouse.HeavyRun.Seat.report/2` builds a report, it SHALL read the
events store at most once, and only when at least one kind it reports has
fewer green rows in the seat history than a duration needs
(`testing/FR-1346`). Every duration that falls back to the events store in
that report SHALL take its samples from that one read. The durations, their
`source` and their `samples` SHALL be the same as a separate read per kind
would give.

#### Scenario: several sparse kinds share one read {#testing/FR-1509/S1}
- **GIVEN** a seat history with one green row each for `step:affected`, `step:tree_guards` and `mix precommit`, and an events store with five passed `precommit` gate runs and five `ok` gate steps of each step, read through a counting reader
- **WHEN** the seat builds its report
- **THEN** the reader was called once, and each of the three kinds has the duration, `source` `gate_run` and `samples` that a read for that kind alone gives

#### Scenario: a seat whose history is full does not read the store {#testing/FR-1509/S2}
- **GIVEN** a seat history with three green rows for every kind it holds, and the counting reader of S1
- **WHEN** the seat builds its report
- **THEN** the reader was not called, and every duration has `source` `history`
