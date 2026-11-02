## ADDED Requirements

### Requirement: `deployment/FR-122` — one variable for each platform setting

Each platform setting SHALL have one environment variable, named `LAGRANGE_*` unless
the ecosystem already names that setting. A product's own variables SHALL be named after
the product and SHALL NOT carry a platform setting. A platform setting SHALL NOT share a
variable with the contract of a generated app. The generated playbook SHALL write exactly
the variables the name table lists.

#### Scenario: the playbook and the table agree {#deployment/FR-122/S1}
- **WHEN** the playbook is generated for a product
- **THEN** each platform variable it writes is in the table, and each required one is written

#### Scenario: the doctor names a stray {#deployment/FR-122/S2}
- **WHEN** a product's host sets a former name for a platform setting
- **THEN** the doctor reports the former name and its replacement

#### Scenario: the tenant cluster stays apart from the platform's database {#deployment/FR-122/S3}
- **WHEN** a host holds both the platform's database and the tenant cluster
- **THEN** the platform connects through its own variables, generated apps through theirs, and neither name resolves to the other's server

### Requirement: `deployment/FR-123` — old names stay only where a deployed app needs them

A package SHALL NOT read an `AXONN_*` variable, except `lagrange_hosting` writing the
persisted contract of apps it already generated. A rename SHALL write the old and new
variable for one deploy, then the old one SHALL leave the playbook. The old-name table
SHALL hold no window row past its date.

#### Scenario: a package reads an old name {#deployment/FR-123/S1}
- **WHEN** a package outside `lagrange_hosting` reads an `AXONN_*` variable
- **THEN** the old-name gate fails and names the file and line

#### Scenario: a deploy over a rename {#deployment/FR-123/S2}
- **WHEN** a product deploys for the first time on a release that renames a variable
- **THEN** the host holds both names during that deploy, and the next playbook holds only the new one

### Requirement: `deployment/FR-099` — host names and variables carry the framework's or the product's name

Every host role variable, host script variable and host-wide file the
framework ships SHALL be named `lagrange_*`, `LAGRANGE_*` or `lagrange-*`,
and every per-product host resource SHALL derive its name from
`lagrange_product`. Until 2026-12-31 an inventory variable under its old
`axonn` name SHALL still be read when its new name is unset, with one
deprecation line naming the new key. A host script SHALL read only the new
name of its variable.

#### Scenario: an inventory under the old names still converges {#deployment/FR-099/S1}
- **WHEN** a generated playbook runs over an inventory that sets `axonn_release_name` and no `lagrange_release_name`
- **THEN** the roles read the product from it and the run prints one line naming `lagrange_release_name` and `mix lagrange.upgrade`

#### Scenario: a second product's host names no other product {#deployment/FR-099/S2}
- **WHEN** the role defaults and templates render for `lagrange_product: reelsberry`
- **THEN** no rendered unit, path, account or variable says `axonn`

#### Scenario: a host script reads no old variable {#deployment/FR-099/S3}
- **WHEN** a host script runs with `AXONN_ROOT` set and `LAGRANGE_ROOT` unset
- **THEN** it does not take its root from the old name

## MODIFIED Requirements

### Requirement: `deployment/FR-121` — a platform name a host or workspace reads moves with its old value still accepted

A name the platform owns and an operator or a generated application reads SHALL
be neutral, and its old value SHALL stay accepted where it is read. A host name
that is no variable is read until 2026-12-31, and a variable moves under
`deployment/FR-123`. A name held by data that outlives a deploy
(a generated application's source, an old commit, a stored row) is read for as
long as such data exists.

The slot answers `/_lagrange/serving` and `/_axonn/serving`. A hostname's
ownership record is `_<slug>-challenge`, and `_axonn-challenge` still proves it.
A generated application's environment carries `LAGRANGE_DB_*`, `LAGRANGE_AI_*`
and `LAGRANGE_SECRET_KEY_BASE`, each also under its old `AXONN_` name, in
`.lagrange-db.env` and `.lagrange-app.env`. The platform
writes the attempt and generated refs under `refs/lagrange/` and reads
`refs/axonn/generated` as well, and an attempt kept under `refs/axonn/attempts/`
stays there. An application's declaration is `lagrange.yaml` with any entry only
`axonn.yaml` declares, and its plan `.lagrange/plan.json`, else `.axonn/plan.json`.

#### Scenario: a slot answers both serving paths {#deployment/FR-121/S1}
- **WHEN** a probe asks `/_lagrange/serving` or `/_axonn/serving` on a serving node
- **THEN** both answer as serving

#### Scenario: a record at the old challenge label still proves a hostname {#deployment/FR-121/S2}
- **WHEN** a hostname publishes its token at `_axonn-challenge` and nothing at the product's label
- **THEN** the hostname's proof passes

#### Scenario: a generated application reads either name {#deployment/FR-121/S3}
- **WHEN** the platform writes a workspace's database environment
- **THEN** `.lagrange-db.env` sets each variable under both its `LAGRANGE_` and its `AXONN_` name, and a source reading either counts as reading the credential

#### Scenario: a workspace's old env file is sourced and kept current {#deployment/FR-121/S4}
- **WHEN** a workspace holds only `.axonn-db.env`
- **THEN** the platform's command sources it, and the next install writes `.lagrange-db.env` and the old file with the same text, so a release on an older pin still finds its credential

#### Scenario: a workspace's old generated ref keeps its history {#deployment/FR-121/S5}
- **WHEN** a workspace holds `refs/axonn/generated` and no new ref
- **THEN** the next build's parent is that commit and it is written to `refs/lagrange/generated`

#### Scenario: the new database host wins {#deployment/FR-121/S6}
- **WHEN** both `LAGRANGE_DB_HOST` and `AXONN_DB_HOST` are set and differ
- **THEN** tooling connects to `LAGRANGE_DB_HOST`

#### Scenario: a declaration under the old file name is still read {#deployment/FR-121/S7}
- **WHEN** a workspace holds `axonn.yaml`, with or without `lagrange.yaml`
- **THEN** its declaration is reconciled from both, and an entry both declare is read from `lagrange.yaml`

#### Scenario: a repository naming the old schema still resolves {#deployment/FR-121/S8}
- **WHEN** a repository's `openspec/config.yaml` says `schema: axonn`
- **THEN** OpenSpec resolves it through the alias and validates against the shipped schema

## REMOVED Requirements

### Requirement: `deployment/FR-099` — host names carry the framework's or the product's name

**Reason**: `deployment/FR-123` ends the old-name read in a host script, and a MODIFIED block cannot drop a scenario.
**Migration**: re-added under the same id above, whose third scenario says a host script reads no old variable.
