## ADDED Requirements

### Requirement: `testing/FR-1459` - a product's contract graders run in lanes the kit builds

`LagrangeTestKit.Lanes` SHALL build one lane per app that the scenarios of
an open change's `contract.yaml` or `proposed/contract.yaml` name, running
that change's grader tests under `contract/**/*_test.exs` with `--exclude
pending`, and SHALL leave out every file under `contract/fixtures/`. An app
no product suite holds SHALL be reported by name and its graders SHALL run
in the product's first app. A product SHALL declare only its apps, ports
and env for these lanes.

#### Scenario: one lane per named app {#testing/FR-1459/S1}
- **GIVEN** a fixture product with two open changes whose contracts name `web` and `core`, each with one grader test and one file under `contract/fixtures/`
- **WHEN** the lane table is built
- **THEN** it holds lanes `contracts-web` and `contracts-core`, each with its grader and `--exclude pending`, and no fixture file

#### Scenario: an unknown app is reported {#testing/FR-1459/S2}
- **GIVEN** a contract naming app `gone`, which no suite holds
- **WHEN** the lane table is built
- **THEN** the report names `gone`, and its grader runs in the product's first app's lane

#### Scenario: no open contract, no lane {#testing/FR-1459/S3}
- **GIVEN** a fixture product with no open change carrying a contract
- **WHEN** the lane table is built
- **THEN** it holds no `contracts-` lane

### Requirement: `testing/FR-1460` - a renamed framework task keeps its old name in a product

`gatehouse_openspec` SHALL hold one table from each renamed task's old name
to its shipped name. `mix gatehouse.install` SHALL write, in the product
root's aliases, one alias per row whose old name no module of the product
defines, and SHALL list each row it skipped with the module that holds the
name. A second run SHALL change nothing.

#### Scenario: an alias for a deleted copy {#testing/FR-1460/S1}
- **GIVEN** a fixture product with no `openspec.ash.sync` task module
- **WHEN** `mix gatehouse.install` runs, then `mix openspec.ash.sync --check`
- **THEN** the root aliases map `openspec.ash.sync` to `gatehouse.openspec.ash_sync`, the second command runs the shipped task, and a second install changes nothing

#### Scenario: a product's own module is kept {#testing/FR-1460/S2}
- **GIVEN** a fixture product that defines `Mix.Tasks.Openspec.Ash.Sync`
- **WHEN** `mix gatehouse.install` runs
- **THEN** no alias is written for it, and the output names the module
