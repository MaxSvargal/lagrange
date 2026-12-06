## ADDED Requirements

### Requirement: `deployment/FR-2042` - an instance of a product is a tenant row that names its release

A `lagrange_tenants` row MAY set `release: R`, making it an instance of the product whose `ops/host.exs` release is R. `mix host.converge`, `mix host.deploy`, `mix host.rollback` and `mix host.status` SHALL take `--instance NAME` and SHALL then act on that row only, with every account, path, unit, env file, database, database role, site file and live-commit ref named for NAME and the release R built and run, leaving every other row's files, units and releases untouched. An `--instance` that names no row of the product's inventory, a row with no `release:`, or a row whose `release:` is not the product's release SHALL be refused before anything runs on a host, naming the product's instance rows. Without `--instance` each command SHALL behave exactly as it does without the `release:` key.

#### Scenario: a staging instance is named for its row {#deployment/FR-2042/S1}
- **GIVEN** a product with release `axonn` whose inventory lists `axonn` (index 0) and `axonnstage` (index 2, `release: axonn`, domains `stage.axonn.io`)
- **WHEN** `mix host.converge --instance axonnstage --dry-run` and `mix host.deploy --instance axonnstage --dry-run` run
- **THEN** the converge passes `lagrange_product=axonnstage` and `lagrange_release_name=axonn` and serves on port 4400, the deploy's command names `/opt/axonnstage`, `/etc/axonnstage` and the `axonnstage` accounts and no path or account of `axonn`, and its live-commit ref is `refs/deployed/HOST.axonnstage`

#### Scenario: production without the switch is unchanged {#deployment/FR-2042/S2}
- **GIVEN** the inventory of S1
- **WHEN** `mix host.converge --dry-run` and `mix host.deploy --dry-run` run without `--instance`
- **THEN** their commands and extra vars are byte for byte those of the same inventory without the `axonnstage` row

#### Scenario: a switch naming no instance is refused {#deployment/FR-2042/S3}
- **GIVEN** the inventory of S1
- **WHEN** `mix host.deploy --instance axonnqa`, or `mix host.deploy --instance axonn`, runs
- **THEN** it raises naming `axonnstage` as the product's instance, and nothing is sent to the host

### Requirement: `deployment/FR-2043` - an instance writes its runtime routes under its own name

The host SHALL write `LAGRANGE_INSTANCE=NAME` into an instance's release env, and the release's Caddy route reconciler SHALL prefix every runtime route it writes with that name, or with the product's slug when the variable is absent, so the reconcilers of two instances on one Caddy never replace each other's routes. The edge SHALL accept a row whose `release:` names the product for a part that writes runtime routes.

#### Scenario: staging routes carry the instance's prefix {#deployment/FR-2043/S1}
- **GIVEN** a release started with `LAGRANGE_INSTANCE=axonnstage`
- **WHEN** its reconciler writes a route
- **THEN** the route's id starts with `axonnstage-`, and a release with no `LAGRANGE_INSTANCE` still writes `axonn-`

#### Scenario: the edge accepts an instance of the route-writing product {#deployment/FR-2043/S2}
- **GIVEN** the inventory of `deployment/FR-2042/S1` with `axonnstage` naming the part that writes runtime routes
- **WHEN** the edge parts are checked
- **THEN** the check passes, and a row named `other` with no `release:` is still refused naming the release

### Requirement: `deployment/FR-2044` - an instance converge never puts an empty database behind kept secrets

An instance converge SHALL keep an existing `/etc/NAME/NAME.env` and every secret in it, and when that file exists and the platform cluster holds no database of the instance's derived name it SHALL stop before any database or account step, naming the database it expected and the command that lists the cluster's databases, so adopting a hand-installed instance never loses its data.

#### Scenario: an adopted env file without its database stops the converge {#deployment/FR-2044/S1}
- **GIVEN** an instance `axonnstage` whose `/etc/axonnstage/axonnstage.env` exists and a cluster with a database `axonn_staging` and none named `axonnstage_prod`
- **WHEN** `mix host.converge --instance axonnstage` runs
- **THEN** it fails naming `axonnstage_prod` before any database is created and the env file is unchanged

#### Scenario: an adopted instance with its database converges {#deployment/FR-2044/S2}
- **GIVEN** the instance of S1 after `axonn_staging` is renamed `axonnstage_prod`
- **WHEN** `mix host.converge --instance axonnstage` runs
- **THEN** it passes, the env file's secrets are unchanged, and the database keeps its rows

#### Scenario: a first converge of a new instance creates its state {#deployment/FR-2044/S3}
- **GIVEN** an instance row with no env file and no database on the host
- **WHEN** `mix host.converge --instance NAME` runs
- **THEN** it generates the env file and creates the database, as a first production converge does
