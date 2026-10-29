## ADDED Requirements

### Requirement: `deployment/FR-053` — the framework states the service pins once

The framework's `services.env` SHALL be the one statement of each service
version. A product's `services.env` SHALL be optional and SHALL hold only the
pins it overrides. Every consumer (the generated host variables, the test kit)
SHALL read the framework's file with the product's merged over it. The kernel's
upgrader SHALL drop each product line equal to the framework's, remove a file
left with no pin, and name each override.

#### Scenario: a product without services.env runs the framework's pins {#deployment/FR-053/S1}
- **WHEN** a product with no `services.env` converges its generated playbook
- **THEN** each `lagrange_<pin>` variable is the framework's value

#### Scenario: a product's file overrides only what it names {#deployment/FR-053/S2}
- **WHEN** a product's `services.env` sets one pin
- **THEN** that pin reads the product's value and every other pin the framework's

#### Scenario: the upgrade drops the copies and names the overrides {#deployment/FR-053/S3}
- **WHEN** the upgrader runs over a product file that repeats one framework pin and changes another
- **THEN** the repeated line goes, the changed one stays and is named in a notice, and a file that only repeats pins is removed

### Requirement: `deployment/FR-083` — a product runs its host from the host packages and its own data

The host roles, host scripts and operator tasks that name no product SHALL
live in `packages/lagrange_host` and the packages that ship
`priv/ansible/roles`. A product SHALL provision, deploy, read the health of
and roll back its host through those packages, holding in its own tree only
its configuration (`ops/host.exs`, inventory, playbook) and the roles no other
product runs. A file under `packages/lagrange_host` SHALL NOT name a product,
a product's release or a path under `apps/`. A built release SHALL carry the
`priv` of every package that ships roles, at `packages/<package>/priv`.

#### Scenario: a second product deploys with data alone {#deployment/FR-083/S1}
- **WHEN** a product with a `host.exs`, an inventory and a playbook naming only package roles runs `mix host.converge` then `mix host.deploy` against a rehearsal host
- **THEN** its release is built, activated and reported by `mix host.status`, with no file copied from another product

#### Scenario: a product name in the package is refused {#deployment/FR-083/S2}
- **WHEN** a file under `packages/lagrange_host` names `reelsberry`, the builder's release, or a path under `apps/`
- **THEN** precommit fails naming the file and line

#### Scenario: a product's own role overrides the package's {#deployment/FR-083/S3}
- **WHEN** a product's roles path holds a role with the same name as a package role
- **THEN** `mix host.converge` runs the product's role

#### Scenario: the release carries every roles package {#deployment/FR-083/S4}
- **WHEN** `release.sh build` runs beside packages of which two ship `priv/ansible/roles` and one does not
- **THEN** the release holds `packages/<package>/priv` for the two and nothing for the third

### Requirement: `deployment/FR-084` — the shell rules are gatehouse's, scoped by each product

The shell source rules (early-exit grep under pipefail, GNU `stat` first,
bash 3.2 in operator scripts, raw account switches, account-name literals)
SHALL be `Gatehouse.SourceRules.Shell`, and the scripts each rule covers
SHALL be set in the product's `.gatehouse.exs`.

#### Scenario: a product's scripts are covered by its own globs {#deployment/FR-084/S1}
- **WHEN** a product sets its operator script globs in `.gatehouse.exs` and one of those scripts uses `mapfile`
- **THEN** precommit fails naming the file and line, and a script outside the globs is not checked

## MODIFIED Requirements

### Requirement: `deployment/FR-095` — a product's host playbook is derived from its extensions

The host playbook SHALL apply the kernel's roles, then the roles of each
extension the product registers in registration order, then the roles of
each library the product depends on, then the product's own roles. A role
whose extension the product does not register SHALL NOT run. Deriving the
playbook again from the same declaration SHALL produce the same files. The
host scripts SHALL find the product and its playbook from the product's
host configuration, whatever the working directory, and SHALL refuse a
playbook that is not installed before they change anything. A product whose
`site.yml` is generated SHALL run the drift check in its precommit gate, and
`mix lagrange.upgrade` SHALL derive the playbook again before that gate.

#### Scenario: axonn's playbook is unchanged {#deployment/FR-095/S1}

- **WHEN** the playbook is derived for axonn's declaration
- **THEN** its role list equals today's `ops/ansible/site.yml` order

#### Scenario: a product without hosting gets no sandbox roles {#deployment/FR-095/S2}

- **WHEN** the playbook is derived for a product that does not register hosting
- **THEN** it contains no sandbox slice, gateway or sandbox database role
- **AND** it contains confinement's generic part, which bwrap users need

#### Scenario: a script runs from any directory {#deployment/FR-095/S3}

- **WHEN** `pg-upgrade.sh` runs from a directory other than the product root
- **THEN** it reads the product's playbook from the product's host configuration

#### Scenario: a library's roles follow the dependency {#deployment/FR-095/S4}

- **WHEN** the playbook is derived for a product that depends on `lagrange_browser` and registers no extension that ships browser roles
- **THEN** the browser role runs after the extension roles

#### Scenario: a committed playbook that drifted is reported {#deployment/FR-095/S5}

- **WHEN** the playbook is derived twice from one declaration, and then once with `--check` after the committed `site.yml` was edited by hand
- **THEN** the two runs write identical files
- **AND** the check run exits non-zero naming `site.yml`

#### Scenario: the upgrade gates a generated playbook {#deployment/FR-095/S6}
- **WHEN** the kernel's upgrader runs over a product whose `site.yml` starts with the generated header
- **THEN** its `.gatehouse.exs` precommit list holds `{:"host playbook", Mix.Tasks.Lagrange.Host.Playbook}` once, and a second run changes nothing

#### Scenario: a pin bump derives the playbook again {#deployment/FR-095/S7}
- **WHEN** `mix lagrange.upgrade` runs on a product with a generated `site.yml`
- **THEN** `mix lagrange.host.playbook` runs after the upgraders and before `mix precommit`

#### Scenario: a missing playbook is refused first {#deployment/FR-095/S8}
- **WHEN** `pg-upgrade.sh --apply` runs with a playbook path that does not exist
- **THEN** it exits 1 naming the path before the root check and before any cluster changes
