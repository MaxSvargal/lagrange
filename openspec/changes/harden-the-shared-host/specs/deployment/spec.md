## ADDED Requirements

### Requirement: `deployment/FR-205` — a converge refuses a combined budget that does not fit

The owner's preflight SHALL read the machine's memory at converge and refuse, before any change, when twice the sum of every product's floor and the database floor exceeds it. It SHALL refuse when the connections of every row plus the reserved connections exceed the platform cluster's `max_connections`. Each refusal SHALL name every product and number it added. Each product's database SHALL carry a connection limit equal to its row's connections, so that exhausting it fails only that product. A row's `MemoryHigh` and `MemoryMax` SHALL apply to `<product>.slice` only with guests listed and only when the row sets them.

#### Scenario: the budget that fits passes {#deployment/FR-205/S1}

- **WHEN** a machine of 7168 MB holds the design's numbers for `demo` and `shop`
- **THEN** the preflight passes

#### Scenario: floors that do not fit refuse {#deployment/FR-205/S2}

- **WHEN** twice the sum of the floors exceeds the machine's memory
- **THEN** the converge stops before any change and the message names `demo`, `shop`, the database and each number

#### Scenario: connections that do not fit refuse {#deployment/FR-205/S3}

- **WHEN** the rows' connections plus the reserved connections exceed `max_connections`
- **THEN** the converge stops before any change and names each product's connections

#### Scenario: a product's connections are its own to exhaust {#deployment/FR-205/S4}

- **WHEN** `shop`'s roles open more connections than its row allows
- **THEN** the extra connection fails for `shop`, and `demo`'s roles still connect

#### Scenario: a ceiling is applied in two steps {#deployment/FR-205/S5}

- **WHEN** a row sets `memory_high` alone, and a later converge adds `memory_max`
- **THEN** the first converge leaves `MemoryMax` at infinity, the second writes it, and neither restarts a slot

### Requirement: `deployment/FR-207` — each product backs up, drills and restores its own data

The owner alone SHALL hold pgBackRest, its stanzas and WAL archiving, and its physical drill SHALL restore the whole cluster. Each product SHALL hold its own logical dump, restic repository, object sync, keys and backup slice. On a host with either variable, each dump SHALL go into that product's restic repository under its retention, while local disk keeps one file. `<product>-restore database` SHALL restore that product's dump from restic to a scratch directory or in place, and in place SHALL take a fresh dump first and touch only that product's database. A guest's drill SHALL restore its latest dump from restic into scratch under its own socket directory and record the result under its own state directory. The two products' drills SHALL run in different weeks. A guest's restore SHALL NOT offer `cluster`. A product with no tenant root SHALL still pass its files snapshot. A guest SHALL watch its own units, Caddy and the platform cluster, and the owner SHALL watch the machine's units.

#### Scenario: a guest's converge writes no physical backup {#deployment/FR-207/S1}

- **WHEN** `shop` converges as a guest
- **THEN** `shop` holds no pgBackRest stanza, spool or TLS front, and `pgbackrest.conf` holds the same bytes as before

#### Scenario: the owner's drill covers the guest's database {#deployment/FR-207/S2}

- **WHEN** `demo`'s physical drill restores the platform cluster to scratch
- **THEN** `shop_prod` is present and passes `pg_amcheck` in the restored copy, and a failure names the database in the owner's alert

#### Scenario: a guest's backup holds generations of its own {#deployment/FR-207/S3}

- **WHEN** `shop`'s backup timers run twice
- **THEN** `shop`'s restic repository in `shop-backups` holds two snapshots with the dump, under `shop`'s keys, `/var/lib/shop-backup/dumps` holds one file, and `demo`'s bucket lists nothing from `shop`

#### Scenario: a guest's drill restores from restic alone {#deployment/FR-207/S4}

- **WHEN** `shop`'s drill runs with the local dump file removed
- **THEN** `shop`'s latest dump comes from restic into scratch under `shop`'s own socket directory, the result is recorded under `shop`, and `demo_prod` is untouched

#### Scenario: the drills do not overlap {#deployment/FR-207/S5}

- **WHEN** the two products' drill calendars are rendered for the same host
- **THEN** no calendar day holds both

#### Scenario: an in-place cluster restore waits for the guest {#deployment/FR-207/S6}

- **WHEN** `demo`'s in-place cluster restore starts while `shop@a` is active
- **THEN** the restore refuses and names `shop@a`

#### Scenario: a guest's failed backup stays the guest's {#deployment/FR-207/S7}

