## ADDED Requirements

### Requirement: `deployment/FR-202` — a host owner writes the machine and a guest writes only its own names

An inventory with `lagrange_host_guests` SHALL make its product the host owner. As the last step of its converge, the owner SHALL atomically write the ledger `/etc/lagrange/host.json` with the owner's name, the host contract and each product's slots, port mapper port and connections, so that a row means the machine is ready for that product. An inventory with `lagrange_host_owner` SHALL make its product a guest, which reads the ledger before any change and refuses when the ledger is missing, names another owner, has no row for it, or holds other slots. A guest's converge SHALL write only paths named for its product. The owner SHALL be the only writer of AppArmor profiles that attach to a shared binary, and it SHALL refuse when more than one profile attaches to `/usr/bin/unshare`. Only one converge SHALL run on a host with either variable, and a second SHALL refuse at once naming the holder. An inventory with neither variable SHALL write no ledger, take no lock and write the same files as before.

#### Scenario: the owner prepares the machine before the guest runs {#deployment/FR-202/S1}

- **WHEN** `demo`'s inventory lists the guest `shop` and `demo` converges
- **THEN** the ledger names `demo` as owner and holds only the contract and `shop`'s and `demo`'s slots, port mapper ports and connections
- **AND** `shop`'s account, subordinate ids, slice limits, firewall rows and site exist before `shop` has run

#### Scenario: a guest's converge leaves the machine as it found it {#deployment/FR-202/S2}

- **WHEN** `shop` converges as a guest of `demo`
- **THEN** `/etc`, `/usr/local/bin`, `/usr/local/sbin`, `/opt/pipx`, the stamps under `/var/lib/garage`, the installed package list, the firewall ruleset and the loaded profile list differ from before only in paths named for `shop`

#### Scenario: a guest with no ledger refuses {#deployment/FR-202/S3}

- **WHEN** `shop` converges as a guest on a host with no ledger
- **THEN** the converge stops before any change and names the owner's converge as the next step

#### Scenario: a guest the ledger does not match refuses {#deployment/FR-202/S4}

- **WHEN** the ledger has no row for `shop`, or its row holds other slots than `shop`'s inventory, or it names another owner
- **THEN** `shop`'s converge stops before any change and names the difference

#### Scenario: a second owner refuses {#deployment/FR-202/S5}

- **WHEN** `shop`'s inventory lists a guest on a host whose ledger names `demo` as owner
- **THEN** `shop`'s converge stops before any change and names `demo`

#### Scenario: an owner with a guest does not retire {#deployment/FR-202/S6}

- **WHEN** `lagrange_products_removed` names the owner while the ledger holds a guest
- **THEN** the converge stops before any change and names the guest

#### Scenario: a product the ledger does not name stops a guest {#deployment/FR-202/S7}

- **WHEN** a host carries the marker of `ghost`, and neither the guest's inventory nor the ledger names it
- **THEN** the guest's converge stops before any change and names `ghost`

#### Scenario: a host with neither variable stays as it was {#deployment/FR-202/S8}

- **WHEN** an inventory sets neither `lagrange_host_guests` nor `lagrange_host_owner`
- **THEN** the converge writes no ledger, takes no lock, and writes no slice ceiling and no database connection limit

#### Scenario: an owner that lost a guest's row stops {#deployment/FR-202/S9}

- **WHEN** the host carries `shop`'s marker and `demo`'s inventory has no row for `shop` and does not name it in `lagrange_products_removed`
- **THEN** `demo`'s converge stops before any change and names `shop`, even though the ledger on disk holds `shop`

#### Scenario: a guest removes nothing {#deployment/FR-202/S10}

- **WHEN** a guest's inventory names any product in `lagrange_products_removed`
- **THEN** its converge stops before any change and names the owner's inventory as the place for it

#### Scenario: an owner that fails midway publishes nothing new {#deployment/FR-202/S11}

