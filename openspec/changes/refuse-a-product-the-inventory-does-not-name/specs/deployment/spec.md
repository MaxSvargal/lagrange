## MODIFIED Requirements

### Requirement: `deployment/FR-094` — one host serves several products

A host inventory SHALL list one or more products. Shared roles SHALL run
once per host, and per-product roles once per product with that product's
names. A converge SHALL refuse an inventory where two products' port bases
or dist ports overlap, before any change, naming both products and the
port. Backups, restore drills and alerts SHALL cover every listed product
and name the product. One product's database role and OS user SHALL NOT
read another product's database, env file or state directory. A deploy or
backup failure of one product SHALL NOT stop or roll back another's. A
converge SHALL NOT stop a product on the host's marker alone: retiring one
is named in the inventory, and a marker the inventory does not name stops
the converge before any change.

#### Scenario: two products converge side by side {#deployment/FR-094/S1}

- **WHEN** an inventory lists `axonn` and `reelsberry` with distinct port bases
- **THEN** both serve, the Caddyfile imports both site files, and the firewall opens both dist port sets

#### Scenario: overlapping ports are refused {#deployment/FR-094/S2}

- **WHEN** two products declare the same port base
- **THEN** converge stops before any change and names both products and the port

#### Scenario: a backup covers every product {#deployment/FR-094/S3}

- **WHEN** the backup timer runs on a two-product host
- **THEN** each product's database is dumped and the drill restores each

#### Scenario: one product cannot read another's data {#deployment/FR-094/S4}

- **WHEN** two products are converged on one host
- **THEN** `reelsberry_app` cannot connect to `axonn_prod`, and the `reelsberry` OS user cannot read `/etc/axonn/axonn.env` or `/var/lib/axonn`
- **AND** the same holds the other way round

#### Scenario: two products deploy at once {#deployment/FR-094/S5}

- **WHEN** a deploy of `axonn` and a deploy of `reelsberry` start on one host at the same time
- **THEN** both run, each under its own deploy lock
- **AND** a second deploy of the same product waits for the first

#### Scenario: one product's failed backup does not skip the others {#deployment/FR-094/S6}

- **WHEN** the dump of one product's database fails during the backup run
- **THEN** the other products' dumps complete
- **AND** the alert names the product whose dump failed

#### Scenario: a product removed from the inventory keeps its data {#deployment/FR-094/S7}

- **WHEN** a product is named in `lagrange_products_removed` and the host converges
- **THEN** its units stop and are disabled
- **AND** its database, state directory and backups stay, and the converge prints their paths

#### Scenario: a converge meets a product its inventory does not name {#deployment/FR-094/S8}

- **WHEN** a host carries the production marker of a product the inventory neither lists nor names in `lagrange_products_removed`
- **THEN** the converge stops before any change and names that product
- **AND** the product's units, the shared files and the firewall stay as they were
