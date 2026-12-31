## MODIFIED Requirements

### Requirement: `verification/FR-1271` - a change's metadata holds only known keys

`mix gatehouse.openspec.check` SHALL report a finding for each top-level key of an open change's `.openspec.yaml` that is neither in the dialect's key list nor in the product's `openspec: [metadata_keys:]`, naming the key, the change and the nearest known key. It SHALL also report a `hold:` that is not non-empty text, a `hold_by:` other than `person`, its synonym `owner` or `orchestrator`, a `hold_by:` without a `hold:`, and a `{hold:}` or `{skip:}` task marker with no reason. The loop's watch SHALL start no run of a change with such a finding and SHALL open one inbox item for the orchestrator naming the finding. Archived changes SHALL NOT be checked. Every reader of a change's metadata SHALL read `hold_by: owner` as `hold_by: person`.

#### Scenario: a misspelled hold {#verification/FR-1271/S1}
- **GIVEN** an open change whose `.openspec.yaml` sets `hlod: owner review`
- **WHEN** `mix gatehouse.openspec.check` runs and the watch ticks
- **THEN** the check fails naming `hlod`, the change and `hold`, and the watch starts no run of the change and lists one inbox item naming `hlod`

#### Scenario: hold values {#verification/FR-1271/S2}
- **GIVEN** three open changes, one with `hold: ""`, one with `hold: x` and `hold_by: lane`, and one with `hold_by: person` and no `hold:`
- **WHEN** `mix gatehouse.openspec.check` runs
- **THEN** it reports one finding for each change

#### Scenario: a product's own key {#verification/FR-1271/S3}
- **GIVEN** a product whose `openspec: [metadata_keys: ["owner_team"]]` is set and an open change with `owner_team: billing`
- **WHEN** `mix gatehouse.openspec.check` runs
- **THEN** it reports nothing for the key

#### Scenario: a hold by the owner {#verification/FR-1271/S4}
- **GIVEN** an open change with `hold: deferred by the owner` and `hold_by: owner`
- **WHEN** its metadata is read and `mix gatehouse.openspec.check` runs
- **THEN** `hold_by` reads `person` and the check reports nothing for the change
