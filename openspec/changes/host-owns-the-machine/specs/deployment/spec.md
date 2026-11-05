## ADDED Requirements

### Requirement: `deployment/FR-227` — the host is a declared unit Lagrange converges

A host SHALL be declared in a host repo: a Mix project pinning Lagrange,
whose `ops/host.exs` sets `kind: :host` and no release, whose inventory
holds one host per machine, and whose tenants are rows of `lagrange_tenants`
with a `name`, an `index` and `domains`. `mix host.converge` from the host
repo SHALL write every per-machine file, the tenants' accounts, subordinate
ids, slices, firewall rows and sites, and last the ledger
`/etc/lagrange/host.json` naming the host, the contract and each tenant's
allocated row. The host SHALL run no resident process: drift is
`lagrange-drift.timer` running a check-mode converge from the tree the
host's converge leaves on the machine. The host's pin SHALL move with
`mix lagrange.upgrade` independently of any tenant's.

#### Scenario: the host repo converges the machine and writes the ledger {#deployment/FR-227/S1}

- **WHEN** a host repo declaring `demo` at index 0 and `shop` at index 1 converges a fresh machine
- **THEN** both products' accounts, subordinate ids, slice drop-ins, firewall rows and sites exist before either product has run
- **AND** the ledger names the host, the contract and each tenant's slots, port mapper port, subordinate id start and domains, and is written last

#### Scenario: a host repo has no release and no product roles {#deployment/FR-227/S2}

- **WHEN** `mix host.converge --dry-run` runs from a host repo
- **THEN** the planned play runs the machine roles once and the tenant provisioning once per row, and no release, unit, database role or secret of a product

#### Scenario: the host's drift is a timer, not a daemon {#deployment/FR-227/S3}

- **WHEN** the host repo has converged
- **THEN** `lagrange-drift.timer` is the only unit the host installs for itself, its service runs `ansible-playbook --check` from the host tree the converge left, and `systemctl list-units` holds no other `lagrange-*` service

#### Scenario: the host's pin and a tenant's pin differ {#deployment/FR-227/S4}

- **WHEN** the host repo pins one Lagrange ref and `shop` pins another with the same host contract
- **THEN** both converges pass in either order

### Requirement: `deployment/FR-228` — Lagrange allocates a tenant's ports and ids from its index

Lagrange SHALL allocate, for a tenant with index `i` from 0 to 15, slot `a`
at port base `4000 + 200 i` with dist port `4370 + 200 i`, slot `b` at
`4100 + 200 i` with dist port `4470 + 200 i`, port mapper port `4369 + 2 i`,
and subordinate ids from `200000 + 65536 i`. The allocation SHALL be
written by `mix lagrange.host.playbook` to a committed `allocation.yml`
beside the declaration, and a converge whose file does not match its
declaration SHALL be refused naming the command. A declaration SHALL be
refused that reuses an index, exceeds 15, or gives a tenant with a ledger
row numbers other than the row's. `mix host.converge` SHALL refuse an
allocation that lands on a machine reserved port, naming both claimants.

#### Scenario: the rule reproduces the live host's numbers {#deployment/FR-228/S1}

- **WHEN** `axonn` is index 0 and `reelsberry` is index 1
- **THEN** the allocation is `4000`/`4370` and `4100`/`4470` on `4369` from `200000`, and `4200`/`4570` and `4300`/`4670` on `4371` from `265536`

#### Scenario: no two allocations collide {#deployment/FR-228/S2}

- **WHEN** any set of distinct indexes from 0 to 15 is allocated
- **THEN** no slot range, dist port, port mapper port or subordinate id range of one tenant meets another's or a reserved port

#### Scenario: removing a tenant moves no other {#deployment/FR-228/S3}

- **WHEN** index 0 is retired and index 1 stays
- **THEN** index 1's numbers are unchanged, and a new tenant at index 2 takes the next block

#### Scenario: a moved index is refused while the row serves {#deployment/FR-228/S4}

- **WHEN** a declaration gives `shop` index 2 while the ledger holds `shop` at index 1's numbers
- **THEN** the host's converge stops before any change, names `shop`, both allocations, and retirement as the way to move

#### Scenario: a stale allocation file is refused {#deployment/FR-228/S5}

