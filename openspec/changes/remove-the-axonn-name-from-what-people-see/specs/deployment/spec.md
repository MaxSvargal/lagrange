## ADDED Requirements

### Requirement: `deployment/FR-121` — a platform name a host or workspace reads moves with its old value still accepted

A name the platform owns and an operator or a generated application reads SHALL
be neutral, and its old value SHALL stay accepted where it is read. A host or
tooling name is read until 2026-12-31. A name held by data that outlives a deploy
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

## MODIFIED Requirements

### Requirement: `deployment/FR-098` — a product without hosting converges and deploys with the derived playbook

A product that registers no hosting extension SHALL converge with the
playbook derived from its declaration, with no inventory override of a
kernel role's accounts, asserts or probes. The kernel SHALL create the
product's build and cutover accounts. Checks that serve hosted apps SHALL
run only when the extension that ships them is registered. `host.deploy`
SHALL deploy a product that ships no deploy script of its own. A
rehearsal SHALL NOT share a container or port with another rehearsal.

#### Scenario: a kernel-only product converges twice to no change {#deployment/FR-098/S1}

- **WHEN** the derived playbook converges a product that registers no extension, in a container
- **THEN** the converge succeeds, a second converge changes nothing
- **AND** the product's serve, build and cutover accounts exist

#### Scenario: hosting's checks follow the extension {#deployment/FR-098/S2}

- **WHEN** the playbook is derived for a product that registers hosting, and for one that does not
- **THEN** only the first one's `extensions.yml` turns on the capability check and the internal ask, and the extension requires no line of the release's env file

#### Scenario: a product without a deploy script deploys {#deployment/FR-098/S3}

- **WHEN** `host.deploy --dry-run` runs in a product with no `ops/host/deploy.sh`
- **THEN** it runs Lagrange's deploy script with `LAGRANGE_PRODUCT` set to the product

#### Scenario: two rehearsals run side by side {#deployment/FR-098/S4}

- **WHEN** two molecule runs start at once
- **THEN** each uses its own container name and ssh port
- **AND** each removes only its own container

#### Scenario: every product's objects are synced {#deployment/FR-098/S5}

- **WHEN** the backups role runs on a host with two products
- **THEN** the objects sync copies each product's assets bucket