- **WHEN** `shop`'s dump fails
- **THEN** the alert names `shop`, and `demo`'s units and backup timers are unchanged

#### Scenario: a guest restores its database while the owner serves {#deployment/FR-207/S8}

- **WHEN** `shop`'s units are stopped and `shop-restore database --snapshot <id> --in-place` runs with a probe of `demo`'s host name every 200 ms
- **THEN** `shop_prod` holds that generation's row and a dump from just before the restore is in restic
- **AND** `demo`'s slot process ids are unchanged and the probe records no answer other than a 2xx

#### Scenario: a product with no tenant root snapshots nothing and says so {#deployment/FR-207/S9}

- **WHEN** `shop`'s files snapshot runs and `shop` has no tenant root
- **THEN** the unit exits 0 and its log says there was nothing to snapshot

#### Scenario: a guest restores its objects {#deployment/FR-207/S10}

- **WHEN** an object is deleted from `shop-assets` and `shop-restore objects` runs
- **THEN** the object is back, and `demo-assets` lists what it listed before

#### Scenario: a guest's restore offers no cluster {#deployment/FR-207/S11}

- **WHEN** `shop-restore cluster` runs on a guest
- **THEN** it exits 1 and names the owner's restore

#### Scenario: a host with neither variable keeps its dump as it was {#deployment/FR-207/S12}

- **WHEN** an inventory sets neither variable and its dumps run
- **THEN** no dump goes into restic and `<product>-restore database` refuses, naming the missing generations

#### Scenario: each side watches what it answers for {#deployment/FR-207/S13}

- **WHEN** the watch lists of `demo` and `shop` are rendered
- **THEN** `shop`'s names its own units, Caddy and the platform cluster, and no tenants cluster, pooler or Garage unit, and `demo`'s names the machine's units

### Requirement: `deployment/FR-208` — each product's escrow holds what is its own

Each repository's escrow SHALL hold only what is under its own product's secrets directory and release environment, encrypted to that repository's `.sops.yaml`. The owner's escrow SHALL hold the machine's secrets. A guest's converge SHALL NOT generate a machine secret.

#### Scenario: a guest's escrow holds no machine secret {#deployment/FR-208/S1}

- **WHEN** `shop` runs the `escrow` tag as a guest
- **THEN** the file in `shop`'s repository names only `shop`'s secrets, with no `GARAGE_RPC_SECRET` and no `PGBACKREST_CIPHER_PASS`

#### Scenario: the owner's escrow holds the machine and not the guest {#deployment/FR-208/S2}

- **WHEN** `demo` runs the `escrow` tag as owner
- **THEN** the file in `demo`'s repository names the machine's secrets and no secret of `shop`

#### Scenario: a guest generates no machine secret {#deployment/FR-208/S3}

- **WHEN** `shop` converges as a guest
- **THEN** `/etc/shop/secrets` has no `GARAGE_RPC_SECRET` and no `PGBACKREST_CIPHER_PASS`

### Requirement: `deployment/FR-210` — two pins share a host under one contract integer

The role manifest SHALL publish one integer host contract, and the ledger SHALL hold the owner's. A guest SHALL refuse, before any change, unless its pin's integer equals the ledger's, naming the product to move first. The owner SHALL print the integer and SHALL NOT refuse on it. Only the owner's pin SHALL apply a service version to the machine.

#### Scenario: two pins with one contract converge in either order {#deployment/FR-210/S1}

- **WHEN** owner and guest hold different pins with one contract and converge in either order
- **THEN** both converges pass and both products answer

#### Scenario: a guest above its owner refuses {#deployment/FR-210/S2}

- **WHEN** `shop`'s contract is above the ledger's
- **THEN** `shop`'s converge stops before any change and names `demo` as the product to move

#### Scenario: a guest below its owner refuses {#deployment/FR-210/S3}

- **WHEN** `shop`'s contract is below the ledger's
- **THEN** `shop`'s converge stops before any change and names `shop` as the product to move

#### Scenario: a guest's versions do not reach the machine {#deployment/FR-210/S4}

- **WHEN** `shop`'s pin names other Postgres, Caddy, Garage, mise and `ansible-core` versions than are installed
- **THEN** `shop`'s converge installs none of them, prints the differences as a notice, and the installed versions stay

## MODIFIED Requirements

### Requirement: `deployment/FR-203` — the owner alone writes and reloads the edge