- **WHEN** a tenant row is added and `allocation.yml` is not regenerated
- **THEN** `mix host.converge` stops before anything runs and names `mix lagrange.host.playbook`

#### Scenario: a reused or oversized index is refused {#deployment/FR-228/S6}

- **WHEN** two rows share an index, or a row sets 16
- **THEN** `mix lagrange.host.playbook` writes nothing and names the rows

### Requirement: `deployment/FR-229` — the host generates each tenant's edge site

The host's converge SHALL render `/etc/caddy/sites/<tenant>.caddy` from the
tenant's domains and allocated slots with literal values: each domain,
`reverse_proxy` to both slots' port bases with `lb_policy first` and the
platform's serving path as `health_uri`, compression, and the handles of
the edge parts its row's extensions name (`deployment/FR-236`), and no
other route. The host's Caddyfile SHALL import each rendered file, and the
host SHALL validate the whole configuration before any reload. A tenant's
converge SHALL NOT write under `/etc/caddy` or reload Caddy. Each edge
part's environment SHALL be rendered from the row that names its
extension.

#### Scenario: a site is rendered from the row {#deployment/FR-229/S1}

- **WHEN** `shop` declares `shop.example` and `www.shop.example` at index 1 and its extensions name no edge part
- **THEN** `shop.caddy` names both domains, upstreams `127.0.0.1:4200` and `127.0.0.1:4300` and the serving path, holds no `/store/*` route, and holds no environment placeholder

#### Scenario: a site the edge cannot load reaches no reload {#deployment/FR-229/S2}

- **WHEN** a rendered site fails `caddy validate` with the rest of the configuration
- **THEN** the host's converge fails naming the tenant before any reload, and Caddy keeps serving what it had

#### Scenario: a hosting tenant's ask endpoint is rendered from its slots {#deployment/FR-229/S3}

- **WHEN** `demo`'s row names the hosting extension
- **THEN** `caddy.env` names `demo`'s slot ports for the ask upstream, and a row without it renders no ask variables

#### Scenario: a tenant writes nothing on the edge {#deployment/FR-229/S4}

- **WHEN** `shop` converges as a tenant
- **THEN** `/etc/caddy` is byte for byte as before, and Caddy's main process id is the same

### Requirement: `deployment/FR-230` — every product is a tenant of a declared host

A product's inventory SHALL name its host in `lagrange_host` and SHALL NOT
set slots, a port mapper port, subordinate ids or a site. A tenant's
converge SHALL read its row from the ledger before any change and refuse
when the ledger is missing, names another host, or has no row for it, and
SHALL take its slots, port mapper port and domains from the row. A
tenant's converge SHALL write only paths named for its product. A product
whose inventory sets neither `lagrange_host` nor `lagrange_tenants` SHALL
be the host and its sole tenant at index 0 from one repository, on the
same roles.

#### Scenario: a tenant takes its ports from the ledger {#deployment/FR-230/S1}

- **WHEN** `shop`'s inventory names host `box` and the ledger holds `shop` at index 1
- **THEN** `shop`'s slot environment names `4200`, `4300`, dist `4570` and `4670`, and `ERL_EPMD_PORT=4371`

#### Scenario: a tenant with no ledger, another host, or no row refuses {#deployment/FR-230/S2}

- **WHEN** the ledger is absent, names host `other`, or has no row for `shop`
- **THEN** `shop`'s converge stops before any change and names the difference and the host repo's converge as the next step

#### Scenario: a tenant leaves the machine as it found it {#deployment/FR-230/S3}

- **WHEN** `shop` converges as a tenant
- **THEN** `/etc`, `/usr/local/bin`, `/usr/local/sbin`, `/opt/pipx`, the stamps under `/var/lib/garage`, the package list, the firewall ruleset and the loaded profile list differ from before only in paths named for `shop`

#### Scenario: a product alone is host and tenant {#deployment/FR-230/S4}

- **WHEN** an inventory sets neither variable and converges
- **THEN** one run writes the machine, the ledger with one row at index 0 and the product, with the ports index 0 allocates

#### Scenario: a tenant setting a machine fact is refused by name {#deployment/FR-230/S5}

- **WHEN** a tenant's inventory sets `lagrange_default_slot_table`, `lagrange_host_owner`, `lagrange_host_guests`, or a row's `slots`, `epmd_port`, `subid_start` or `caddy_site`
- **THEN** the converge stops before any change, names the variable and the line to write instead

