## ADDED Requirements

### Requirement: `coding-loop/FR-031` — a stream that spends without converging is paused

Over the last `cost_window` (default 10) converged or parked tasks of a
stream, the loop SHALL pause the stream when the median tokens per
converged task exceeds `cost_ceiling`, or the share of parked tasks
exceeds `park_ceiling` (default 0.3). A change with no `stream:` SHALL be
a stream of its own. `cost_ceiling` SHALL have no default; unset, only the
parked share is read. The stream SHALL be held (`coding-loop/FR-011`)
naming the number and its ceiling, the watch SHALL start nothing in it,
and only a person's `resume --stream NAME` SHALL lift it.

#### Scenario: an expensive stream {#coding-loop/FR-031/S1}
- **GIVEN** `cost_ceiling: 400000` and a stream whose last ten converged tasks have a median of 520000 tokens
- **WHEN** the watch reads the base
- **THEN** the stream is held naming 520000 and 400000, and other streams still start

#### Scenario: a stream that parks {#coding-loop/FR-031/S2}
- **GIVEN** four of a stream's last ten tasks parked
- **WHEN** the watch reads the base
- **THEN** the stream is held naming 0.4 and 0.3

#### Scenario: no ceiling {#coding-loop/FR-031/S3}
- **GIVEN** no `cost_ceiling` and a change with no `stream:` whose last ten converged tasks used 900000 tokens each
- **WHEN** the watch reads the base
- **THEN** nothing is held