- **WHEN** `demo`'s converge adding `shop`'s row fails before its last step
- **THEN** the ledger holds what it held before, and `shop`'s converge refuses naming the missing row

#### Scenario: a second converge refuses at once {#deployment/FR-202/S12}

- **WHEN** a converge of either product is running and another starts
- **THEN** the second stops before any change and names the holder
- **AND** after a run that died without releasing, the lock expires within two hours

#### Scenario: a guest loads no profile on a shared binary {#deployment/FR-202/S13}

- **WHEN** `shop` converges as a guest
- **THEN** it writes no profile under `/etc/apparmor.d`, and `unshare --user --map-auto --map-root-user setpriv --reuid=1000 --regid=1000 --clear-groups id -u` as `shop`'s account prints `1000`

#### Scenario: two profiles on one binary refuse {#deployment/FR-202/S14}

- **WHEN** the owner's read-back finds more than one profile under `/etc/apparmor.d` attaching to `/usr/bin/unshare`
- **THEN** its converge fails naming each file

#### Scenario: a guest's machine tools are the owner's {#deployment/FR-202/S15}

- **WHEN** `shop`'s pin names other mise and `ansible-core` versions than are installed
- **THEN** `shop`'s converge installs neither, prints the differences as a notice, and refuses only when the binary is absent

### Requirement: `deployment/FR-203` — the owner alone writes and reloads the edge

The owner's converge SHALL write every product's site file from the `caddy_site` of that product's row, for its own products and its guests, and SHALL validate the result before it reloads Caddy. A guest SHALL NOT write under `/etc/caddy` or reload Caddy, and its accounts SHALL NOT join the `caddy` group. With guests listed, the owner's readiness SHALL NOT delay, stop or prevent Caddy's start or reload. After a reload, the owner SHALL run the configured after-reload commands, which the hosting extension uses to ask its reconciler for a pass, and the server holding routes registered at runtime SHALL keep its name.

#### Scenario: a guest's site loads without a restart {#deployment/FR-203/S1}

- **WHEN** `demo` converges with `shop`'s row and `shop` then serves
- **THEN** `shop`'s host name answers through Caddy, `demo`'s still does, and Caddy's main process is the same one

#### Scenario: an invalid site does not reach the edge {#deployment/FR-203/S2}

- **WHEN** the `caddy_site` of `shop`'s row fails `caddy validate`
- **THEN** `demo`'s converge fails naming the file before any reload, and Caddy keeps serving what it had

#### Scenario: a guest holds no edge administration {#deployment/FR-203/S3}

- **WHEN** `shop`'s accounts open Caddy's admin socket or ask sudo to reload `caddy.service`
- **THEN** both are refused, and no account of `shop` is in the `caddy` group

#### Scenario: a hung owner does not take the guest's site down {#deployment/FR-203/S4}

- **WHEN** `demo`'s slots accept connections and never answer, and Caddy restarts
- **THEN** Caddy starts without waiting for `demo`, `shop`'s host name answers, and `demo`'s answers 502

#### Scenario: a Caddy package change does not wait for the owner {#deployment/FR-203/S5}

- **WHEN** `demo`'s pin moves the Caddy package while `demo` is not ready
- **THEN** Caddy runs again by the end of `demo`'s converge and `shop`'s host name answers

#### Scenario: a route registered at runtime survives the owner's reload {#deployment/FR-203/S6}

- **WHEN** a route is registered through the admin socket and the owner's converge reloads Caddy
- **THEN** the after-reload commands run and the route answers again

#### Scenario: the runtime routes' server keeps its name {#deployment/FR-203/S7}

- **WHEN** the owner's Caddyfile with a guest's site is adapted
- **THEN** the server holding the owner's tenant listener is still `srv0`

### Requirement: `deployment/FR-204` — a guest uses the owner's cluster through its own roles

