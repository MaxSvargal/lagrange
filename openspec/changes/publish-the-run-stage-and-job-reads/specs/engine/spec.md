## ADDED Requirements

### Requirement: `engine/FR-609` — a run's stages, queued ones included, are a public read

`Lagrange.Engine.Runs.stages/2` SHALL return every stage of a run the scope's tenant owns, oldest first. A stage whose `StageWorker` job waits SHALL be included as `:queued`. A begun stage SHALL be `:running` until it has `finished_at`, then `:finished`. Each view SHALL give the role, pass, attempt, state, outcome, `inserted_at`, `started_at` and `finished_at`. A run of another tenant SHALL read as `{:error, :not_found}`.

#### Scenario: a queued stage after a finished one {#engine/FR-609/S1}
- **GIVEN** a run whose `capturer` stage finished and whose `analyst` stage is an available `StageWorker` job
- **WHEN** `Runs.stages(run_id, scope: scope)` runs
- **THEN** it returns the `capturer` view as `:finished` with both times, then the `analyst` view as `:queued` with no `started_at`

#### Scenario: another tenant's run {#engine/FR-609/S2}
- **GIVEN** a run of tenant A
- **WHEN** `Runs.stages(run_id, scope: scope)` runs with tenant B's scope
- **THEN** it returns `{:error, :not_found}`

### Requirement: `engine/FR-610` — a product cancels a run's queued stages

`Lagrange.Engine.Runs.cancel_queued_stages/2` SHALL cancel a run's `StageWorker` jobs in `available` or `scheduled` state, and SHALL return `{:ok, count}`. It SHALL leave an executing stage and every other worker's jobs alone. A run of another tenant SHALL read as `{:error, :not_found}`, with nothing cancelled.

#### Scenario: queued stages cancelled, the running one kept {#engine/FR-610/S1}
- **GIVEN** a run with one executing and two available `StageWorker` jobs, and one available job of another worker carrying the same `run_id`
- **WHEN** `Runs.cancel_queued_stages(run_id, scope: scope)` runs
- **THEN** it returns `{:ok, 2}`, and the executing job and the other worker's job keep their states