### Requirement: `deployment/FR-231` — an owner and its guest become host and tenants without a restart

The host's converge SHALL adopt a ledger in the owner form when every
tenant's allocation equals the held row, rewriting it in the host form,
and SHALL refuse naming the first difference otherwise. It SHALL adopt the
machine's secrets from the former owner's secrets directory when the
host's are absent, and SHALL generate none that exist there. Moving an
owner or a guest to a tenant SHALL change no slot environment, restart no
slot, cluster, Caddy or Garage, and `mix lagrange_host.upgrade` SHALL
remove the owner and guest variables, rows and site from a product,
naming each line it cannot write.

#### Scenario: the owner-form ledger is adopted {#deployment/FR-231/S1}

- **WHEN** the host repo declaring `demo` at 0 and `shop` at 1 converges a machine whose ledger names `demo` as owner with today's rows
- **THEN** the ledger is rewritten in the host form with the same numbers, and no unit, process id or slot environment of either product changes

#### Scenario: an adoption that would move a port refuses {#deployment/FR-231/S2}

- **WHEN** the held row for `shop` differs from index 1's allocation
- **THEN** the host's converge stops before any change and names `shop`, the held numbers and the allocated ones

#### Scenario: machine secrets move once {#deployment/FR-231/S3}

- **WHEN** the host converges a machine where `/etc/demo/secrets` holds the Garage and pgBackRest secrets and `/etc/lagrange/secrets` holds none
- **THEN** the host's secrets equal the owner's, Garage keeps its process id, and a second converge changes nothing

#### Scenario: the upgrader strips the old form {#deployment/FR-231/S4}

- **WHEN** `mix lagrange_host.upgrade` runs on an owner's inventory and on a guest's
- **THEN** `lagrange_host_guests`, `lagrange_host_owner`, the rows' `slots`, `epmd_port`, `subid_start`, `caddy_site`, `lagrange_default_slot_table` and the guest's site file are gone
- **AND** it fails naming the `lagrange_host:` line for the operator to write, with the file and line

#### Scenario: a tenant's converge after the move restarts nothing {#deployment/FR-231/S5}

- **WHEN** `demo` and `shop` each move their pin and converge as tenants
- **THEN** each slot's environment file is byte for byte as before, and every slot, Postgres, Caddy and Garage keep their process ids

### Requirement: `deployment/FR-236` — an extension owns its part of the edge

An extension SHALL declare its edge part in its role manifest, with a site
or handle template, an environment template, the settings it reads with
their types, whether it is exclusive or a catch-all, and the contract it
relies on from the tenant's release. The host's converge SHALL render each
part, with the host's Lagrange pin, for every row whose `extensions` names
the extension, from the row's allocation and the row's `edge` settings. A
setting the part does not declare, a value of the wrong type, a missing
required setting or a row key no requirement declares SHALL be refused
before any change, naming the row and the key. A second row naming an
exclusive part SHALL be refused before any change, naming both rows. A
catch-all part's file SHALL be the last import, and its row SHALL render
no site of its own. The `/store/*` upload route SHALL be `lagrange_storage`'s
handle and SHALL appear only in the sites of rows that name it. The
machine Caddyfile SHALL hold global options only, and no row, tenant
inventory or product SHALL carry Caddy text. A tenant's converge SHALL
refuse before any change when the contract its pin declares for a part
differs from the one in its ledger row.

#### Scenario: each part renders for the row that names it {#deployment/FR-236/S1}

- **WHEN** `demo`'s extensions name `lagrange_hosting` with `base_domain` `demo.example`, and `shop`'s do not
- **THEN** `demo-lagrange_hosting.caddy` holds the ask site and the catch-all with `demo`'s slot ports and `demo.example`, no `demo.caddy` is rendered, and `shop.caddy` holds no sandbox route

#### Scenario: an exclusive part held twice is refused {#deployment/FR-236/S2}

- **WHEN** `demo`'s and `shop`'s extensions both name `lagrange_hosting`
- **THEN** `mix lagrange.host.playbook` writes nothing and `mix host.converge` stops before any change, each naming `demo`, `shop` and `lagrange_hosting`

#### Scenario: a setting outside its type is refused {#deployment/FR-236/S3}

