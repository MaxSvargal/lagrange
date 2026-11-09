## MODIFIED Requirements

### Requirement: `verification/FR-046` — the gate table in the docs is the aliases

`mix gatehouse.brief --gates` SHALL print a table generated from every
step of the `precommit` and `prepush` aliases and of `openspec.check`:
its name, whether it is scoped to the diff, its prerequisite and its fix.
No doc SHALL commit the table (`testing/FR-1039`), so there is no copy to
go stale. `mix gates.check` SHALL fail on a step whose table row would
have no fix. The `axonn_web` test prestep SHALL rebuild assets only when
an asset profile it builds is stale.

#### Scenario: an added step without a table row fails {#verification/FR-046/S1}
- **WHEN** a step that declares no fix, and so has no complete table row, is added to the `precommit` alias
- **THEN** `mix gates.check` fails and names the step

#### Scenario: stale admin assets do not rebuild web assets {#verification/FR-046/S2}
- **WHEN** the admin esbuild outputs are missing and the web outputs are current
- **THEN** a one-module `axonn_web` test run builds no assets

#### Scenario: an added step is in the table with nothing to regenerate {#verification/FR-046/S3}
- **WHEN** a step with a fix is added to the `precommit` alias
- **THEN** `mix gatehouse.brief --gates` lists it, and no doc needs an edit