A guest SHALL connect to the owner's platform cluster over loopback TCP with its own password, as `<product>_app`, `<product>_app_migrator` and `<product>_app_system` on `<product>_prod`. Its converge SHALL create those through the local `postgres` account and SHALL NOT write the cluster's configuration or restart it. One product's roles SHALL NOT connect to the other's database. A guest SHALL NOT use the pooler, and a guest that registers the tenants cluster or the pooler SHALL be refused before any change. A restart of the cluster by the owner SHALL leave the guest's pool reconnecting without a restart of the guest.

#### Scenario: neither product connects to the other's database {#deployment/FR-204/S1}

- **WHEN** each of `demo`'s and `shop`'s three roles connects to each product's database, with its own password over TCP and through the socket
- **THEN** only a product's own roles connect to its own database

#### Scenario: a guest's converge leaves the cluster running {#deployment/FR-204/S2}

- **WHEN** `shop` converges as a guest
- **THEN** its database and roles exist, the cluster's configuration directory has no file for `shop`, and the postmaster's process id is the same

#### Scenario: a guest's release has no pooler settings {#deployment/FR-204/S3}

- **WHEN** `shop`'s release environment is written
- **THEN** `DATABASE_URL` names loopback at the platform port, no pooler variable is set, and `/run/shop-db` does not exist

#### Scenario: a guest asking for the sandbox databases refuses {#deployment/FR-204/S4}

- **WHEN** a guest's inventory sets `lagrange_tenant_pool_port` or lists a tenants cluster
- **THEN** its converge stops before any change and names the setting

#### Scenario: a guest reconnects after the owner restarts the cluster {#deployment/FR-204/S5}

- **WHEN** the owner's converge or `pg-upgrade.sh` restarts the platform cluster while `shop` serves
- **THEN** `shop`'s slots keep their process ids and `shop` answers again once the cluster is up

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

### Requirement: `deployment/FR-206` — each product keeps its own port mapper and no port is claimed twice

On a host with an owner and a guest, each product SHALL run its own port mapper on the `epmd_port` of its row, default 4369, and its slots SHALL register there. Products sharing one port mapper port SHALL share one firewall rule, and each other port mapper SHALL have its own, so that the firewall drops a connection to a product's port mapper or dist ports from any account that does not own them. A product's cookie SHALL be its own. `mix host.converge` SHALL refuse, before any change, any port an owner and a guest both claim, or a product claims from the machine, across each slot's range, dist port and port mapper, naming both claimants and the port. A guest's converge SHALL repeat the check against the ledger's ports. A converge SHALL only replace a non-loopback port mapper of its own product.

#### Scenario: a release registers on its own port mapper {#deployment/FR-206/S1}

- **WHEN** `demo`'s and `shop`'s nodes run
- **THEN** each port mapper, read as its product's account, lists only its own product's node names

#### Scenario: restarting one port mapper leaves the other {#deployment/FR-206/S2}

- **WHEN** `demo`'s port mapper restarts
- **THEN** `shop`'s node stays registered and `shop`'s port mapper keeps its process id

#### Scenario: another account cannot reach a product's distribution {#deployment/FR-206/S3}

- **WHEN** `shop`'s account connects to `demo`'s port mapper or dist port, and `demo`'s account connects to `demo`'s
- **THEN** only `demo`'s connection is accepted

#### Scenario: another product's cookie does not join {#deployment/FR-206/S4}

- **WHEN** a node run as `demo`'s account with `shop`'s cookie pings `demo`'s node
- **THEN** the ping fails

#### Scenario: any shared port refuses {#deployment/FR-206/S5}

- **WHEN** any two claims in the inventory and its guest rows land on one port, including a value inside a slot's range, a default slot table and a machine reserved port
- **THEN** `mix host.converge` stops before any change and names both claimants and the port

#### Scenario: claims that do not overlap pass {#deployment/FR-206/S6}

- **WHEN** no two claims land on one port
- **THEN** the check passes

