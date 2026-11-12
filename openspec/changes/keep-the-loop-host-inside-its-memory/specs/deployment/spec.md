## ADDED Requirements

### Requirement: `deployment/FR-349` - run and gate units live in a slice sized by the role

The `loop_host` role SHALL write `lagrange-runs.slice` with `MemoryHigh` and
`MemoryMax` below those of `app.slice`, and the watch SHALL start run and
gate units in it. A watch unit SHALL NOT be a member of it. A second converge
SHALL report no change.

#### Scenario: the slice is written {#deployment/FR-349/S1}
- **GIVEN** a loop host row
- **WHEN** the role converges twice
- **THEN** the slice file holds both limits, the first converge reports `changed` and the second `ok`

#### Scenario: pressure hits a run {#deployment/FR-349/S2}
- **GIVEN** a run unit started by the watch
- **WHEN** `systemctl --user show` reads its `Slice`
- **THEN** it is `lagrange-runs.slice` and the watch unit's is not