- **WHEN** `demo`'s `edge` sets `base_domain` to `demo.example { respond 200 }`, sets a setting the part does not declare, or leaves `base_domain` out
- **THEN** `mix lagrange.host.playbook` writes nothing and names `demo`, the setting and its type

#### Scenario: the catch-all is the last route {#deployment/FR-236/S4}

- **WHEN** the host renders `demo`'s catch-all and `shop`'s site
- **THEN** the catch-all is the last import, and `caddy adapt` places its route after `shop`'s on their server

#### Scenario: the upload route belongs to the storage part {#deployment/FR-236/S5}

- **WHEN** `shop`'s extensions name `lagrange_storage` and `demo`'s do not
- **THEN** only `shop`'s site holds `/store/*`, it proxies to `127.0.0.1:9000` with the upstream's Host, and a `GET` there answers 405

#### Scenario: no product carries Caddy text {#deployment/FR-236/S6}

- **WHEN** a row sets a key no requirement declares, such as `caddy_snippet`, a tenant's inventory sets `lagrange_caddy_src`, or the machine Caddyfile defines a site
- **THEN** the converge stops before any change and names the key or the file

#### Scenario: a tenant whose pin breaks a part's contract refuses {#deployment/FR-236/S7}

- **WHEN** `demo`'s pin declares `lagrange_hosting`'s ask port as `4010` and its ledger row holds `4009`
- **THEN** `demo`'s converge stops before any change and names `lagrange_hosting`, `ask_port` and both values

### Requirement: `deployment/FR-237` — a release writes runtime routes only in its tenant's namespace

An edge part MAY declare runtime routes on a named Caddy server, and only
an exclusive part SHALL. The release of the tenant holding it SHALL write
through the admin socket only routes and error routes whose `@id` starts
with the tenant's name and `-`, and each write SHALL leave every route and
error route outside that namespace in content and order. Only that
tenant's release account SHALL be in the `caddy` group. The host's drift
SHALL compare the live configuration with `caddy adapt` of `/etc/caddy`
after removing the routes in each declared namespace, and SHALL report any
other difference naming its path. A tenant name SHALL hold no `-`.

#### Scenario: a runtime write keeps every other route {#deployment/FR-237/S1}

- **WHEN** `demo`'s release replaces its routes on a server holding the catch-all, `shop`'s site and an error route of the host
- **THEN** every route and error route outside `demo-` is byte for byte as before and in the same order, and `demo`'s routes precede the catch-all

#### Scenario: drift ignores the namespace {#deployment/FR-237/S2}

- **WHEN** `demo`'s release has written `demo-route-*` routes and nothing else changed
- **THEN** the host's drift reports no edge difference

#### Scenario: drift reports a write outside the namespace {#deployment/FR-237/S3}

- **WHEN** a route without the `demo-` prefix is added at runtime, or a rendered route is changed
- **THEN** the host's drift reports it and names the first differing path

#### Scenario: runtime routes need an exclusive part {#deployment/FR-237/S4}

- **WHEN** an extension's edge part declares runtime routes and is not exclusive
- **THEN** `mix lagrange.host.playbook` writes nothing and names the extension

#### Scenario: only the writer reaches the admin socket {#deployment/FR-237/S5}

- **WHEN** `demo`'s row holds `lagrange_hosting` and `shop`'s does not
- **THEN** `demo`'s release account is in the `caddy` group and no account of `shop` is

#### Scenario: a tenant name with a hyphen is refused {#deployment/FR-237/S6}

- **WHEN** a row is named `demo-two`
- **THEN** `mix lagrange.host.playbook` writes nothing and names the row

## MODIFIED Requirements

### Requirement: `deployment/FR-094` — one host serves several products

A host's declaration SHALL list every tenant the machine serves, and a
product inventory that lists several products SHALL make each a tenant
of its host with its own index. Shared roles SHALL run once per host, and
per-product roles once per product with that product's names. Backups,
restore drills and alerts SHALL cover every listed product and name the
product. One product's database role and OS user SHALL NOT read another
product's database, env file or state directory. A deploy or backup
failure of one product SHALL NOT stop or roll back another's. A converge
SHALL NOT stop a product on the host's marker alone: retiring one is named
in the host's declaration, and a marker the declaration does not name
stops the converge before any change.

