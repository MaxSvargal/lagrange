## ADDED Requirements

### Requirement: `deployment/FR-125` — a host owner writes the machine and a guest writes only its own names

An inventory with `lagrange_host_guests` SHALL make its product the host owner, whose converge writes the ledger `/etc/lagrange/host.json` with each product's slots, port mapper port, memory, connections and subordinate id start. An inventory with `lagrange_host_owner` SHALL make its product a guest, which reads the ledger before any change and refuses when the ledger is missing, names another owner, has no row for it, or holds other slots. A guest's converge SHALL write only paths named for its product and its site file. Each side SHALL count the ledger's products as named by its inventory for the `deployment/FR-094` check. An inventory with neither variable SHALL write no ledger and the same files as before.

#### Scenario: the owner prepares the machine before the guest runs {#deployment/FR-125/S1}

- **WHEN** `demo`'s inventory lists the guest `shop` and `demo` converges
- **THEN** the ledger names `demo` as owner and holds `shop`'s slots, port mapper port, memory, connections and subordinate id start
- **AND** `shop`'s account, subordinate ids, slice limits and firewall rows exist before `shop` has run

#### Scenario: a guest's converge leaves the machine as it found it {#deployment/FR-125/S2}

- **WHEN** `shop` converges as a guest of `demo`
- **THEN** every per-machine path in the scenario's list holds the same bytes as before

#### Scenario: a guest with no ledger refuses {#deployment/FR-125/S3}

- **WHEN** `shop` converges as a guest on a host with no ledger
- **THEN** the converge stops before any change and names the owner's converge as the next step

#### Scenario: a guest the ledger does not match refuses {#deployment/FR-125/S4}

- **WHEN** the ledger has no row for `shop`, or its row holds other slots than `shop`'s inventory, or it names another owner
- **THEN** `shop`'s converge stops before any change and names the difference

#### Scenario: a second owner refuses {#deployment/FR-125/S5}

- **WHEN** `shop`'s inventory lists a guest on a host whose ledger names `demo` as owner
- **THEN** `shop`'s converge stops before any change and names `demo`

#### Scenario: an owner with a guest does not retire {#deployment/FR-125/S6}

- **WHEN** `lagrange_products_removed` names the owner while the ledger holds a guest
- **THEN** the converge stops before any change and names the guest

#### Scenario: a product the ledger does not name still stops the converge {#deployment/FR-125/S7}

- **WHEN** a host carries the marker of `ghost`, and neither the inventory nor the ledger names it
- **THEN** a guest's converge stops before any change and names `ghost`

#### Scenario: a host with neither variable stays as it was {#deployment/FR-125/S8}

- **WHEN** an inventory sets neither `lagrange_host_guests` nor `lagrange_host_owner`
- **THEN** the converge writes no ledger, no site import line and no slice ceiling

### Requirement: `deployment/FR-126` — a guest reaches the edge through one site file

A guest's converge SHALL write `/etc/caddy/sites/<product>.caddy` with its own host name, upstreams and health check. It SHALL restore the previous file when validation fails, and fail naming the file. A guest SHALL reload through systemd, and its account SHALL NOT join the `caddy` group. With guests listed, a failure of the owner's readiness wait SHALL NOT keep Caddy from starting, and the owner's converge SHALL NOT stop Caddy because the owner is not ready.

#### Scenario: a guest's site loads without a restart {#deployment/FR-126/S1}

- **WHEN** `shop`'s converge writes a valid site file
- **THEN** `shop`'s host name answers through Caddy, `demo`'s still does, and Caddy's main process is the same one

#### Scenario: an invalid site does not stay in place {#deployment/FR-126/S2}

- **WHEN** `shop`'s site fails `caddy validate`
- **THEN** the previous file is back, the converge fails naming the file, and a later reload of Caddy succeeds

#### Scenario: a guest holds no edge administration {#deployment/FR-126/S3}

- **WHEN** `shop`'s account opens Caddy's admin socket
- **THEN** the connection is refused, and `shop`'s account is not in the `caddy` group

#### Scenario: a broken owner does not take the guest's site down {#deployment/FR-126/S4}

- **WHEN** `demo`'s slots do not become ready and Caddy starts
- **THEN** Caddy starts once the wait has failed, and `shop`'s host name answers

### Requirement: `deployment/FR-127` — a guest uses the owner's cluster through its own roles

