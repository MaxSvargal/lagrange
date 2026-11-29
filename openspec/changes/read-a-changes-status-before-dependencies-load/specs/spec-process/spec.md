## ADDED Requirements

### Requirement: `verification/FR-1397` - a product reads a change's status before dependencies load

`gatehouse_openspec` SHALL ship `priv/openspec/status.exs`, a file that
requires no dependency and defines `Gatehouse.OpenSpec.EarlyStatus.of/1`.
Given a change directory, it SHALL return the scalar value of the `status:`
key of its `.openspec.yaml`, and `"draft"` when the file or the key is
missing. `mix gatehouse.openspec.check` SHALL report a finding for each open
change whose early status differs from the status `Gatehouse.OpenSpec.Metadata`
parses, naming the change and both values.

#### Scenario: the early reader matches the parse {#verification/FR-1397/S1}
- **GIVEN** three change directories with `status: approved`, `status: "in-progress"` and no `.openspec.yaml`
- **WHEN** `EarlyStatus.of/1` runs in a fresh `elixir` process with no dependency on its code path
- **THEN** it returns `approved`, `in-progress` and `draft`

#### Scenario: a status the early reader misreads is a finding {#verification/FR-1397/S2}
- **GIVEN** an open change whose `.openspec.yaml` sets `status: >-` followed by `approved` on the next line
- **WHEN** `mix gatehouse.openspec.check` runs
- **THEN** it reports a finding naming the change, the early value and `approved`
