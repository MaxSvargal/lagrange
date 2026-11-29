## ADDED Requirements

### Requirement: `engine/FR-611` — the engine kit runs one stage of a run

`Lagrange.Engine.Test.run_stage(run, role, scope, opts)` SHALL begin `role`'s stage of `run` with the key the engine derives for it, execute it in the calling process, and return the stage. `retry: true` SHALL run it as a person's retry. `Lagrange.Engine.Test.stage_key(run, role)` SHALL return the key that stage would be begun with, as the stage row stores it, or `nil` when none can be derived.

#### Scenario: a second stage with the same inputs is served from the first {#engine/FR-611/S1}
- **GIVEN** two runs of a pipeline whose `render` stage reuses by key, with the same instruction
- **WHEN** a test calls `run_stage(run, :render, scope)` on each
- **THEN** both stages complete with the same `key`, and the counting tool ran once

#### Scenario: an underivable key {#engine/FR-611/S2}
- **GIVEN** a run whose `draft` stage never reuses
- **WHEN** a test calls `stage_key(run, :draft)`
- **THEN** it returns `nil`

### Requirement: `engine/FR-612` — the engine kit follows a stage's verdicts

`Lagrange.Engine.Test.follow(run, stage, answers)` SHALL take answers as `{check, :passed | :failed | :not_run, detail}` tuples, route them as the run's pipeline routes those checks' verdicts for the stage's step, and return the run. `Lagrange.Engine.Test.judge(run, stage)` SHALL run the step's after-checks on the stage's recorded artifacts, then follow their verdicts the same way.

#### Scenario: a failed proof sends the run back {#engine/FR-612/S1}
- **GIVEN** a pipeline whose `coder` step routes a failed `:proof` check back to `coder`, and a finished `coder` stage
- **WHEN** a test calls `follow(run, stage, [{:proof, :failed, %{"failures" => 1}}])`
- **THEN** the returned run's current stage is `coder` with the next attempt

#### Scenario: judging a recorded output {#engine/FR-612/S2}
- **GIVEN** a finished stage whose recorded artifact its after-check passes
- **WHEN** a test calls `judge(run, stage)`
- **THEN** the run advances to the step the pipeline names after a pass

### Requirement: `engine/FR-613` — a test binds the run port's adapter

`Lagrange.Engine.Test.bind(Lagrange.Engine.Port.AgentRuns, adapter)` SHALL make `Lagrange.Engine.Port.AgentRuns.impl/0` return `adapter` in the test and the processes it starts, and in no other test. A test that binds none SHALL get the port's configured default.

#### Scenario: two async tests choose different adapters {#engine/FR-613/S1}
- **GIVEN** two `async: true` tests, one binding `Lagrange.Engine.Port.Fake` and one binding nothing
- **WHEN** each calls `Lagrange.Engine.Port.AgentRuns.impl/0` from a `Task`
- **THEN** the first reads `Lagrange.Engine.Port.Fake` and the second the configured default

### Requirement: `engine/FR-614` — the engine suite proves recorded runs

The engine's suite SHALL prove three things about recorded runs:

- a run recorded in the house tenant keeps each executor call's reply and effects under the call's key;
- a replayed run is served from its recording and never calls the executor;
- a recording is never served to a run of another tenant.

#### Scenario: a recorded run keeps its calls {#engine/FR-614/S1}
- **GIVEN** a run admitted in the house tenant with executor mode `record`
- **WHEN** it is driven to its end on the counting executor
- **THEN** each executor call has an `:executor_recording` artifact whose key is the call's key, holding its lines and effects

#### Scenario: a replay never calls the executor {#engine/FR-614/S2}
- **GIVEN** that recorded run
- **WHEN** a run with the same inputs is admitted with executor mode `replay` and driven to its end
- **THEN** it ends as the recorded run did, and the counting executor was not called

#### Scenario: a recording is not served across tenants {#engine/FR-614/S3}
- **GIVEN** that recording and a tenant other than the house tenant
- **WHEN** a run of that tenant with the same inputs is admitted with executor mode `replay`
- **THEN** no stage is served from the recording, and the run ends with terminal cause `:recording_missing`