#### Scenario: replacing a wide port mapper leaves the other product's alone {#deployment/FR-206/S7}

- **WHEN** `shop`'s port mapper listens beyond loopback and `shop` converges
- **THEN** `shop`'s is replaced and `demo`'s keeps its process id

#### Scenario: a release's remote call finds its own node {#deployment/FR-206/S8}

- **WHEN** a stand-in release on a non-default port mapper port runs `rpc` from its own account
- **THEN** the call reaches that product's node

#### Scenario: one inventory's firewall keeps its form {#deployment/FR-206/S9}

- **WHEN** one inventory lists two products with no `epmd_port`
- **THEN** the rendered firewall holds the same bytes as before, with one rule naming both accounts

#### Scenario: a guest's check sees the other side {#deployment/FR-206/S10}

- **WHEN** a guest's row in its own inventory claims a port another product holds in the ledger
- **THEN** its converge stops before any change and names both claimants and the port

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

### Requirement: `deployment/FR-209` — adding a guest leaves the owner serving

Adding a guest SHALL NOT interrupt the owner's serving, at any step from the owner's converge with the guest's row to the guest's first deploy and its later cutovers. No step of that sequence SHALL restart the owner's slots, the database cluster, Caddy or Garage. A guest's converge before its first release SHALL stop at the read-back that names the missing release, having changed only its own names. A later converge of either product SHALL NOT interrupt the other's serving. A guest's deploy SHALL build under the guest's own helper and Erlang, in a capped build slice, one build at a time across the host, while deploys of different products stay concurrent. Removing a guest SHALL stop all its units and timers and remove its site, firewall rows and ledger row, the row last, while leaving its data.

#### Scenario: the owner answers through every step {#deployment/FR-209/S1}

- **WHEN** the steps run in order, including a deploy cutover of `shop`, with a probe of the owner's host name every 200 ms
- **THEN** the probe records no answer other than a 2xx

#### Scenario: nothing the owner runs on restarts {#deployment/FR-209/S2}

- **WHEN** the steps have run
- **THEN** the main process ids of the owner's slots, Postgres, Caddy and Garage are those from before the first step

#### Scenario: a guest's first converge stops at the missing release {#deployment/FR-209/S3}

- **WHEN** `shop` converges before any release is installed
- **THEN** it fails naming the missing release and the next step, and after `mix host.deploy --no-start` the next converge completes

#### Scenario: a converge of the owner keeps the guest serving {#deployment/FR-209/S4}

- **WHEN** `demo` converges again with a probe of `shop`'s host name every 200 ms
- **THEN** the probe records no answer other than a 2xx

#### Scenario: both converges settle {#deployment/FR-209/S5}

- **WHEN** each product converges a second time
- **THEN** neither reports a change

#### Scenario: removing a guest leaves its data {#deployment/FR-209/S6}

- **WHEN** `demo`'s inventory drops `shop`'s row and names it in `lagrange_products_removed`
- **THEN** every unit and timer of `shop` is stopped, its site, firewall rows and ledger row are gone, `shop_prod` and its state directory remain, no alert of `shop` fires afterwards, and `demo` kept answering

#### Scenario: a guest deploys under its own tools {#deployment/FR-209/S7}

- **WHEN** `shop` runs `mix host.deploy` and then `mix host.status`
- **THEN** the build ran under `shop`'s helper and Erlang, with no client setting naming the helper, and the status reports `shop`

#### Scenario: builds take turns and stay in their slice {#deployment/FR-209/S8}

- **WHEN** deploys of `demo` and `shop` start at once
- **THEN** both deploys run, one build waits for the other, and `shop`'s build runs in `shop-build.slice`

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
the converge before any change. A host owner's inventory names the products
in `lagrange_products` and `lagrange_host_guests`, and the ledger on disk
SHALL NOT count for it. A guest's inventory also counts the products in the
ledger. Retiring a product SHALL be named only in the owner's inventory.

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
