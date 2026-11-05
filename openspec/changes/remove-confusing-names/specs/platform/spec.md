## ADDED Requirements

### Requirement: `platform/FR-095` — a module's name tells its package

A package's public modules SHALL sit under the namespace its name gives. An exception SHALL be listed with a reason.

#### Scenario: a module under another name {#platform/FR-095/S1}
- **WHEN** a package defines a public module outside its namespace and not on the list
- **THEN** the gate fails and names the module and the package

#### Scenario: a listed exception {#platform/FR-095/S2}
- **WHEN** `lagrange_web_kit` defines `LagrangeWeb`
- **THEN** the gate passes

#### Scenario: a test kit under the web kit's name {#platform/FR-095/S3}
- **GIVEN** `lagrange_test_kit_web` defining the public module `LagrangeWeb.Journey`
- **WHEN** the gate runs
- **THEN** it fails and names `LagrangeWeb.Journey` and `lagrange_test_kit_web`

### Requirement: `platform/FR-096` — an upgrade can rename a package

An upgrader SHALL be able to rename a package in a product: its dependency entry, config keys, module references and task aliases. A second run SHALL change nothing.

#### Scenario: a renamed dep {#platform/FR-096/S1}
- **WHEN** a product depending on the old package name upgrades
- **THEN** it compiles against the new name, and no source names the old one

#### Scenario: a second run {#platform/FR-096/S2}
- **WHEN** the same upgrade runs again
- **THEN** no file changes

### Requirement: `platform/FR-097` — one command lists a product's tasks

`mix lagrange` SHALL list the tasks a product operator uses, grouped by purpose, with one line each.

#### Scenario: the listing {#platform/FR-097/S1}
- **WHEN** a person runs `mix lagrange` in a product
- **THEN** the list holds the tasks the product's precommit, deploy and upgrade need, and no framework-only task
