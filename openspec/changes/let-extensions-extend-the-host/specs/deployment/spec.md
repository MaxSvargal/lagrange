## ADDED Requirements

### Requirement: `deployment/FR-277` — an extension declares the cutover unit operations it needs

A roles manifest MAY name cutover unit operations, each a verb and a unit with the product and slot as placeholders. The cutover account's sudoers grant SHALL hold each declared operation for the product, once per slot when the unit names the slot, and nothing broader. Reading the manifests SHALL refuse an entry whose verb is not a unit operation, whose unit does not begin with the product's name and end in `.service`, or that holds a wildcard or shell metacharacter. The probe a deploy runs before a switch SHALL be granted by its package's declaration, and SHALL keep running as the serve account inside a user namespace.

#### Scenario: the probe start is granted from the manifest {#deployment/FR-277/S1}
- **GIVEN** a product with lagrange_hosting registered, whose manifest declares `start %{product}-probe@%{slot}.service`
- **WHEN** the cutover sudoers file is rendered
- **THEN** it grants `systemctl start <product>-probe@a.service` and `@b.service` to the cutover account, and a product without hosting gets neither line

#### Scenario: a broad entry is refused {#deployment/FR-277/S2}
- **GIVEN** a manifest that declares `restart *.service` or `start other-thing.service`
- **WHEN** the playbook is derived
- **THEN** it stops naming the manifest and the entry, and writes no file

### Requirement: `deployment/FR-278` — a product's inventory needs only what is its own

A product's host converge SHALL succeed with an inventory that holds only the product's name, its hosts and the values that differ from the framework's defaults. The framework SHALL default the memory budget, the default slot table, the toolchain paths, the gateway account and the Ansible tool pin from the product's name and the host's facts. A value the product's inventory sets SHALL win over the default.

#### Scenario: a minimal inventory converges {#deployment/FR-278/S1}
- **GIVEN** a product inventory with only `lagrange_product`, the release name and `hosts.yml`, and no `tools.pin`, `requirements.yml` or `ansible.cfg`
- **WHEN** the operator runs `mix host.converge --check`
- **THEN** it completes, with the budget derived from the host's memory, slots at 4000 and 4100, and the gateway account `<product>-gw`

#### Scenario: an inventory value overrides a default {#deployment/FR-278/S2}
- **GIVEN** the same inventory with `lagrange_default_slot_table` set to other ports
- **WHEN** the playbook's variables are rendered
- **THEN** the product's ports are used

### Requirement: `deployment/FR-279` — each extension contributes its release environment lines

A roles manifest MAY name a release environment template. The release environment file SHALL be the kernel's lines, then each registered extension's in manifest order, then the product's template when it names one, a later line for a name replacing an earlier one. A product that names no template SHALL still get a complete file for the framework's variables.

#### Scenario: a product without its own template {#deployment/FR-279/S1}
- **GIVEN** a product with storage and hosting registered and no `lagrange_release_env_template`
- **WHEN** the platform role renders the release environment
- **THEN** it holds `DATABASE_URL`, the storage and sandbox variables, and boots the release

#### Scenario: the product's line wins {#deployment/FR-279/S2}
- **GIVEN** a product template that sets a variable an extension's fragment also sets
- **WHEN** the file is rendered
- **THEN** it holds the product's value once

### Requirement: `deployment/FR-280` — a manifest declares the gateway and CI plays

A roles manifest MAY name the roles a sandbox gateway host takes, the roles its private link to the platform takes, and the roles a CI host takes. The generated playbook SHALL hold a gateway play when a registered manifest names gateway roles, and a CI play only when the product's manifest names CI roles. A product SHALL need no hand-written playbook for either.

#### Scenario: the gateway play comes from manifests {#deployment/FR-280/S1}
- **GIVEN** lagrange_host's and lagrange_hosting's manifests, and an inventory with a `gateway` group
- **WHEN** the playbook is derived
- **THEN** it runs the link roles on the platform and gateway hosts and `access`, `base`, `firewall` and `gateway` on the gateway hosts

#### Scenario: no CI play unless asked {#deployment/FR-280/S2}
- **GIVEN** a product whose manifest names no CI roles
- **WHEN** the playbook is derived
- **THEN** it holds no play for `ci`

### Requirement: `deployment/FR-281` — the host roles can be linted as they converge

`mix host.lint` SHALL run ansible-lint over the playbook the converge would run, with the same roles path and collections, and SHALL exit non-zero naming each finding's file and line.

#### Scenario: a lint finding in a product role {#deployment/FR-281/S1}
- **GIVEN** a product role task that uses a bare `command` without `changed_when`
- **WHEN** the operator runs `mix host.lint`
- **THEN** it exits non-zero naming the role's file and line

### Requirement: `deployment/FR-282` — the framework starts a product's dev services

`mix lagrange.services.up` SHALL start the PostgreSQL and object-store services a product needs in development, on the images `services.env` pins and the ports the product's dev config reads, keeping data across restarts. A product SHALL need no compose file of its own.

#### Scenario: dev services start from the framework {#deployment/FR-282/S1}
- **GIVEN** a product with no compose file
- **WHEN** the developer runs `mix lagrange.services.up` then `mix ecto.create`
- **THEN** PostgreSQL answers on `127.0.0.1:5434` with the pinned image and the database is created

### Requirement: `deployment/FR-283` — the environment example comes from the name table

`mix host.env.example` SHALL write every variable the registered extensions and the product declare, one per line, marking those required in production. Its output SHALL change when a declared variable is added or removed.

#### Scenario: a new key appears in the example {#deployment/FR-283/S1}
- **GIVEN** an extension that declares a new required variable
- **WHEN** the developer runs `mix host.env.example`
- **THEN** `.env.example` holds the variable under its extension, marked required in production