The owner's converge SHALL write every product's site file from the `caddy_site` of that product's row, for its own products and its guests, and SHALL validate the result before it reloads Caddy. A guest SHALL NOT write under `/etc/caddy` or reload Caddy, and its accounts SHALL NOT join the `caddy` group. With guests listed, the owner's readiness SHALL NOT delay, stop or prevent Caddy's start or reload. After a reload, the owner SHALL run the configured after-reload commands, which the hosting extension uses to ask its reconciler for a pass, and the server holding routes registered at runtime SHALL keep its name.

#### Scenario: a route registered at runtime survives the owner's reload {#deployment/FR-203/S6}

- **WHEN** a route is registered through the admin socket and the owner's converge reloads Caddy
- **THEN** the after-reload commands run and the route answers again

#### Scenario: the runtime routes' server keeps its name {#deployment/FR-203/S7}

- **WHEN** the owner's Caddyfile with a guest's site is adapted
- **THEN** the server holding the owner's tenant listener is still `srv0`

### Requirement: `deployment/FR-204` — a guest uses the owner's cluster through its own roles

A guest SHALL connect to the owner's platform cluster over loopback TCP with its own password, as `<product>_app`, `<product>_app_migrator` and `<product>_app_system` on `<product>_prod`. Its converge SHALL create those through the local `postgres` account and SHALL NOT write the cluster's configuration or restart it. One product's roles SHALL NOT connect to the other's database. A guest SHALL NOT use the pooler, and a guest that registers the tenants cluster or the pooler SHALL be refused before any change. A restart of the cluster by the owner SHALL leave the guest's pool reconnecting without a restart of the guest.

#### Scenario: a guest reconnects after the owner restarts the cluster {#deployment/FR-204/S5}

- **WHEN** the owner's converge or `pg-upgrade.sh` restarts the platform cluster while `shop` serves
- **THEN** `shop`'s slots keep their process ids and `shop` answers again once the cluster is up

### Requirement: `deployment/FR-209` — adding a guest leaves the owner serving

Adding a guest SHALL NOT interrupt the owner's serving, at any step from the owner's converge with the guest's row to the guest's first deploy and its later cutovers. No step of that sequence SHALL restart the owner's slots, the database cluster, Caddy or Garage. A guest's converge before its first release SHALL stop at the read-back that names the missing release, having changed only its own names. A later converge of either product SHALL NOT interrupt the other's serving. A guest's deploy SHALL build under the guest's own helper and Erlang, in a capped build slice, one build at a time across the host, while deploys of different products stay concurrent. Removing a guest SHALL stop all its units and timers and remove its site, firewall rows and ledger row, the row last, while leaving its data.

#### Scenario: a converge of the owner keeps the guest serving {#deployment/FR-209/S4}

- **WHEN** `demo` converges again with a probe of `shop`'s host name every 200 ms
- **THEN** the probe records no answer other than a 2xx

#### Scenario: removing a guest leaves its data {#deployment/FR-209/S6}

- **WHEN** `demo`'s inventory drops `shop`'s row and names it in `lagrange_products_removed`
- **THEN** every unit and timer of `shop` is stopped, its site, firewall rows and ledger row are gone, `shop_prod` and its state directory remain, no alert of `shop` fires afterwards, and `demo` kept answering

#### Scenario: builds take turns and stay in their slice {#deployment/FR-209/S8}

- **WHEN** deploys of `demo` and `shop` start at once
- **THEN** both deploys run, one build waits for the other, and `shop`'s build runs in `shop-build.slice`

### Requirement: `deployment/FR-147` — an in-place restore refuses while any product's unit serves

`<host>-restore cluster ... --in-place` SHALL refuse while any unit serving a product on the host is not stopped, the slot units `<product>@a` and `<product>@b` and the single unit `<product>` alike, for every product the host carries, and SHALL name that unit. `<product>-restore files --in-place` and `<product>-restore database --in-place` touch only that product's data, and SHALL refuse only while one of that product's own units is not stopped. A draining or starting unit counts as running.

#### Scenario: a slot is serving {#deployment/FR-147/S1}

- **WHEN** `demo@a.service`, `shop@b.service` or `demo.service` is active or deactivating and `demo-restore cluster tenants --in-place` runs
- **THEN** it exits 1 naming the unit, and no restore starts

#### Scenario: every unit is stopped {#deployment/FR-147/S2}

- **WHEN** every product's units are inactive or failed and the cluster is stopped
- **THEN** the restore runs

#### Scenario: a single product's restore waits only for itself {#deployment/FR-147/S3}

- **WHEN** `demo`'s units are stopped, `shop@a.service` is active, and `demo-restore files --in-place` or `demo-restore database --in-place` runs
- **THEN** the restore runs
- **AND** with `demo@a.service` active the same command exits 1 naming `demo@a.service`
