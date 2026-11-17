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

The owner's converge SHALL write every product's site file from the `caddy_site` of that product's row, for its own products and its guests, and SHALL validate the result before it reloads Caddy. A guest SHALL NOT write under `/etc/caddy` or reload Caddy, and its accounts SHALL NOT join the `caddy` group. With guests listed, the owner's readiness SHALL NOT delay, stop or prevent Caddy's start or reload.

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

### Requirement: `deployment/FR-204` — a guest uses the owner's cluster through its own roles

A guest SHALL connect to the owner's platform cluster over loopback TCP with its own password, as `<product>_app`, `<product>_app_migrator` and `<product>_app_system` on `<product>_prod`. Its converge SHALL create those through the local `postgres` account and SHALL NOT write the cluster's configuration or restart it. One product's roles SHALL NOT connect to the other's database. A guest SHALL NOT use the pooler, and a guest that registers the tenants cluster or the pooler SHALL be refused before any change.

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

### Requirement: `deployment/FR-209` — adding a guest leaves the owner serving

Adding a guest SHALL NOT interrupt the owner's serving, at any step from the owner's converge with the guest's row to the guest's first deploy and its later cutovers. No step of that sequence SHALL restart the owner's slots, the database cluster, Caddy or Garage. A guest's converge before its first release SHALL stop at the read-back that names the missing release, having changed only its own names.

#### Scenario: the owner answers through every step {#deployment/FR-209/S1}

- **WHEN** the steps run in order, including a deploy cutover of `shop`, with a probe of the owner's host name every 200 ms
- **THEN** the probe records no answer other than a 2xx

#### Scenario: nothing the owner runs on restarts {#deployment/FR-209/S2}

- **WHEN** the steps have run
- **THEN** the main process ids of the owner's slots, Postgres, Caddy and Garage are those from before the first step

#### Scenario: a guest's first converge stops at the missing release {#deployment/FR-209/S3}

- **WHEN** `shop` converges before any release is installed
- **THEN** it fails naming the missing release and the next step, and after `mix host.deploy --no-start` the next converge completes

#### Scenario: both converges settle {#deployment/FR-209/S5}

- **WHEN** each product converges a second time
- **THEN** neither reports a change

#### Scenario: a guest deploys under its own tools {#deployment/FR-209/S7}

- **WHEN** `shop` runs `mix host.deploy` and then `mix host.status`
- **THEN** the build ran under `shop`'s helper and Erlang, with no client setting naming the helper, and the status reports `shop`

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