#### Scenario: two products converge side by side {#deployment/FR-094/S1}

- **WHEN** a declaration lists `axonn` at index 0 and `reelsberry` at index 1
- **THEN** both serve, the Caddyfile imports both generated sites, and the firewall opens both dist port sets

#### Scenario: overlapping ports are refused {#deployment/FR-094/S2}

- **WHEN** two rows declare the same index
- **THEN** the allocation is refused before any change, naming both products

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

- **WHEN** a host carries the production marker of a product the declaration neither lists nor names in `lagrange_products_removed`
- **THEN** the converge stops before any change and names that product
- **AND** the product's units, the shared files and the firewall stay as they were

### Requirement: `deployment/FR-202` — the host writes the machine and a tenant writes only its own names

The host's converge SHALL write every per-machine file and, as its last step, atomically write the ledger `/etc/lagrange/host.json` with the host's name, the host contract and each tenant's allocated row, so that a row means the machine is ready for that tenant. A tenant's converge SHALL read the ledger before any change and refuse when it is missing, names another host, or has no row for it. A tenant's converge SHALL write only paths named for its product. The host SHALL be the only writer of AppArmor profiles that attach to a shared binary, and it SHALL refuse when more than one profile attaches to `/usr/bin/unshare`. Only one converge SHALL run on a host at a time, and a second SHALL refuse at once naming the holder.

#### Scenario: the host prepares the machine before the tenant runs {#deployment/FR-202/S1}

- **WHEN** the host repo lists `demo` and `shop` and converges
- **THEN** the ledger names the host and holds the contract and each tenant's allocated row
- **AND** `shop`'s account, subordinate ids, slice drop-ins, firewall rows and site exist before `shop` has run

#### Scenario: a tenant's converge leaves the machine as it found it {#deployment/FR-202/S2}

- **WHEN** `shop` converges as a tenant
- **THEN** `/etc`, `/usr/local/bin`, `/usr/local/sbin`, `/opt/pipx`, the stamps under `/var/lib/garage`, the installed package list, the firewall ruleset and the loaded profile list differ from before only in paths named for `shop`

#### Scenario: a tenant with no ledger refuses {#deployment/FR-202/S3}

- **WHEN** `shop` converges as a tenant on a host with no ledger
- **THEN** the converge stops before any change and names the host repo's converge as the next step

#### Scenario: a tenant the ledger does not match refuses {#deployment/FR-202/S4}

- **WHEN** the ledger has no row for `shop`, or it names another host
- **THEN** `shop`'s converge stops before any change and names the difference

#### Scenario: a product the ledger does not name stops a tenant {#deployment/FR-202/S7}

- **WHEN** a host carries the marker of `ghost`, and neither the tenant's inventory nor the ledger names it
- **THEN** the tenant's converge stops before any change and names `ghost`

#### Scenario: a tenant removes nothing {#deployment/FR-202/S10}

- **WHEN** a tenant's inventory names any product in `lagrange_products_removed`
- **THEN** its converge stops before any change and names the host's declaration as the place for it

#### Scenario: a host converge that fails midway publishes nothing new {#deployment/FR-202/S11}

- **WHEN** the host's converge adding `shop`'s row fails before its last step
- **THEN** the ledger holds what it held before, and `shop`'s converge refuses naming the missing row

#### Scenario: a second converge refuses at once {#deployment/FR-202/S12}

- **WHEN** a converge of the host or of a tenant is running and another starts
- **THEN** the second stops before any change and names the holder
- **AND** after a run that died without releasing, the lock expires within two hours

#### Scenario: a tenant loads no profile on a shared binary {#deployment/FR-202/S13}

- **WHEN** `shop` converges as a tenant
- **THEN** it writes no profile under `/etc/apparmor.d`, and `unshare --user --map-auto --map-root-user setpriv --reuid=1000 --regid=1000 --clear-groups id -u` as `shop`'s account prints `1000`

#### Scenario: two profiles on one binary refuse {#deployment/FR-202/S14}

- **WHEN** the host's read-back finds more than one profile under `/etc/apparmor.d` attaching to `/usr/bin/unshare`
- **THEN** its converge fails naming each file

#### Scenario: a tenant's machine tools are the host's {#deployment/FR-202/S15}

