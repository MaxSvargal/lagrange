## ADDED Requirements

### Requirement: `engine/FR-593` - a signal written before the run ended is acknowledged

A signal whose write committed while the run was live SHALL be answered `:ok`, even when the run ends before the call returns.

#### Scenario: the run ends after the write {#engine/FR-593/S1}
- **GIVEN** a waiting run, and a test seam that completes it after the signal's transaction commits and before the call returns
- **WHEN** a caller signals it
- **THEN** the call answers `:ok`, and the run holds the `:signal_received` event

### Requirement: `engine/FR-594` - a platform signal a run refuses is told

When the platform itself signals a run, as a child's ending signals its parent or a media job signals its run, and the run refuses, the refusal SHALL be logged with the sender, the run and the reason. A refusal because the run is over SHALL be logged at debug; any other refusal SHALL be logged as a warning and emitted as telemetry.

#### Scenario: a parent already over {#engine/FR-594/S1}
- **GIVEN** a child flow run whose parent has completed
- **WHEN** the child ends
- **THEN** a debug line names the parent run and `:run_finished`, and no refusal telemetry is emitted

#### Scenario: an unexpected refusal {#engine/FR-594/S2}
- **GIVEN** a media job whose run's signal answers an error other than `:run_finished`
- **WHEN** the job finishes
- **THEN** a warning names the sender, the run and the reason, and `[:lagrange, :engine, :signal, :refused]` is emitted once

### Requirement: `engine/FR-595` - a driven run's listeners run in the test that drove it

When a test drives a run to its end, the jobs its terminal signals queued for listeners SHALL run before the drive returns, and the drive's result SHALL name them. A drive told to skip them SHALL log that it did.

#### Scenario: a listener on run completion {#engine/FR-595/S1}
- **GIVEN** a product listener on `run_completed` delivered by `AshOban.Signals`
- **WHEN** a test drives a run to completion
- **THEN** the listener has run once for that run, and no job naming the run is left in any queue

#### Scenario: another test's effects stay {#engine/FR-595/S2}
- **GIVEN** an `:effects` job queued by another run
- **WHEN** a test drives its own run to completion
- **THEN** the other job is still queued
