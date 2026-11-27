## ADDED Requirements

### Requirement: `engine/FR-623` — a run can be paused while its finished step is checked

A person's pause on a running run with no open stage SHALL park the run on
its newest stage when that stage finished `:ok` and has not handed off. The
pause SHALL end that stage's after-checks in flight, and the stage SHALL NOT
hand off while the run is paused. Resuming SHALL settle the stage again: its
after-checks run anew and the run goes where they route it. A run whose
newest stage has handed off, or failed, SHALL still refuse the pause.

#### Scenario: a pause during the after-checks parks the run on that step {#engine/FR-623/S1}

- **GIVEN** a running run whose stage finished `:ok` and whose after-check is running
- **WHEN** a person pauses the run
- **THEN** a `:paused` gate opens on that stage, the check is ended, and no hand-off is recorded

#### Scenario: resuming runs the step's checks again and moves on {#engine/FR-623/S2}

- **GIVEN** a run paused during its stage's after-checks
- **WHEN** the person resumes it
- **THEN** the after-checks run again and the run goes where they route it

#### Scenario: a step that handed off is not paused {#engine/FR-623/S3}

- **GIVEN** a running run whose newest stage has handed off and opened no new stage
- **WHEN** a person pauses the run
- **THEN** the pause is refused with `:no_open_stage`
