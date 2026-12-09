## ADDED Requirements

### Requirement: `deployment/FR-2233` - a tenant product runs an instance on its host's row

A tenant product, one whose inventory names its host with `lagrange_host` or `lagrange_host_owner`, MAY list instance names in `lagrange_instances`. `mix host.converge`, `mix host.deploy`, `mix host.rollback` and `mix host.status` SHALL take `--instance NAME` for such a product when NAME is in that list and is not the product's release, and SHALL then act on NAME alone, with every account, path, unit, env file and database named for NAME and the product's release built and run. The converge SHALL name NAME as the only product of the run and SHALL take NAME's slots, ports and domains from NAME's row in the host's ledger, never from the tenant's inventory. A converge whose host ledger holds no row for NAME, or a row whose `release` is not the product's release, SHALL stop before any change on the host, naming the host repo's row to set. An `--instance` that names no entry of `lagrange_instances`, or names the release, SHALL be refused before anything runs on a host, naming the product's instances. Without `--instance` each command SHALL behave exactly as it does without `lagrange_instances`.

#### Scenario: a tenant's instance acts on the instance alone {#deployment/FR-2233/S1}
- **GIVEN** a tenant product with release `shop` whose inventory names its host and sets `lagrange_instances: [shopstage]`
- **WHEN** `mix host.converge --instance shopstage --dry-run` and `mix host.deploy --instance shopstage --dry-run` run
- **THEN** the converge passes `lagrange_product=shopstage`, `lagrange_release_name=shop`, `lagrange_instance_release=shop` and `shopstage` as the only product, passes no domain of its own, and its notes say the instance serves on its row in the host's ledger, and the deploy's commands name `shopstage` and no path or account of `shop`

#### Scenario: the tenant's production without the switch is unchanged {#deployment/FR-2233/S2}
- **GIVEN** the inventory of S1
- **WHEN** `mix host.converge --dry-run` and `mix host.deploy --dry-run` run without `--instance`
- **THEN** their commands and extra vars equal those of the same inventory without `lagrange_instances`

#### Scenario: a tenant's switch naming no instance is refused {#deployment/FR-2233/S3}
- **GIVEN** the inventory of S1
- **WHEN** `mix host.deploy --instance shopqa`, or `mix host.deploy --instance shop`, runs
- **THEN** it raises naming `shopstage` as the product's instance, and nothing is sent to the host

#### Scenario: the host's ledger holds the instance's row for its release {#deployment/FR-2233/S4}
- **GIVEN** a host ledger whose rows are `demo`, `shop` and `shopstage` (index 3, `release: shop`)
- **WHEN** the converge of S1 reads it on the host
- **THEN** it goes on, and a ledger with no `shopstage` row, or with a `shopstage` row of another release or of none, stops it naming `shopstage` and release `shop` before any change

### Requirement: `deployment/FR-2238` - an instance serves on its own row's ports

An instance SHALL take its slot table and its epmd port from its own allocated row, read from the host's ledger for a tenant's instance and from the host's allocation for a host repo's instance, and SHALL never fall back to the default table that the product's production uses. The release env's `PORT`, `ADMIN_PORT` and `LAGRANGE_PLATFORM_UPSTREAM` SHALL name the ports of the slot table the converge serves on.

#### Scenario: an instance serves on its own row's ports {#deployment/FR-2238/S1}
- **GIVEN** rows `demo` (index 0), `shop` (index 1) and `shopstage` (index 3, `release: shop`)
- **WHEN** the platform defaults resolve for `shopstage` as a tenant's instance from the ledger, and as a host repo's instance from the allocation
- **THEN** both give slots at 4600 and 4700 and epmd port 4375, and `demo` keeps 4000, 4100 and 4369

#### Scenario: the release env names the instance's ports {#deployment/FR-2238/S2}
- **GIVEN** a converge serving on a slot table at 4600 and 4700
- **WHEN** the release env renders
- **THEN** `PORT` is 4600, `ADMIN_PORT` is 4605 and `LAGRANGE_PLATFORM_UPSTREAM` is `127.0.0.1:4600 127.0.0.1:4700`
