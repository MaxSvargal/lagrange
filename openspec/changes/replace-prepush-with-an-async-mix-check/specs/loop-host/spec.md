## ADDED Requirements

### Requirement: `deployment/FR-9339` - run and gate units live in a slice sized by the role, the watch outside it

The `loop_host` role SHALL write `lagrange-runs.slice` with `MemoryHigh` and
`MemoryMax` below those of `app.slice`, and the watch SHALL start run and
gate units in it. A watch unit SHALL NOT be a member of it. A second
converge SHALL report no change.

#### Scenario: the slice is written {#deployment/FR-9339/S1}
- **GIVEN** a loop host row
- **WHEN** the role converges twice
- **THEN** the slice file holds both limits, below those of `app.slice`, and the second converge reports no change

#### Scenario: pressure hits a run {#deployment/FR-9339/S2}
- **GIVEN** a run unit started by the watch
- **WHEN** `systemctl --user show` reads its `Slice`
- **THEN** it is `lagrange-runs.slice` and the watch unit's is not

## REMOVED Requirements

### Requirement: `deployment/FR-349` - run and gate units live in a slice sized by the role

**Reason**: staging runs no `prepush` any more (`coding-loop/FR-045`, owner 2026-12-13), so the staging prepush unit of S3 no longer exists.

**Migration**: `deployment/FR-9339` keeps the slice and the run units (S1 and S2 unchanged); the full proof runs on the check host under `lagrange-check.service` (`deployment/FR-9182`).