A guest SHALL connect to the owner's platform cluster over loopback TCP with its own password, as `<product>_app`, `<product>_app_migrator` and `<product>_app_system` on `<product>_prod`. Its converge SHALL create those through the local `postgres` account and SHALL NOT write the cluster's configuration or restart it. One product's roles SHALL NOT connect to the other's database. A guest SHALL NOT use the pooler, and a guest that registers the tenants cluster or the pooler SHALL be refused before any change.

#### Scenario: neither product connects to the other's database {#deployment/FR-127/S1}

- **WHEN** each of `demo`'s and `shop`'s three roles connects to each product's database, with its own password over TCP and through the socket
- **THEN** only a product's own roles connect to its own database

#### Scenario: a guest's converge leaves the cluster running {#deployment/FR-127/S2}

- **WHEN** `shop` converges as a guest
- **THEN** its database and roles exist, the cluster's configuration directory has no file for `shop`, and the postmaster's process id is the same

#### Scenario: a guest's release has no pooler settings {#deployment/FR-127/S3}

- **WHEN** `shop`'s release environment is written
- **THEN** `DATABASE_URL` names loopback at the platform port, no pooler variable is set, and `/run/shop-db` does not exist

#### Scenario: a guest asking for the sandbox databases refuses {#deployment/FR-127/S4}

- **WHEN** a guest's inventory sets `lagrange_tenant_pool_port` or lists a tenants cluster
- **THEN** its converge stops before any change and names the setting

### Requirement: `deployment/FR-128` — a converge refuses a combined budget that does not fit

The owner's preflight SHALL read the machine's memory at converge and refuse, before any change, when twice the sum of every product's floor and the database floor exceeds it. It SHALL refuse when any one tier's ceiling plus the floors outside that tier exceeds it. It SHALL refuse when the connections of every ledger row plus the reserved connections exceed the platform cluster's `max_connections`. Each refusal SHALL name every product and number it added. A guest SHALL refuse when its pool across its slots and setup exceeds its row's connections.

#### Scenario: the budget that fits passes {#deployment/FR-128/S1}

- **WHEN** a machine of 7168 MB holds the design's numbers for `demo` and `shop`
- **THEN** the preflight passes

#### Scenario: floors that do not fit refuse {#deployment/FR-128/S2}

- **WHEN** twice the sum of the floors exceeds the machine's memory
- **THEN** the converge stops before any change and the message names `demo`, `shop`, the database and each number

#### Scenario: a tier that could starve the floors refuses {#deployment/FR-128/S3}

- **WHEN** one tier's ceiling plus the floors outside it exceeds the machine's memory
- **THEN** the converge stops before any change and names the tier and each number

#### Scenario: connections that do not fit refuse {#deployment/FR-128/S4}

- **WHEN** the rows' connections plus the reserved connections exceed `max_connections`
- **THEN** the converge stops before any change and names each product's connections

#### Scenario: a guest's pool above its row refuses {#deployment/FR-128/S5}

- **WHEN** `shop`'s pool size across its slots and setup exceeds its row's connections
- **THEN** `shop`'s converge stops before any change and names both numbers

### Requirement: `deployment/FR-129` — each product keeps its own port mapper and no port is claimed twice

Each product SHALL run its own port mapper on the `epmd_port` of its row, default 4369, and its slots SHALL register there. The firewall SHALL drop a connection to a product's port mapper or dist ports from any other account. A product's cookie SHALL be its own. `mix host.converge` SHALL refuse, before any change, any port two products claim or a product claims from the machine, across each slot's range, dist port, port mapper and scratch ports, naming both claimants and the port. A converge SHALL only replace a non-loopback port mapper of its own product.

#### Scenario: a release registers on its own port mapper {#deployment/FR-129/S1}

- **WHEN** `demo`'s and `shop`'s nodes run
- **THEN** each port mapper lists only its own product's node names

#### Scenario: restarting one port mapper leaves the other {#deployment/FR-129/S2}

- **WHEN** `demo`'s port mapper restarts
- **THEN** `shop`'s node stays registered and `shop`'s port mapper keeps its process id

#### Scenario: another account cannot reach a product's distribution {#deployment/FR-129/S3}

- **WHEN** `shop`'s account connects to `demo`'s port mapper or dist port, and `demo`'s account connects to `demo`'s
- **THEN** only `demo`'s connection is accepted

#### Scenario: another product's cookie does not join {#deployment/FR-129/S4}

- **WHEN** a node run as `demo`'s account with `shop`'s cookie pings `demo`'s node
- **THEN** the ping fails

#### Scenario: any shared port refuses {#deployment/FR-129/S5}