- **WHEN** `shop`'s pin names other mise and `ansible-core` versions than are installed
- **THEN** `shop`'s converge installs neither, prints the differences as a notice, and refuses only when the binary is absent

### Requirement: `deployment/FR-203` — the host alone writes and reloads the edge

The host's converge SHALL write every tenant's site file from the tenant's row and SHALL validate the result before it reloads Caddy. A tenant SHALL NOT write under `/etc/caddy` or reload Caddy, and its accounts SHALL NOT join the `caddy` group, except the release account of the one tenant whose row holds an edge part with runtime routes (`deployment/FR-237`). No tenant's readiness SHALL delay, stop or prevent Caddy's start or reload.

#### Scenario: a tenant's site loads without a restart {#deployment/FR-203/S1}

- **WHEN** the host converges with `shop`'s row and `shop` then serves
- **THEN** `shop`'s host name answers through Caddy, `demo`'s still does, and Caddy's main process is the same one

#### Scenario: an invalid site does not reach the edge {#deployment/FR-203/S2}

- **WHEN** the rendered site of `shop`'s row fails `caddy validate`
- **THEN** the host's converge fails naming the tenant before any reload, and Caddy keeps serving what it had

#### Scenario: a tenant holds no edge administration {#deployment/FR-203/S3}

- **WHEN** `shop`'s accounts open Caddy's admin socket or ask sudo to reload `caddy.service`
- **THEN** both are refused, and no account of `shop` is in the `caddy` group

#### Scenario: a hung tenant does not take another's site down {#deployment/FR-203/S4}

- **WHEN** `demo`'s slots accept connections and never answer, and Caddy restarts
- **THEN** Caddy starts without waiting for `demo`, `shop`'s host name answers, and `demo`'s answers 502

#### Scenario: a Caddy package change waits for no tenant {#deployment/FR-203/S5}

- **WHEN** the host's pin moves the Caddy package while `demo` is not ready
- **THEN** Caddy runs again by the end of the host's converge and `shop`'s host name answers

### Requirement: `deployment/FR-206` — each tenant keeps its own port mapper and no port is claimed twice

Each tenant SHALL run its own port mapper on the port mapper port of its allocated row, and its slots SHALL register there. Each port mapper SHALL have its own firewall rule, so that the firewall drops a connection to a tenant's port mapper or dist ports from any account that does not own them. A tenant's cookie SHALL be its own. `mix host.converge` from the host repo SHALL refuse, before any change, any port the allocation and the machine's reserved ports both claim, naming both claimants and the port. A converge SHALL only replace a non-loopback port mapper of its own product.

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

#### Scenario: a reserved port refuses {#deployment/FR-206/S5}

- **WHEN** the machine's reserved port list gains a port inside an allocated slot range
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

### Requirement: `deployment/FR-209` — adding a tenant leaves the others serving

Adding a tenant SHALL NOT interrupt another tenant's serving, at any step from the host's converge with the new row to the tenant's first deploy and its later cutovers. No step of that sequence SHALL restart another tenant's slots, the database cluster, Caddy or Garage. A tenant's converge before its first release SHALL stop at the read-back that names the missing release, having changed only its own names.

#### Scenario: the first tenant answers through every step {#deployment/FR-209/S1}

- **WHEN** the steps run in order, including a deploy cutover of `shop`, with a probe of `demo`'s host name every 200 ms
- **THEN** the probe records no answer other than a 2xx

#### Scenario: nothing the first tenant runs on restarts {#deployment/FR-209/S2}

- **WHEN** the steps have run
- **THEN** the main process ids of `demo`'s slots, Postgres, Caddy and Garage are those from before the first step

#### Scenario: a tenant's first converge stops at the missing release {#deployment/FR-209/S3}

- **WHEN** `shop` converges before any release is installed
- **THEN** it fails naming the missing release and the next step, and after `mix host.deploy --no-start` the next converge completes

#### Scenario: every converge settles {#deployment/FR-209/S5}

- **WHEN** the host and each tenant converge a second time
- **THEN** none reports a change

#### Scenario: a tenant deploys under its own tools {#deployment/FR-209/S7}

- **WHEN** `shop` runs `mix host.deploy` and then `mix host.status`
- **THEN** the build ran under `shop`'s helper and Erlang, with no client setting naming the helper, and the status reports `shop`
