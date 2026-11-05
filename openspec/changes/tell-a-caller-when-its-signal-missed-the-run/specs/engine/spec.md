## ADDED Requirements

### Requirement: `engine/FR-572` - a signal is acknowledged only when it was written

`Lagrange.Engine.Port.AgentRuns.signal/4` SHALL answer `:ok` only when
the signal was written to the run. It SHALL decide whether the run is
over under the run's lock, in the same transaction that would write the
signal. A run found over SHALL answer
`{:error, %Refused{reason: :run_finished}}` with the run's state as
detail, whether it ended before the call or between the call's read and
the lock.

#### Scenario: the run ends during the call {#engine/FR-572/S1}
- **GIVEN** a waiting run, and a test seam that completes it after the facade read it and before the engine locks it
- **WHEN** a caller signals it
- **THEN** the call answers `{:error, %Refused{reason: :run_finished, detail: :completed}}`, and the run holds no new `:signal_received` event

#### Scenario: a waiting run takes the signal {#engine/FR-572/S2}
- **GIVEN** a waiting run
- **WHEN** a caller signals it
- **THEN** the call answers `:ok` and the run holds one `:signal_received` event with the payload