- **WHEN** any two claims in the inventory and its guest rows land on one port, including a value inside a slot's range and a machine reserved port
- **THEN** `mix host.converge` stops before any change and names both claimants and the port

#### Scenario: claims that do not overlap pass {#deployment/FR-129/S6}

- **WHEN** no two claims land on one port
- **THEN** the check passes

#### Scenario: replacing a wide port mapper leaves the other product's alone {#deployment/FR-129/S7}

- **WHEN** `shop`'s port mapper listens beyond loopback and `shop` converges
- **THEN** `shop`'s is replaced and `demo`'s keeps its process id

### Requirement: `deployment/FR-130` — each product backs up and drills its own data

The owner alone SHALL hold pgBackRest, its stanzas and WAL archiving, and its physical drill SHALL restore the whole cluster. Each product SHALL hold its own logical dump, restic repository, object sync, keys and backup slice. A guest's drill SHALL restore its own latest dump to its own scratch port and record the result under its own state directory. The two products' drills SHALL run in different weeks. The owner's in-place restore SHALL refuse while a guest's unit serves.

#### Scenario: a guest's converge writes no physical backup {#deployment/FR-130/S1}

- **WHEN** `shop` converges as a guest
- **THEN** `shop` holds no pgBackRest stanza, spool or TLS front, and `pgbackrest.conf` holds the same bytes as before

#### Scenario: the owner's drill covers the guest's database {#deployment/FR-130/S2}

- **WHEN** `demo`'s physical drill restores the platform cluster to scratch
- **THEN** `shop_prod` is present and passes `pg_amcheck` in the restored copy

#### Scenario: a guest's backup holds only its own {#deployment/FR-130/S3}

- **WHEN** `shop`'s backup timers run
- **THEN** `shop`'s dump, restic snapshot and object sync land in `shop-backups` under `shop`'s keys, and `demo`'s bucket lists nothing from `shop`

#### Scenario: a guest restores from its own dump alone {#deployment/FR-130/S4}

- **WHEN** `shop`'s drill runs
- **THEN** `shop`'s latest dump restores to `shop`'s scratch port, the result is recorded under `shop`, and `demo_prod` is untouched

#### Scenario: the drills do not overlap {#deployment/FR-130/S5}

- **WHEN** the two products' drill calendars are rendered for the same host
- **THEN** no calendar day holds both

#### Scenario: an in-place restore waits for the guest {#deployment/FR-130/S6}

- **WHEN** `demo`'s in-place cluster restore starts while `shop@a` is active
- **THEN** the restore refuses and names `shop@a`

#### Scenario: a guest's failed backup stays the guest's {#deployment/FR-130/S7}

- **WHEN** `shop`'s dump fails
- **THEN** the alert names `shop`, and `demo`'s units and backup timers are unchanged

### Requirement: `deployment/FR-131` — each product's escrow holds what is its own

Each repository's escrow SHALL hold only what is under its own product's secrets directory and release environment, encrypted to that repository's `.sops.yaml`. The owner's escrow SHALL hold the machine's secrets. A guest's converge SHALL NOT generate a machine secret. In one inventory listing several products, the first listed SHALL keep `ops/secrets/platform.sops.yaml` and each other SHALL use `ops/secrets/<product>.sops.yaml`. Restore and drift SHALL read the same file the `escrow` tag writes for that product.

#### Scenario: a guest's escrow holds no machine secret {#deployment/FR-131/S1}

- **WHEN** `shop` runs the `escrow` tag as a guest
- **THEN** the file in `shop`'s repository names only `shop`'s secrets, with no `GARAGE_RPC_SECRET` and no `PGBACKREST_CIPHER_PASS`

#### Scenario: the owner's escrow holds the machine and not the guest {#deployment/FR-131/S2}

- **WHEN** `demo` runs the `escrow` tag as owner
- **THEN** the file in `demo`'s repository names the machine's secrets and no secret of `shop`

#### Scenario: a guest generates no machine secret {#deployment/FR-131/S3}

- **WHEN** `shop` converges as a guest
- **THEN** `/etc/shop/secrets` has no `GARAGE_RPC_SECRET` and no `PGBACKREST_CIPHER_PASS`

#### Scenario: one inventory keeps every product's secrets {#deployment/FR-131/S4}

- **WHEN** one inventory lists `demo` and `shop` and runs the `escrow` tag
- **THEN** `ops/secrets/platform.sops.yaml` holds `demo`'s secrets and `ops/secrets/shop.sops.yaml` holds `shop`'s

#### Scenario: restore and drift read the product's file {#deployment/FR-131/S5}

