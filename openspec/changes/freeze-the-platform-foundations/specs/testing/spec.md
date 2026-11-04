## ADDED Requirements

### Requirement: `testing/FR-942` — changelog entries from two branches merge without a hand edit

A package changelog SHALL merge two branches that each add entries under its unreleased heading without a conflict, keeping both branches' entries. The changelog's readers, the surface check's `### Breaking` lookup and the upgrade's change summary, SHALL read the merged file as they read an unmerged one.

#### Scenario: two new entries {#testing/FR-942/S1}
- **GIVEN** two branches from one commit, each adding a bullet under `## Unreleased` of the same package changelog
- **WHEN** the second is merged after the first
- **THEN** git reports no conflict and the changelog holds both bullets

#### Scenario: a breaking entry survives a merge {#testing/FR-942/S2}
- **GIVEN** one branch naming a removed function under `### Breaking` and another adding an ordinary entry
- **WHEN** they are merged
- **THEN** the surface check finds the removed function named under `### Breaking`

### Requirement: `testing/FR-943` — a promotion ledger row that points outside its repository names a scenario id

A promotion ledger row whose live test lives in another repository SHALL name the scenario id the live test keys, not a file path. The platform's OpenSpec check SHALL fail when a scenario its specs hold is keyed by no test, so a test can move without breaking a row that names its id.

#### Scenario: a moved platform test {#testing/FR-943/S1}
- **GIVEN** a product ledger row naming a platform scenario id
- **WHEN** the platform moves the test file that keys it and keeps the key
- **THEN** the product's ledger check passes

#### Scenario: a path into the platform {#testing/FR-943/S2}
- **WHEN** the ledger check reads a row whose live column is a path into the platform's packages
- **THEN** it fails naming the row and the scenario id that path's test keys

#### Scenario: a deleted grader {#testing/FR-943/S3}
- **WHEN** a platform change deletes the last test keying a scenario a living spec holds
- **THEN** the platform's OpenSpec check fails naming the scenario

### Requirement: `testing/FR-944` — a namespace Lagrange code cites has its requirements in a Lagrange spec

The cited-ids ceiling SHALL hold no row for a namespace whose requirements a Lagrange capability holds, and a new citation of such a namespace that no spec or open change holds SHALL fail at a ceiling of zero.

#### Scenario: after adoption {#testing/FR-944/S1}
- **GIVEN** the cited namespace's requirements adopted into the `hosting` spec
- **WHEN** `mix openspec.check` runs
- **THEN** that namespace has no row in `ops/baselines/cited_ids.tsv` and the check passes

#### Scenario: a citation with no holder {#testing/FR-944/S2}
- **GIVEN** the row removed
- **WHEN** package code cites an id of that namespace that no spec or open change holds
- **THEN** the check fails naming the file, line and id
