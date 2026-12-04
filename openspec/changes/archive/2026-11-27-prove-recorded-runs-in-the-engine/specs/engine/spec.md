## ADDED Requirements

### Requirement: `engine/FR-622` — the engine suite proves how a run is recorded and replayed

The engine's suite SHALL prove, on the counting executor, that a recorded run keeps one recording per call, that a failed store costs only the recording, that a run with no mode is live, that only the house tenant records, that a replay reaches the recorded state without calling the executor, that a miss names its key and what differs, that only a replay origin replays, and that a served call is not spend.

#### Scenario: a recorded run keeps one recording per call {#engine/FR-622/S1}
- **GIVEN** a run admitted in the house tenant with executor mode `record`
- **WHEN** it is driven to its end
- **THEN** each executor call has a recording of its tenant holding reply lines and effects, and the run holds as many recordings as calls

#### Scenario: a recording that cannot be stored costs only the recording {#engine/FR-622/S2}
- **GIVEN** the next recording store fails
- **WHEN** a run in `record` is driven to its end
- **THEN** it ends in the state and terminal cause a live run ends in, and its call is listed as unrecorded

#### Scenario: a run with no mode is live and records nothing {#engine/FR-622/S3}
- **GIVEN** a run admitted with no executor mode
- **WHEN** it is driven to its end
- **THEN** its mode is `:live` and none of its calls has a recording

#### Scenario: only the house tenant records {#engine/FR-622/S4}
- **GIVEN** a tenant other than the house tenant, and the house tenant
- **WHEN** each admits a run in `record`
- **THEN** the first is refused naming the house tenant, and the second is admitted in `record`

#### Scenario: a replay reaches the recorded state {#engine/FR-622/S5}
- **GIVEN** a recorded run
- **WHEN** a run with the same inputs is admitted in `replay` and driven to its end
- **THEN** it has the recorded run's state and artifacts, and the executor was not called

#### Scenario: a miss names the key and what differs {#engine/FR-622/S6}
- **GIVEN** a recorded run
- **WHEN** a run in `replay` is driven through another stage of the same executor
- **THEN** it ends with terminal cause `:recording_missing`, its detail names the missing key and `differs_in` is `["input_key"]`, and the executor was not called

#### Scenario: a live origin cannot replay {#engine/FR-622/S7}
- **GIVEN** the house tenant
- **WHEN** a run is admitted in `replay` with origin `:live`
- **THEN** it is refused naming the origin

#### Scenario: a served call is not spend {#engine/FR-622/S8}
- **GIVEN** a recorded run and the tenant's spend
- **WHEN** a replay of it is driven to its end
- **THEN** each of its calls is an invocation of origin `:replayed` with the recorded call's figures and recording, and the tenant's spend is unchanged
