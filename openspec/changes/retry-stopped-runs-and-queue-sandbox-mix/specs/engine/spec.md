## ADDED Requirements

### Requirement: `engine/FR-606` — a stopped run can be retried from the stage it stopped in

A product SHALL be able to retry a run that stopped. The retry SHALL be a successor run in the same thread, started at the stage the run stopped in with that stage's input, holding a finished copy of every stage the run finished with their artifacts, and the run's own artifacts; the product's rows SHALL be linked through its lifecycle's `on_fork/3`. The stopped run SHALL keep its record. Only a `:failed` run that is still its thread's latest SHALL be retried, so two presses retry it once.

#### Scenario: a stopped run continues from its stopped stage with what it finished {#engine/FR-606/S1}

- **GIVEN** a run that finished its first stage with a plan, an output and a run artifact, then stopped in its second stage with `:continuations_exhausted`
- **WHEN** the run is retried
- **THEN** a running successor in the same thread is at the second stage, holds a reused copy of the first stage with its plan and output, and the run artifact
- **AND** only the second stage is enqueued, with its original input, and the stopped run is still `:failed`

#### Scenario: a run that did not stop, or was already retried, is refused {#engine/FR-606/S2}

- **WHEN** a running run is retried, or a stopped run is retried a second time
- **THEN** the retry is refused as `{:not_stopped, :running}` or `:thread_moved_on`, and no run is added
