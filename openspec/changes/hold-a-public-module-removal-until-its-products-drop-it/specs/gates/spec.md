## ADDED Requirements

### Requirement: `gates/FR-1588` - a removed or renamed public module opens an item in each product that still names it

When a commit removes or renames a module that is a `module` row of a
package's `api.snapshot`, the check SHALL read each listed product's `main`
at the ref its estate repo row records, by sources and without building. For
each product whose sources name the module, and which does not define a
module of that name, it SHALL open one inbox item keyed
`removal:<module>:<product>` naming the product, the file and line, the
module, the commit and the new name when the commit renames it. A module an
upgrader's declared rename covers SHALL open none. A product that cannot be
read SHALL be printed as unchecked and open none. A second run SHALL open no
second item.

#### Scenario: a product that names the module gets an item {#gates/FR-1588/S1}
- **GIVEN** a fixture framework range removing a public module and a fixture product `main` aliasing it at a known file and line
- **WHEN** the check runs
- **THEN** one item keyed `removal:<module>:<product>` names that file, that line and the commit

#### Scenario: a rename names its replacement {#gates/FR-1588/S2}
- **GIVEN** a range renaming a public module and a product naming the old name
- **WHEN** the check runs
- **THEN** the item names the new module

#### Scenario: a product that does not name it, defines it or cannot be read opens nothing {#gates/FR-1588/S3}
- **GIVEN** three fixture products: one never names the module, one defines a module of that name, one cannot be fetched
- **WHEN** the check runs
- **THEN** no item opens, and the unreadable product is printed as unchecked

#### Scenario: a second run opens no second item {#gates/FR-1588/S4}
- **GIVEN** the item of S1 is open
- **WHEN** the check runs again
- **THEN** the inbox holds that one item

### Requirement: `gates/FR-1589` - a landing waits for the product's commit or the person's waiver

While an item of `gates/FR-1588` is open for a commit's branch, the land
queue SHALL hold that branch. The hold SHALL lift when the check reads the
product's `main` and finds the module no longer named, which also closes the
item, or when `mix lagrange.loop waive KEY --reason TEXT` closes it and
records the reason in the removing change. A waived commit SHALL open no item
again.

#### Scenario: the landing is held while the product names the module {#gates/FR-1589/S1}
- **GIVEN** the queued branch of S1 of `gates/FR-1588`
- **WHEN** the queue ticks
- **THEN** the branch is held and nothing lands

#### Scenario: the product's commit lifts the hold {#gates/FR-1589/S2}
- **GIVEN** the held branch and a product `main` that no longer names the module
- **WHEN** the check runs
- **THEN** the item closes, the hold lifts and the branch lands

#### Scenario: a waiver lifts it and is recorded {#gates/FR-1589/S3}
- **GIVEN** the held branch
- **WHEN** `mix lagrange.loop waive KEY --reason TEXT` runs
- **THEN** the hold lifts, the change's `tasks.md` holds the reason, and a later check opens no item for that commit
