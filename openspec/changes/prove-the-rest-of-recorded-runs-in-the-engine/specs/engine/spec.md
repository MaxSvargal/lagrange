## ADDED Requirements

### Requirement: `engine/FR-624` - the engine suite proves a miss's component and a replay's accounts

The engine's suite SHALL prove, beside `engine/FR-622`, that a replay
miss caused by a changed prompt version names that component alone, and
that a replayed run's stages carry the recorded run's accounts while the
tenant's spend counts the recorded run's cost once.

#### Scenario: a prompt version change names its component {#engine/FR-624/S1}
- **GIVEN** a run recorded in the house tenant
- **WHEN** the same run is replayed with its stage's prompt version raised
- **THEN** it ends with `:recording_missing`, `differs_in` lists one component, the one the prompt version feeds, and the executor was not called

#### Scenario: a replay carries the recorded accounts and adds no spend {#engine/FR-624/S2}
- **GIVEN** the tenant's spend before a run is recorded
- **WHEN** the run is recorded and then replayed
- **THEN** each replayed stage's account equals the recorded stage's
- **AND** the spend after both is the spend before plus the recorded run's cost
