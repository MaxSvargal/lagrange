## ADDED Requirements

### Requirement: `sandbox/FR-1556` - a store snapshot of an environment with no sandbox

`Lagrange.Hosting.StoreSnapshots.capture/1` SHALL accept a subject with
no `:sandbox_ref` and record its row with a nil `sandbox_ref`.
`restore/2` of such a row SHALL restore with the `credential:` it is
given, and SHALL return `{:error, {:no_credential, snapshot_id}}` and
write nothing when it is given neither `credential:` nor `into:`.

#### Scenario: capture with no sandbox {#sandbox/FR-1556/S1}
- **WHEN** `capture/1` runs with an environment ref and a credential and no sandbox ref
- **THEN** it returns `{:ok, row}` with `row.status == :completed` and `row.sandbox_ref == nil`

#### Scenario: restore with a credential {#sandbox/FR-1556/S2}
- **WHEN** `restore/2` runs on that row with `credential:` after the store was changed
- **THEN** the store holds the captured data and a `:pre_restore` row with a nil sandbox ref exists

#### Scenario: restore with nothing to look up {#sandbox/FR-1556/S3}
- **WHEN** `restore/2` runs on that row with no options
- **THEN** it returns `{:error, {:no_credential, id}}` and no new snapshot row exists
