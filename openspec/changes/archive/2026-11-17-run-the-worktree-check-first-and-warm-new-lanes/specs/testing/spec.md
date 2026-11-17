## ADDED Requirements

### Requirement: `testing/FR-1339` - a new lane is warmed from its checkout

`mix gatehouse.lane.new` SHALL give the lane's worktree its `deps/` and `_build/` through `Gatehouse.OpenSpec.Warm.warm/2` from the invoking checkout, so the lane's links resolve and its check passes when it is created. A failure of the warm step SHALL be a note on stderr and SHALL NOT fail the lane's creation.

#### Scenario: a created lane passes the check {#testing/FR-1339/S1}
- **GIVEN** a checkout with a built `_build/` and a native dependency holding its shared object
- **WHEN** a lane is created from it
- **THEN** `Warm.check/1` on the lane's worktree returns no finding

#### Scenario: a missing artifact is built in the lane alone {#testing/FR-1339/S2}
- **GIVEN** a checkout whose native dependency has no shared object, and a `mix` stub that records its arguments
- **WHEN** a lane is created from it
- **THEN** the stub ran `deps.compile` for that dependency only

#### Scenario: a failed warm step does not fail the lane {#testing/FR-1339/S3}
- **GIVEN** a checkout the warm step refuses
- **WHEN** a lane is created from it
- **THEN** the worktree exists, stderr names the refusal, and the call returns `{:ok, path}`
