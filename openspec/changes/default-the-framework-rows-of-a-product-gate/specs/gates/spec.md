## ADDED Requirements

### Requirement: `gates/FR-067` - an extension supplies defaults the product's settings override

A loaded module under `extensions:` that exports `defaults/0` SHALL supply
the sections it returns as defaults beneath `.gatehouse.exs`. A keyword
value SHALL merge key by key with the file's, the file's key winning, and
any other value in the file SHALL replace the default whole. Two loaded
extensions defaulting the same key SHALL fail the read naming both
modules and the key path. `mix gatehouse.config KEY --explain` SHALL name
the extension as the source of a defaulted value. `LagrangeGen.GateDefaults`
SHALL default `source_rules: [http:, owner: [module:, file:], stages:,
hygiene: [rows:], exclude:]` and `openspec: [upstream:]`, each path computed
from `Mix.Project.deps_paths/0` relative to the project root.

#### Scenario: a nested key keeps the default row {#gates/FR-067/S1}
- **GIVEN** an extension defaulting `source_rules: [owner: [module: M, file: "f.ex"]]` and a `.gatehouse.exs` with `source_rules: [owner: [key: :k]]`
- **WHEN** the config is read
- **THEN** `source_rules[:owner]` is `[module: M, file: "f.ex", key: :k]`

#### Scenario: two defaults for one key fail {#gates/FR-067/S2}
- **GIVEN** two loaded extensions that both default `openspec: [upstream:]`
- **WHEN** the config is read
- **THEN** it fails naming both modules and `openspec.upstream`

#### Scenario: the source is explained {#gates/FR-067/S3}
- **GIVEN** the setup of S1
- **WHEN** `mix gatehouse.config source_rules.owner.module --explain` runs
- **THEN** it prints `M` and names the extension as the source

#### Scenario: the rows follow the checkout {#gates/FR-067/S4}
- **GIVEN** a fixture product taking `lagrange_gen` with `LAGRANGE_PATH` naming a fixture framework clone
- **WHEN** `LagrangeGen.GateDefaults.defaults/0` runs in it
- **THEN** `source_rules[:owner][:file]` names `lagrange_resource/lib/lagrange/owner.ex` inside that clone, relative to the product root