- **WHEN** one inventory lists `demo` and `shop`, and a restore or the drift check runs
- **THEN** each product's secrets come from, and compare with, that product's file

### Requirement: `deployment/FR-132` — adding a guest leaves the owner serving

Adding a guest SHALL NOT interrupt the owner's serving, at any step from the owner's converge with the guest's row to the guest's first deploy. No step of that sequence SHALL restart the owner's slots, the database cluster, Caddy or Garage. A guest's converge before its first release SHALL stop at the read-back that names the missing release, having changed only its own names. A later converge of either product SHALL NOT interrupt the other's serving. Removing a guest SHALL stop its units and remove its site and firewall rows while leaving its data.

#### Scenario: the owner answers through every step {#deployment/FR-132/S1}

- **WHEN** the steps run in order with a probe of the owner's host name every 200 ms
- **THEN** the probe records no answer other than a 2xx

#### Scenario: nothing the owner runs on restarts {#deployment/FR-132/S2}

- **WHEN** the steps have run
- **THEN** the main process ids of the owner's slots, Postgres, Caddy and Garage are those from before the first step

#### Scenario: a guest's first converge stops at the missing release {#deployment/FR-132/S3}

- **WHEN** `shop` converges before any release is installed
- **THEN** it fails naming the missing release and the next step, and after `mix host.deploy --no-start` the next converge completes

#### Scenario: a converge of the owner keeps the guest serving {#deployment/FR-132/S4}

- **WHEN** `demo` converges again with a probe of `shop`'s host name every 200 ms
- **THEN** the probe records no answer other than a 2xx

#### Scenario: both converges settle {#deployment/FR-132/S5}

- **WHEN** each product converges a second time
- **THEN** neither reports a change

#### Scenario: removing a guest leaves its data {#deployment/FR-132/S6}

- **WHEN** `demo`'s inventory drops `shop`'s row and names it in `lagrange_products_removed`
- **THEN** `shop`'s units are stopped, its site and firewall rows are gone, `shop_prod` and its state directory remain, and `demo` kept answering

### Requirement: `deployment/FR-133` — two pins share a host under one contract

The role manifest SHALL publish an integer host contract and the lowest contract it still accepts. Owner and guest SHALL each require, before any change, that the lowest accepted contract of the owner's pin is at or below the guest's contract, and the guest's is at or below the owner's. Each refusal SHALL name the product to move first and a ref that accepts the other's contract. Only the owner's pin SHALL apply a service version to the machine. A contract change SHALL keep the current owner's tree passing the `cohost` scenario beside the guest tree of the manifest's oldest accepted ref.

#### Scenario: two pins with one contract converge in either order {#deployment/FR-133/S1}

- **WHEN** owner and guest hold different pins with one contract and converge in either order
- **THEN** both converges pass and both products answer

#### Scenario: a guest ahead of its owner refuses {#deployment/FR-133/S2}

- **WHEN** `shop`'s contract is above the ledger's
- **THEN** `shop`'s converge stops before any change and names `demo` as the product to move first

#### Scenario: an owner that would drop its guest refuses {#deployment/FR-133/S3}

- **WHEN** the lowest contract `demo`'s new pin accepts is above `shop`'s recorded contract
- **THEN** `demo`'s converge stops before any change and names `shop` and a ref of the contract to reach

#### Scenario: an owner moving below its guest refuses {#deployment/FR-133/S4}

- **WHEN** `demo`'s new pin holds a contract below `shop`'s recorded one
- **THEN** `demo`'s converge stops before any change and names `shop`

#### Scenario: a guest's service versions do not reach the machine {#deployment/FR-133/S5}

- **WHEN** `shop`'s pin names other Postgres, Caddy and Garage versions than the ledger
- **THEN** `shop`'s converge installs none of them, prints the differences as a notice, and the installed versions stay

#### Scenario: the current owner runs beside the oldest guest it accepts {#deployment/FR-133/S6}

- **WHEN** the `cohost` scenario runs the current tree as owner and the manifest's oldest accepted ref as guest
- **THEN** every requirement's grading in the scenario passes

#### Scenario: every contract has a way up {#deployment/FR-133/S7}

- **WHEN** the manifest's lowest accepted contract and oldest accepted ref are read
- **THEN** that ref is an ancestor of the manifest's commit and holds exactly that contract

#### Scenario: a pin move says when the contract moves {#deployment/FR-133/S8}

- **WHEN** `mix lagrange.upgrade` moves a pin across a change of either number
- **THEN** its output and commit message name both numbers and which product moves first
