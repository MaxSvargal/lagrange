## ADDED Requirements

### Requirement: `coding-loop/FR-575` - staging reads the newest prepush row of the tree, host rows included

Before the staging step reads the `prepush` verdict of the head's tree, it
SHALL sync that tree's rows from the configured seat by `gates/FR-050`, and
the newest row of the tree SHALL decide. A scratch `prepush` run of the
staging step whose red `Lagrange.Loop.VerdictClass` classes `env`, `load`
or `lost` SHALL be recorded `ungraded`, SHALL NOT hold staging, and SHALL
be graded again after the backoff of `coding-loop/FR-320`. When the sync
fails, the step SHALL read the local store as before.

#### Scenario: a host pass clears a local red {#coding-loop/FR-575/S1}
- **GIVEN** a local `failed` `prepush` row for tree T and a seat store holding a later `ok` `prepush` row for T
- **WHEN** the staging step runs for a head with tree T
- **THEN** the local store gains the synced `ok` row and the step stages the head

#### Scenario: a red from load is graded again {#coding-loop/FR-575/S2}
- **GIVEN** no row for tree T and a scratch `prepush` run whose only finding is a step timeout the verdict class reads as `load`
- **WHEN** the staging step runs, and again after the backoff with a passing run
- **THEN** the first run records `ungraded` and holds nothing, and the second records `ok` and stages

### Requirement: `coding-loop/FR-576` - the staging wait line names the row that decided

When the staging step waits on a red `prepush` row, its line SHALL read
`prepush failed on HEAD's tree (SOURCE row, STEP, at TIME)`, where SOURCE
is the row's `synced_from` or `local`, STEP the first failed step and TIME
the row's time.

#### Scenario: the line names a synced row {#coding-loop/FR-576/S1}
- **GIVEN** a `failed` `prepush` row for tree T synced from seat `loop` with first failed step `test`
- **WHEN** the staging step runs for a head with tree T
- **THEN** its wait line reads `prepush failed on` the short head `'s tree (loop row, test, at` the row's time `)`
