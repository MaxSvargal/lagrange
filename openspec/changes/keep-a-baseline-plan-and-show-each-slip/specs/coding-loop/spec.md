## ADDED Requirements

### Requirement: `coding-loop/FR-937` - the reporter sends each change's slip against its baseline with a cause

The state reporter SHALL add to each change's `forecast` its baseline and
its slip in days, the forecast end less the baseline end, and to
`forecast.repo/REPO` the baseline end and slip of each stream and of the
repository. A slip over `forecast: [slip_days:]`, 7 by default, SHALL carry
one cause: `scope` when the change's tasks grew by more than 10 % since
its baseline, else `dependency` when a dependency's forecast end moved
later than that dependency's baseline end by at least the slip, else
`rate`. Such a change SHALL have one open orchestrator item keyed
`slip:<change>` naming the slip and the cause, closed when the slip falls
to the threshold or under it, or the baseline moves.

#### Scenario: scope growth is the cause {#coding-loop/FR-937/S1}
- **GIVEN** change `a` with baseline end 2026-12-09 and 6 tasks, now 9 tasks and a forecast end of 2026-12-20
- **WHEN** the reporter writes its state
- **THEN** `a` reads slip 11 days with cause `scope` and an open item `slip:a`

#### Scenario: a late dependency is the cause {#coding-loop/FR-937/S2}
- **GIVEN** change `b` with unchanged tasks, slip 10 days, depending on `a` whose forecast end is 11 days after its baseline end
- **WHEN** the reporter writes its state
- **THEN** `b` reads cause `dependency` naming `a`

#### Scenario: the item closes when the plan holds again {#coding-loop/FR-937/S3}
- **GIVEN** an open item `slip:a` and a new forecast giving `a` a slip of 3 days
- **WHEN** the reporter writes its state
- **THEN** item `slip:a` is closed and `a` reads slip 3 days with no cause
