## ADDED Requirements

### Requirement: `verification/FR-1271` - a change's metadata holds only known keys

`mix gatehouse.openspec.check` SHALL report a finding for each top-level key of an open change's `.openspec.yaml` that is neither in the dialect's key list nor in the product's `openspec: [metadata_keys:]`, naming the key, the change and the nearest known key. It SHALL also report a `hold:` that is not non-empty text, a `hold_by:` other than `person` or `orchestrator`, a `hold_by:` without a `hold:`, and a `{hold:}` or `{skip:}` task marker with no reason. The loop's watch SHALL start no run of a change with such a finding and SHALL open one inbox item for the orchestrator naming the finding. Archived changes SHALL NOT be checked.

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

### Requirement: `verification/FR-1272` - an agent's diff cannot place or lift a hold

Under `GATEHOUSE_ACTOR` `agent` or `runner`, a diff against the base that adds, changes or removes `hold:` or `hold_by:` in a change's `.openspec.yaml`, or a `{hold:}` or `{skip:}` marker in its `tasks.md`, SHALL be a finding that names the line and `mix lagrange.loop hold` or `unhold` as what a person or the orchestrator runs, as `verification/FR-1009` does for an approval. Any other actor SHALL get no finding from this rule.

#### Scenario: an agent removes a hold {#verification/FR-1272/S1}
- **GIVEN** a base whose change C sets `hold: x`, and an agent's diff that removes the line
- **WHEN** the check runs under `GATEHOUSE_ACTOR=agent`
- **THEN** it reports one finding naming C's `.openspec.yaml`, the line and `mix lagrange.loop unhold`

#### Scenario: an agent drops a task marker {#verification/FR-1272/S2}
- **GIVEN** a base whose `tasks.md` of C marks task 1.2 `{skip: y}`, and a runner's diff that ticks 1.1 and drops the marker
- **WHEN** the check runs under `GATEHOUSE_ACTOR=runner`
- **THEN** it reports one finding for the marker and none for the tick

#### Scenario: a person's diff {#verification/FR-1272/S3}
- **GIVEN** the diffs of S1 and S2
- **WHEN** the check runs with `GATEHOUSE_ACTOR` unset
- **THEN** it reports no finding from this rule
