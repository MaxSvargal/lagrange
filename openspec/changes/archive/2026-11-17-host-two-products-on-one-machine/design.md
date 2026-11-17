## Context

`deployment/FR-094` lets one inventory list several products. Axonn and Reelsberry are two repositories, each with its own inventory, secrets and Lagrange pin, and the target holds them on one 7 GB x86_64 machine. Host roles come from each product's pin, so two converges bring two versions of the same roles to one machine.

A prototype of 12 role files (`prototype-neighbour.patch`, not landed) ran both in a systemd rehearsal container. This design keeps its shape: a boolean that gates machine tasks, a `tenant.yml` beside each mixed role's owner path, and a converge order of owner, guest, release, guest. It departs from the prototype where the logs or a read of the roles gave a reason, and each departure says which.

Evidence from the rehearsal. A plain second converge replaced the machine files the proposal lists, the Garage stamps and a system slice drop-in, and stopped the first product's slots (logs 10 to 13). The guard refuses with 0 changes (log 20). A first guest converge stops at the no-release read-back after 44 changes with the first product untouched (22, 32). An owner re-converge failed on a guest row without `slots` (34, 36). A second epmd unit restart-looped on port 4369 (35). Runs 41 to 44 pass with 1 change each, from `storage: The serving link goes through the deployed directory`. The end state had a shared `4369 skuid != {987,999}` firewall rule. `bin/finish.sh` held hand fixes the roles did not make, which are the removal of a guest's `postgresql@.service.d` hardening, `/etc/subuid` lines, `/run/<guest>-db`, stopping the guest's epmd, and starting the guest's slots by hand.

This revision was read against Lagrange main at `29ab4a74`, where the `hostops-backup` line and the guard from `refuse-a-product-the-inventory-does-not-name` are both live. No scenario in this design has been run, because this change was drafted under a limit of no Docker, no Molecule and no host contact.

## Goals / Non-Goals

**Goals:**

- A second repository's product serves beside the first on one machine, and the first keeps serving as it joins.
- Two different Lagrange pins can hold that state, gated by one integer a guest checks before it changes anything.
- The guest's data can be recovered alone, without stopping the owner.
- A host with neither new variable sees no change.

**Non-Goals:** as listed in the proposal. The one that shapes the rest is that both converges run as root under one operator. Sole writing is a discipline the role code holds and a snapshot proves. The runtime boundary is accounts, firewall, database roles and cookies.

## Decisions

### Vocabulary: host owner and guest

The prototype says `tenant`, which already means the tenants cluster and tenant isolation in this repository. A guest here is a whole product. `lagrange_host_owner` and `lagrange_host_guests` replace the prototype's `lagrange_host_tenant` and `lagrange_host_neighbours`. An owner is a name in an inventory, so a later third host repository stays possible without reshaping this.

### The ledger

The owner's inventory declares each guest as a row, and the owner writes the result to `/etc/lagrange/host.json` (root, 0644, no secret). The write is atomic and is the owner's last post-task, so a row means the machine state for that row exists. An owner that fails midway leaves the old ledger, and the guest either refuses for lack of a row or carries on against the machine as it was.

```json
{
  "owner": "demo",
  "contract": 1,
  "products": {
    "demo": {"slots": {"a": {"port_base": 4000, "dist_port": 4370}, "b": {"port_base": 4100, "dist_port": 4470}},
             "epmd_port": 4369, "db_connections": 22},
    "shop": {"slots": {"a": {"port_base": 4200, "dist_port": 4570}, "b": {"port_base": 4300, "dist_port": 4670}},
             "epmd_port": 4371, "db_connections": 22}
  }
}
```

Every field has a reader on the guest's side. `owner` and `contract` gate its converge, `slots` and `epmd_port` feed its comparison and its port check, and `db_connections` sets its database's limit. The draft's `services`, `memory`, `subid_start`, `postgres_port` and `supports_from` had none. `memory` and `subid_start` stay in the owner's row, which is the only place that applies them, and `rootless_sandbox.yml:2-10` is gated off for a guest before the field goes, since it would otherwise write its default of 200000 to `/etc/subuid`.

A guest's inventory says only `lagrange_host_owner: demo` plus its own product row. It reads the rest from the ledger, so the machine's facts live in one place and a guest cannot be stale about them.

**What each side counts as named.** An owner counts only `lagrange_products` and `lagrange_host_guests`. The ledger on disk does not count for it, because `foreign_products.yml` exists to stop a stale inventory, and a stale owner inventory would otherwise pass, rewrite the ledger and flush the firewall without the guest (`firewall/templates/nftables.conf.j2:17`). A guest counts its inventory and the ledger, so `ghost` still stops it. Only the owner names a product in `lagrange_products_removed`, and a guest naming anything there stops. `removed.yml`'s selection is unaffected, since it reads the owner's inventory.

**The converge lock.** With either variable set, a converge takes `systemd-run --unit=lagrange-converge --description=<product> sleep 7200` before any change and stops the unit in its post-tasks. A held lock refuses at once and names the holder from the unit's description, because the firewall flush, apt and `daemon-reload` are all shared. A run that died leaves the lock until it expires at two hours, and the refusal names `systemctl stop lagrange-converge` for the operator who knows it died. The task reports no change, so it does not spoil `changed=0`. A `--check` run takes no lock, since drift runs on a timer and writes nothing. A host with neither variable takes no lock.

Rejected. Listing neighbours in both inventories, as the prototype does, states every fact twice and lets the two drift. A registry service or shared Git repository adds a third thing to deploy. A lock that waits lets a queue of root converges run against a machine the operator has stopped looking at.

### 1. Per-machine and per-product, and who writes each

| Path or service | Scope | Writer |
|---|---|---|
| `/etc/caddy/Caddyfile`, `/etc/caddy/sites/*`, including the guest's site from its row | machine | owner |
| `/etc/caddy/caddy.env`, `caddy.service`, `caddy.service.d/*`, Caddy package, every Caddy reload | machine | owner |
| `/etc/garage.toml`, `garage.service`, `GARAGE_RPC_SECRET`, Garage binary, cluster layout | machine | owner |
| `/etc/nftables.conf` | machine | owner |
| Postgres packages, clusters, `conf.d/*`, `postgresql@*.service.d/*` | machine | owner |
| `/etc/pgbackrest/pgbackrest.conf`, stanzas, spool, stunnel, `PGBACKREST_CIPHER_PASS` | machine | owner |
| `/etc/pgbouncer/*`, `pgbouncer.service`, `/run/<owner>-db` | machine | owner |
| `base`, `access` (journald, unattended upgrades, needrestart) and `confinement`'s sysctl, swap and zswap | machine | owner |
| AppArmor profiles attached to `/usr/bin/unshare` and `/usr/bin/bwrap`, and the loaded profile list | machine | owner |
| `system.slice.d/10-memory.conf`, service apt pins | machine | owner |
| mise package and its hold, `/usr/local/bin/ansible-playbook`, `/opt/pipx` | machine | owner |
| `/etc/lagrange/production-host`, `/etc/lagrange/host.json`, `lagrange-converge.service` while it runs | machine | owner, except that a guest also holds the lock |
| `/etc/subuid`, `/etc/subgid`, one line per product | machine | owner |
| `/usr/local/bin/lagrange-as`, `lagrange-status`, `axonn-as`, `axonn-status`, `lagrange-drift.service`, its `50-alert-ping.conf` | machine | owner |
| `/run/lagrange`, the host build lock | machine | owner, through tmpfiles |
| Guest's accounts, `<guest>.slice.d/20-memory.conf`, `<guest>@.service.d/10-oom.conf` | machine | owner, from the row |
| `/etc/<p>/*`, secrets, `accounts.env`, `/etc/<p>/production-host` | product | that product |
| `<p>@.service`, `<p>.service`, `<p>-ready`, `<p>-epmd`, `<p>-setup` | product | that product |
| `/opt/<p>`, `/var/lib/<p>`, `/var/lib/<p>-backup`, own Erlang under own mise data | product | that product |
| `<p>_prod`, its three roles and its connection limit | product | that product, through local `postgres` |
| `<p>-assets`, `<p>-backups`, its keys, `/var/lib/garage/.provisioned-<p>`, `.bucket-rules-<p>` | product | that product, through the `garage` CLI |
| Own sudoers, `<p>-backup.slice`, backup units, drill, alert units, `<p>-drift` | product | that product |
| `<guest>-build.slice` | product | the guest |
| `/usr/local/bin/<p>-as`, `/usr/local/bin/<p>-status` for a guest | product | the guest |
| `ops/secrets/*.sops.yaml` in own repository | product | that product |

The owner keeps `lagrange-as`, `lagrange-status`, the `axonn-*` links, its profile files, its Garage stamps and `lagrange-drift.service` under their current names, so its files do not move and no running Axonn slot is touched.

**Tools.** A guest applies no mise or ansible pin, just as it applies no service pin. It runs under the machine's versions, prints the differences as a notice, and refuses only when the binary is absent. Today's pins are equal (`ANSIBLE_CORE=2.18.6` in both repositories), and on `drift`'s path an unequal pin would otherwise flip `pipx install --force` on each converge and fail `changed=0`.

**The helper.** `deploy.sh:20` reads `LAGRANGE_AS_PATH` from the client's environment, and `:90` re-executes the host half with only `LAGRANGE_PRODUCT`, so today's host half falls back to `/usr/local/bin/lagrange-as` and a guest would build under the owner's Erlang. The path moves to `/etc/<product>/accounts.env`, written by `accounts.env.j2` and read before the `[ -x "$AS" ]` check, and the environment variable goes. `LagrangeHost.host_command(_, :status)` hard-codes `/usr/local/bin/lagrange-status` at `lagrange_host.ex:70`. It takes the reader from config, a guest's being `<p>-status`, and the sudoers grant matches. `deployment/FR-209/S7` grades both.

**Enforcement.** The `cohost` scenario snapshots `/etc`, `/usr/local/bin`, `/usr/local/sbin`, `/opt/pipx`, `/var/lib/garage/.*`, `dpkg-query -W`, `nft list ruleset` and the kernel's profile list before and after a guest's converge, and fails on any difference not named for the guest (`deployment/FR-202/S2`). The draft looked only at `/etc`, which missed the links, the mise package, pipx and the Garage stamps, and the prototype's overlay had hidden the first of those by construction. A deliberately added write turns it red once. Overlays give the guest's tree bogus Postgres, Caddy, mise and ansible pins side by side. The gate is `lagrange_host_guest`, derived from `lagrange_host_owner`, on the tasks of each machine role and on the owner paths of mixed roles.

Rejected. Each product writing the machine files with merged content needs both repositories' data on each side. A template owned by a third package does not settle who runs it. Snippets for everything (`/etc/nftables.d`, `/etc/garage.d`) fail on `garage.toml` and `pgbackrest.conf`, which have no include for what is shared, and it would spread machine state across two pins.

### AppArmor: one writer, and a probe first

Every slot starts through `/usr/bin/unshare` (`platform/templates/product@.service.j2:13`), under `kernel.apparmor_restrict_unprivileged_userns=1`, and a slot gets its user namespace from a profile attached by path, `profile <p>-unshare /usr/bin/unshare flags=(unconfined)`. `confinement` runs once per inventory, so same-inventory hosting never loaded two, and `apparmor_profiles.yml:42-47` only checks "loaded". The probe below shows that two equal attachments conflict and neither attaches, and that the fault does not show on `unshare`'s exit code or a unit's state, which is why the read-backs here look at what the namespace can do.

The owner is the only writer of profiles attached to a shared binary, and a guest sets `lagrange_aa_profile_files: []`. The owner's profile holds no product-specific path and serves the guest's account, so one shared profile stays and no machine-named profile is needed. A guest's read-back runs `unshare --user --map-auto --map-root-user setpriv --reuid=1000 --regid=1000 --clear-groups id -u` as its own account and expects `1000`, the call `confinement/tasks/rootless_sandbox.yml:36-38` already makes. The owner's read-back fails when more than one file in `/etc/apparmor.d` attaches `/usr/bin/unshare`, naming them (`deployment/FR-202/S14`).

**Probe result.** Run on a throwaway x86_64 Ubuntu 24.04.5 VM, QEMU TCG with 2 vCPUs and 3 GB, on kernels `6.8.0-139-generic` (the release Axonn's `ops/host/MEASURED.md:29` records on the target) and `6.8.0-147-generic` (the cloud image's), with AppArmor parser 4.0.1 and the real `product-unshare.j2`. Both kernels gave the same outcome in every state. `probe/run-on-macos.sh` boots it and `probe/apparmor-attachment.sh` makes the observations. `usable` means `setpriv --reuid=1000` printed `1000` and a nested `unshare --net` succeeded inside the namespace. Each row is the same for `axonn` and `shop`, from a shell and from a unit carrying `ProtectSystem=full`, `ProtectHome=tmpfs` and `PrivateTmp=true`.

| Files attaching `/usr/bin/unshare` | Label inside the namespace | `unshare` exit, unit state | `usable` |
|---|---|---|---|
| none | `unprivileged_userns (enforce)` | 0, active | no |
| `axonn-unshare` | `axonn-unshare (unconfined)` | 0, active | yes |
| `axonn-unshare`, `shop-unshare` | `unprivileged_userns (enforce)` | 0, active | no |
| `axonn-unshare`, after `apparmor_parser -R` on the other | `axonn-unshare (unconfined)` | 0, active | yes |

With two files, on either account, with the pid left out of `dmesg`:

```
$ runuser -u axonn -- /usr/bin/unshare --user --map-auto --map-root-user -- /usr/local/bin/probe-slot-body true  rc=0
  uid=0 label=unprivileged_userns (enforce) usable=no
  second_uid: setpriv: setresuid failed: Operation not permitted
  netns: unshare: unshare failed: Operation not permitted
  dmesg: apparmor="AUDIT" operation="userns_create" class="namespace" info="Userns create - transitioning profile" profile="unconfined" comm="unshare" requested="userns_create" target="unprivileged_userns"
```

With the owner's profile alone, on the guest's account:

```
$ runuser -u shop -- /usr/bin/unshare --user --map-auto --map-root-user -- /usr/local/bin/probe-slot-body true  rc=0
  uid=0 label=axonn-unshare (unconfined) usable=yes
  second_uid: 1000
  netns: ok
```

The conflict is real, and nothing names it: loading the second file returns 0, and `dmesg` holds no conflict line, only the fallback's `userns_create` record. A slot already running through the load keeps its process, its label and `usable=yes`. A slot started afterwards comes up `active` under the fallback, so a bare `unshare --user --map-auto --map-root-user` exits 0 with uid 0 in the broken state and cannot be the read-back. Removing the second profile restores the next start without reloading the first.

A real BEAM was not run under the fallback, so what a release does there is unobserved. The stand-in shows the namespace denying the sandbox launcher's first call. The target's own check is the label read at migration step 6.

`LagrangeHost.Molecule` is Docker. Its `lima` user and `LIMA_SSH_*` settings are filled from the container's port (`molecule.ex:56`, `:209-211`), so the repository holds no real-kernel path and the probe needs its own VM.

### The edge

The owner renders the guest's site from `caddy_site` on the guest's row, with the loop in `platform/tasks/caddy_sites.yml` widened to `lagrange_host_products + lagrange_host_guests`. The file lives in the owner's repository (`ops/caddy/sites/reelsberry.caddy`), holds its literal host, upstreams 4200 and 4300 with `lb_policy first`, the health URI the guest's release answers, and `/store/*` to `127.0.0.1:9000`, and reads nothing from `caddy.env`. The existing `import` lines and `caddy validate` cover it, so there is no glob and no double import. A guest's site change needs an owner converge, which is acceptable because the site rarely changes after the first deploy.

A guest never touches the edge. Its accounts are not in the `caddy` group, since that group reaches the admin socket and the socket rewrites the whole edge. Its sudoers lose `reload caddy.service` (`accounts/templates/cutover.sudoers.j2:7`), and `release.sh:449`'s legacy reload is not reached.

**Runtime routes.** A Caddy reload drops every route registered through the admin API (`caddy_reconciler.ex:10-16`), and the reconciler's next pass is up to 5 minutes away (`:50`), during which tenant traffic reaches the catch-all while a static probe stays green. Axonn's repository at `5a9f9925b` gives this picture: `config/prod.exs:54` enables the reconciler, `config/runtime.exs:654-660` disables it on `LAGRANGE_CADDY_RECONCILER` of `0` or `false`, `ops/ansible/templates/axonn.env.j2:15` takes the inventory's value, then the host's existing env file, then `0`, and no inventory sets it. So a fresh host renders it off, and a host's existing env file can say otherwise. That file cannot be read from here, so the design treats the reconciler as possibly on, and migration step 4 reads the value.

`platform` gains `lagrange_caddy_after_reload`, a list of argv defaulting to empty, run after each reload the owner makes. The hosting extension sets it to ask the reconciler for a pass through the release when the owner's env does not say `0` or `false`. This keeps `lagrange_host` from naming a hosting module. A single-product hosting host gains the pass too, which only shortens a gap it already has. `caddy_client.ex:38` hard-codes `srv0`, so a task adapts the Caddyfile with a guest's site and reads the server's name (`deployment/FR-203/S7`).

**Readiness gates.** With guests listed, Caddy does not wait for the owner in any path, because every gate stalls the guest too.

- The drop-in loses `After`, `Wants` and `ExecStartPre` (`caddy-product.conf.j2:3-4`, `:7`). `product-wait-ready.j2` can run up to 960 s against a hung port and `TimeoutStartSec=150` fails the unit whatever a `-` prefix does, so the draft's `ExecStartPre=-` and its "150 s at most" were both wrong.
- `caddy.yml:50-60` (stop on a package change), `:126-132` (stop on a config this role did not write) and `:223-227` (start only once ready) do not run.
- The reload at `:151-158` runs whenever Caddy is active and the config validated, without asking whether the owner's slot serves.

So a broken or hung owner answers 502 while the guest answers. `deployment/FR-203/S4` uses a hung owner, which accepts and never answers, and `S5` an owner Caddy package bump.

Rejected. The guest keeping its own site and reloading through a helper keeps a shared write, needs a cross-product call, and lets a converge that dies between validate and restore block the owner's reloads.

### 2. Database access

One platform cluster on 5432, written and restarted only by the owner. No role writes `pg_hba.conf`, so the stock rules stay: `local` is peer and `host` on loopback is SCRAM.

- Each product connects over `127.0.0.1:5432` with its own password, as today's env templates do for a product without the hosting extension.
- The socket directory `/var/run/postgresql` stays stock. Only root through `runuser -u postgres` uses it, for converge steps and `pg_dump`.
- Each product has `<p>_prod`, `<p>_app`, `<p>_app_migrator`, `<p>_app_system`, created by `platform/tasks/platform_db.yml` from that product's pin. `REVOKE CONNECT FROM PUBLIC` plus a grant to own roles only is what keeps one out of the other. The `products` scenario already asserts this for one inventory, and `deployment/FR-204/S1` asserts it across repositories, adding the TCP path.
- One pgbouncer, the owner's, on `/run/<owner>-db`. It serves only the hosting extension's sandbox databases on the tenants cluster. A guest does not connect to it and gets no `/run/<guest>-db`. The prototype's `mkdir` came from `ReadWritePaths=-/run/<p>-db`, whose dash makes the path optional, so a task confirms the mkdir is not needed.
- `bin/pg-upgrade.sh` stays owner-run, and its `RESTART_ORDER` (`pg-upgrade.sh:128`) reads the ledger so it restarts the guest's slots too. An owner's converge that restarts the cluster leaves the guest to reconnect (`deployment/FR-204/S5`).

Rejected. A second cluster per product costs at least T/8 of RAM on 7 GB, though it would give a per-product stanza. A second pgbouncer has no user and collides on port and socket. Pooling platform databases puts session features behind transaction mode and changes the first product's connection for no gain here. A guest using the socket with a peer map means writing `pg_hba.conf` from one pin for both.

### 3. Combined memory budget

The owner's inventory holds every number, and `databases/preflight.yml` in `pre_tasks` grades them before any change. T is the machine's memory, read by the existing `meminfo` pre-task at converge.

| Tier | min | low | high | max |
|---|---|---|---|---|
| Owner slice, starting guess | 512 | 896 | 3584 (T/2) | 4480 (5T/8) |
| Guest slice, starting guess | 512 | 896 | 3584 (T/2) | 4480 (5T/8) |
| Build, inside its product's slice, one at a time | | | 2304 | 2560 |
| Backup, inside its product's slice | | | | 1024 |
| Gateway, inside the owner's slice | | | 256 | 512 |
| Database floor, across clusters | 448 | 896 | | |
| Sandboxes (owner's extension, a user slice) | | | 4032 (9T/16) | 4704 (21T/32) |
| Platform cluster | | | 2688 | 3584 |
| Tenants cluster | | | 1792 | 2688 |

**Nesting.** A dash in a slice name is a path separator (`ops/host/MEASURED.md:209` in Axonn), so `<p>-build.slice`, `<p>-backup.slice` and `<p>-gateway.slice` are children of `<p>.slice`, and a ceiling there encloses them. The sandbox slice is a user unit and sits outside. The draft's 2688 left 128 MB for two slots beside a build at its existing 2560 cap, and a build runs on the host at each deploy, so the first deploy under it would have killed something inside that product. The starting guess leaves 1920 MB beside a full build. It is still a guess. Migration step 3 replaces it with `memory.peak` measured during a cutover.

The rules, with T = 7168:

- **Floors.** `2 × (Σ product floors + database floor) ≤ T`. This is the existing `2*(platform_min+db_min)` rule, extended. `2 × (512 + 512 + 448) = 2944`, which fits.
- **Connections.** `Σ db_connections + reserved ≤ max_connections`. Each product: pool 10 × 2 slots + 2 setup = 22. `44 + 10 = 54 ≤ 100`. Stated assumption: `POOL_SIZE=10` holds in both env templates (`axonn.env.j2:53`, `reelsberry.env.j2:17`), so preflight derives no pool and reads no guest's env. If a product changes it, the limit below shows that as that product's failure.
- **Each cluster**, unchanged. `shared + max_connections × work_mem ≤ high`. Platform `896 + 100 × 16 = 2496 ≤ 2688`. Tenants `448 + 100 × 8 = 1248 ≤ 1792`.

`platform_db.yml` runs `ALTER DATABASE <p>_prod CONNECTION LIMIT <db_connections>` with either variable set, from the row for the owner and from the ledger for a guest. This makes the share real at runtime, and exhausting it fails only that product. It sits on the database rather than on `<p>_app` because all three roles share the row's number, and `postgres` itself is not bound by it, so `pg_dump` and `pg_restore` still run.

Product slices gain a `MemoryHigh` and `MemoryMax` they do not have today, and only with guests listed. `memory_high` is applied one converge before `memory_max`, so the first deploy under a new `MemoryMax` is not also the first test of it. A slice drop-in applies on `daemon-reload` with no slot restart. Media work runs inside the slice of the product that started it. Swap stays 8 GB, with a per-tier `swap_max` of T/8.

The product, sandbox and cluster ceilings sum to 19936 MB, more than twice T, and that is deliberate. The single-product budget already oversubscribes, and `MemoryHigh` throttles before `MemoryMax` kills. These numbers are arithmetic, and real resident size was not measured.

**Builds.** `deploy.sh:121` uses `<p>-build.slice` if it exists, and only `lagrange_hosting`'s `sandbox_confinement/tasks/build_slice.yml` writes one, so a guest with no hosting extension builds outside any slice. `platform` writes `<guest>-build.slice` for a guest with the same caps as `product-build.slice.j2`, and the existing line picks it up. With a ledger on the host, the build takes a `flock` under `/run/lagrange`, so one build runs at a time. Deploys stay concurrent, as `deployment/FR-094/S5` requires.

Rejected. A reach rule (one tier's ceiling plus the floors outside it) refuses on numbers this section calls unmeasured, against an oversubscription that is deliberate. Refusing when ceilings sum above T refuses today's single product. Static equal partitions waste RAM while one product idles, and they stop the owner's sandboxes from ever reaching their ceiling. Guest-held budget files need a merge at preflight and give no single place to change a number. A build slice outside `<p>.slice` would change the path `deploy.sh:121` and Axonn's existing slice use.

CPU stays out of scope.

### 4. epmd, node names, cookies and ports

**Not shared.** A shared epmd is the obvious form and the prototype runs one. This design gives each product its own.

Each product keeps `<p>-epmd.service`, as the units already have it, and adds `epmd -port N`. `ERL_EPMD_PORT` goes in `slot-<slot>.env`, and it is the documented setting for both `epmd` and `erl`. The owner stays on 4369, so its unit and env keep their bytes on a host without guests. A guest's row must set a non-default `epmd_port`.

A shared epmd was rejected for reasons the logs and templates give.

- It needs a start gate and removal of `Wants=` from the guest's slots, since a second unit otherwise restart-loops on the held port (log 35).
- Its unit runs from the owner's Erlang pin, so an owner bump restarts it and every registration of the guest's drops with it.
- Any account can register any name, so a guest could hold `demo_b` and block the owner's deploy, and could list the other's nodes.
- Retiring the owner would take the guest's mapper with it.

What the per-product form costs is one more small process and a firewall rule. Every release path that talks to a node needs `ERL_EPMD_PORT`, and a task greps for those. A read of `priv/bin` and the `platform` role found no `rpc` or `remote` call, but a release's own scripts are outside that read, so `deployment/FR-206/S8` runs `rpc` from a stand-in release.

Node names stay `<product>_<slot>@127.0.0.1`. Prefixing already kept them apart, and own mappers remove the collision altogether. Cookies stay per product, under each product's secrets. The firewall rule is the first barrier and the cookie the second.

The firewall groups by port mapper port. Products sharing a port share one `oif lo tcp dport <epmd> meta skuid != { … } drop` rule, so a single-product host and a one-inventory host keep their bytes and `molecule/products` does not move. Owner and guest have different ports, so each has its own rule. The per-product dist rule stays as it is. The firewall drops root's access too, so a read of `epmd -names` runs as the product's account.

`platform/tasks/release_env.yml:198` holds a host-wide `pkill -x epmd`, with a fixed `ss sport = :4369` read-back before it. It would kill the neighbour's mapper. It reads the product's port and kills only the offending pid.

Port map on the target, with slot ports at base, +1, +2, +4 and +5:

| Claim | Owner | Guest |
|---|---|---|
| Slot a base, dist | 4000, 4370 | 4200, 4570 |
| Slot b base, dist | 4100, 4470 | 4300, 4670 |
| epmd | 4369 | 4371 |

Scratch ports are not claims. `product-restore.j2` runs its scratch with `listen_addresses = ''` and its own socket directory, so two products cannot collide on one, and the draft's rows are gone. `--port` stays a value that names a socket.

`LagrangeHost.Inventory.port_overlap/2` today compares only `port_base` and `dist_port` by equality. It grows to claim the range base..base+5, dist and epmd for guest rows, plus machine-reserved ports (5432, 5433, 6432, 9000, 9443, 3901-3903, 80, 443, 2019, 4009). An owner on `lagrange_default_slot_table` has no row claims, so the table resolves into claims first. Products in one inventory may still share the default 4369. `mix host.converge` already raises on its result, and a `stream_data` property grades it. A guest's Mix task cannot see the other side, so its pre-task repeats the check against the ledger's ports.

### 5. Backups, restore and escrow

**pgBackRest.** One stanza per cluster, held by the owner, because WAL is cluster-wide and a per-product stanza cannot exist on one cluster. The owner's physical drill already captures all databases on each cluster, so it covers the guest's database (`deployment/FR-207/S2`). A guest runs the role without `pgbackrest.yml` and `tls_front.yml`, and its `lagrange_backup_units` drop the physical full and WAL units.

**Dump generations.** On main the dump is one overwritten local file, `mv "$tmp" "$dir/$db.dump"` under `/var/lib/<p>-backup/dumps`, and `product-files-snapshot.j2` backs up only the tenant root. So the draft's "both pass through restic" was false, and the guest's real recovery would have been one local file with no history. With either variable set, a `dumps-snapshot` step puts `lagrange_backup_dump_dir` into the product's restic repository after each dump, including the before-setup dump, so generations are restic snapshots under the 35 day retention. Local disk keeps its one file and `deployment/FR-145` does not change. This applies to owner and guest. A host with neither variable is unchanged. restic's `forget` groups by paths by default, so dump and file snapshots keep their own generations, and a task confirms that.

**Files.** The single form of `product-files-snapshot.j2` has no `-d` check, and a guest has no tenant root. A task first confirms that restic fails on the absent path, because that was read and not run, then gives it the skip the multi form has (`deployment/FR-207/S9`).

**Coverage.** Owner's `lagrange_host_products` does not list the guest, so its dump loop and object sync skip the guest, and the guest covers itself under its own `<p>-backups`, keys and `<p>-backup.slice`. `before_setup.yml` and `<p>-backup-before-setup.service` work for a guest unchanged, since `lagrange_host_products` in its inventory is itself.

**Restore.** A new verb, `<p>-restore database [--snapshot <id>] [--in-place] [--to <dir>]`. It takes the dump from restic. `--to` stops there. `--in-place` refuses while the product's own units serve, takes a fresh dump into restic first, then runs `pg_restore --clean --if-exists --single-transaction` through local `postgres` against `<p>_prod`. A failure rolls back the transaction and leaves the fresh dump. A cluster restore with PITR takes all databases and is owner-run, and `<guest>-restore` loses `cluster`, keeping `database`, `objects` and `files`.

`product-restore.j2` splits `need_stopped` into own units and machine units. `cluster` needs both, with guests taken from the ledger. `files`, `objects` and `database` need own only. Adding guests to the one existing list, as the draft did, would have stopped Axonn's files restore while Reelsberry runs. `deployment/FR-147` changes to say this.

**Drills.** The owner's stays physical, on its existing form. A guest's restores its latest dump from restic into scratch under its own socket directory, runs its own restic and object checks, and records under `/var/lib/<guest>/drill`. The owner's calendar is `Sun *-*-1..7 04:00` and the guest's is `Sun *-*-8..14 04:00`, so two scratch Postgres instances are never on 7 GB at once. A guest has no rehearsal export.

**Alerts.** The owner's drill iterates all databases, so a fault in the guest's database alerts the owner. Its alert names the database and stays with the owner, who holds the cluster. A guest watches its own units, Caddy and the platform cluster. The owner watches machine units. A task reads what a watcher does for a unit a product does not use, because that was not read through.

**Off-host copies.** Every backup copy above sits on this machine's Garage (`backups/defaults/main.yml:14`, `http://127.0.0.1:9000`), and no off-host path exists anywhere in the specs, `priv` or `lib`. Losing the machine or its disk loses both products. This risk is accepted while the host counts as staging, and it is not accepted for production. The first task after the risk is lifted is: copy each product's `<p>-backups` and the pgBackRest repository to an off-host bucket under that product's own keys, and drill a restore from it on another machine.

**Escrow.** In the two-repository shape each run holds only its own product, and each writes its own repository's file to its own `.sops.yaml` recipients, so there is no collision.

Whose escrow holds what:

| Secret | Held by |
|---|---|
| Everything under `/etc/<p>/secrets` and its `ENV.*` names | that product's repository |
| `GARAGE_RPC_SECRET`, `PGBACKREST_CIPHER_PASS`, the owner's repo keys, pooler passwords | the owner's repository |
| Guest's `OBJECTS_*`, `BACKUP_*`, `RESTIC_PASSWORD`, `RCLONE_CRYPT_*`, database passwords, cookie | the guest's repository |

A guest restores alone from its own restic repository and its own escrow. A cluster-level restore needs the owner's escrow. A guest generates no machine secret, because the prototype's unused `GARAGE_RPC_SECRET` in the guest's directory would be captured as if it could recover something (false recovery material). A guest's `lagrange_backup_secrets` omits `PGBACKREST_CIPHER_PASS` for the same reason.

Rejected. The owner backing up guests means it holds their keys, and a guest's pin could not restore what the owner's pin wrote. Per-product clusters: see section 2. One shared recipient across the two repositories would let either repository read the other's. The same-inventory escrow overwrite in `escrow`'s product loop is real by a read of the role, and it belongs in its own change, since the two-repository shape cannot hit it.

### 6. Keeping the first product serving, and the proof

The order:

1. Operator: DNS for the guest's host name, so ACME can issue when the site loads.
2. Owner converges with the guest's row and site. Account, subordinate ids, firewall naming the guest, memory drop-ins, one Caddy reload and then the after-reload commands, and the ledger last. No restart. The guest's host name answers 502 until it serves.
3. Guest converges. It stops at the no-release read-back, naming the next step. First product untouched (logs 22, 32).
4. Guest runs `mix host.deploy --no-start`.
5. Guest converges to completion.
6. Guest runs `mix host.deploy`.
7. Each side runs its `escrow` tag.
8. Final checks.

Log 41 shows a firewall reload on an owner re-converge with live neighbours. Here that reload happens at step 2, before the guest exists, and the table load runs behind the existing dead man switch. Later owner re-converges only reload the same table and skip when unchanged.

**The scenario.** `packages/lagrange_host/priv/ansible/molecule/cohost/` runs both products. `converge.yml` runs each step through `ansible-playbook` delegated to localhost, so each step uses its own role tree, which is the part a same-inventory scenario cannot show. `host_cohost_molecule_test.exs` runs it through `LagrangeHost.Molecule.run/3`, which takes the machine's heavy turn itself. Refusals, render checks and arithmetic go to `test/host_cohost_test.exs` with local `ansible-playbook`, in the shape of `check_verdict_test.exs`, so they grade in seconds and do not need the scenario.

`verify.yml` grades, among the scenario ids:

- A transient unit curling the owner every 200 ms from before step 2, with zero non-2xx in its log, and a control run with a forced Caddy restart that turns it red once.
- The widened snapshot across the guest's converge, with its own red mutation.
- Owner's slot `MainPID` and `ActiveEnterTimestampMonotonic`, and the main process ids of Postgres, Caddy and Garage.
- The connect matrix across repositories, with passwords and over TCP.
- `epmd -names` on each port as each account, with a real `erl` node per product under its own cookie, the dist port firewalled, and `rpc` from a stand-in release.
- Overlays giving the guest's tree bogus Postgres, Caddy, mise and ansible pins.
- A guest cutover with a stand-in release under the probe, and a guest in-place database restore under the probe.
- A route registered through the admin socket, graded across a reload with a stub hook.
- A hung owner and an owner Caddy package bump.
- A failed owner midway, and a second converge held off by the lock.
- A second converge of each with `changed=0`. The serving link task that reported 1 change in logs 41 to 44 is resolved first, on a single product. The cause was the task comparing a resolved path to a raw one, so any installed release reported it, and the stand-in release was not the cause.

A real product's release runs only at the target, as the runbook's last check. The scenario proves the machine and role interplay with a real BEAM but not the products themselves.

**Removal.** `removed.yml` stops units from a list (`platform/defaults/main.yml:80`) that misses `-epmd`, timers, drift, watch and heartbeat, and prints what it kept. It deletes no site or firewall row, so the draft's text claimed what no code does. The list moves to patterns, `<p>-*.service`, `<p>-*.timer` and `<p>@*`, the site file and its import go, the firewall row goes with the rendering, and the ledger row goes last. Removal is an implementation line of its own, and `deployment/FR-209/S6` grades it.

Rejected. A blue-green machine swap needs a second machine and a DNS move. A maintenance window fails the goal. A same-inventory Molecule run cannot exercise two trees, and that is where the hardest failures are. An unmodified `products` scenario with extra verify blocks stays one inventory.

### 7. Upgrade order with two pins

**Owner leads on the machine.** Machine files come only from the owner's pin. A guest's pin reaches only files named for its product. Service and tool pins on a guest's pin have no effect on the machine, and the guest prints the differences as a notice. A guest's Erlang is its own under its own mise data and moves with its pin.

**The contract is one integer.** It lives in the `vars` of `packages/lagrange_host/priv/ansible/roles/roles.exs`, in the same form the hosting manifest uses, so it reaches `site.yml` from each product's own pin:

```elixir
"lagrange_host_contract" => 1
```

The ledger holds the owner's. A guest refuses before any change unless its own equals the ledger's, naming who moves first. A guest above the ledger names the owner, and a guest below it names itself. The owner prints the number and never refuses on it.

Bump it in the commit that changes what the other pin reads or expects: a ledger field, a guest row's columns, the guest's database or Garage path, or what the owner does for a guest from the row.

The integer gates converges. It cannot protect a running guest from an owner's change, because the guest is not in the room, so a change that would break a running guest needs its own plan and not a bump. A refusal costs a converge and never stops serving, since a guest applies no machine state. With two products and one staging host, that makes a range of accepted contracts and a ladder of refs more machinery than the failure deserves.

| Case | Who moves first | Outcome |
|---|---|---|
| Different pins, same contract | either | passes in any order, the normal day |
| Hotfix on one product | that product | passes, and the other does not move |
| Owner moves to N+1 | owner | serving continues, the guest's next converge refuses until it moves |
| Guest moves to N+1 first | owner | the guest's converge refuses, naming the owner |

**Machine changes with no interface change.** A Postgres minor, a Caddy bump or a new sysctl come from the owner's pin alone, and the guest sees them as a notice. A Postgres major goes through `pg-upgrade.sh`, owner-run, and the restart order reads the ledger.

Rejected.

- A range with `supports_from` and `oldest_guest_ref`. The commit that introduces it cannot name itself, and it needs a `git archive` run of an old tree. Add it back when a third product makes lockstep upgrades hurt.
- Lockstep pins couple a hotfix to the other product's release, and skew still exists between the two converges.
- Newest pin wins for machine files flaps them, needs the other's data, lets a guest bump restart Postgres, and is ambiguous on a downgrade.
- A third host repository adds a third pin and a migration on a live host for a machine with two products.
- One inventory in one repository puts one product's templates and secrets in the other's, and it is lockstep by another name.
- Containers or VMs per product take RAM 7 GB does not have.
- No contract, with careful changes only, leaves a break to surface as a failing converge on the live machine.

### Reuse record

| Candidate | Adopted? |
|---|---|
| `LagrangeHost.Inventory.port_overlap/2` | Adopted and widened |
| `LagrangeHost.Playbook`, `mix lagrange.host.playbook` | Adopted, gate on generated role entries, `vars` for the contract |
| `LagrangeHost.Molecule` | Adopted for the scenario |
| `molecule/products` | Adopted as the base for matrices, stays the same-inventory proof, and does not move |
| `foreign_products.yml`, `marked_products.yml` | Adopted, with different naming rules for owner and guest |
| `accounts/tasks/account.yml` | Adopted for the guest's account from the owner |
| `databases/tasks/preflight.yml` | Adopted and extended, no new budget module |
| `platform/tasks/caddy_sites.yml` | Adopted, loop widened to guest rows, so no guest writer |
| `backups` role, `backups-scenario.sh` | Adopted, guest form gates the physical tasks, new `database` verb |
| `escrow` role, `host.escrow_init` | Adopted unchanged |
| `sandbox_confinement`'s `product-build.slice.j2` | Numbers reused, since a guest has no hosting extension |
| The rehearsal's `check.py` | Idea only, the scenario's snapshot replaces it |
| Prototype's `tenant.yml` | Adopted under guest names |
| Prototype's `caddy_tenant.yml` | Not adopted, the owner renders the site |
| Third-party config management for shared files (e.g. `/etc/nftables.d`) | Not adopted, no include for what is shared in Garage and pgBackRest |

### Decisions taken while building sections 2 to 5

- **The serving link.** `stat.lnk_source` is the realpath and the task compared it to the raw `current` path, so every converge with a release replaced the link. The task now compares `stat.lnk_target`. `test/serving_link_test.exs` shows this red and green. Task 2.1 names the `default` scenario as its oracle, and that scenario installs no release, so it cannot show this defect. `molecule/cohost/` carries the second converge instead.
- **Who reads the two variables.** The manifest's `vars` carry `lagrange_host_guest`. `lagrange_host_guests` stays out of them, because `group_vars/all/extensions.yml` of the playbook outranks the inventory's `group_vars/all` and an empty default there would hide every owner's rows. It reaches its readers as one identical `[]` role default in each.
- **The lock's release on failure.** Releasing only in the post-tasks would leave a failed run refused by its own lock for two hours, and `deployment/FR-209/S3` has the first guest converge stop at its read-back and run again after a deploy. The generated `site.yml` holds the roles in a block whose `always` gives the lock back unless a closing `set_fact` ran, and that block flushes handlers before the fact, so a failing handler counts too. The post-tasks are a block that gives it back whichever way they end. The lock is the last pre-task, so a refusal never holds it. A run that dies with its connection keeps the lock until `sleep 7200` ends, which is the expiry the design names.
- **`--collect` on the lock's unit.** Stopping `sleep` leaves a failed unit that would refuse the next `systemd-run` of that name.
- **The ledger's write.** `ansible.builtin.copy` writes through a rename, so a reader sees the old file or the new one. It runs under `apply: tags: [ledger]`, so a partial `--tags` run publishes nothing.
- **`contract` and `db_connections`.** `lagrange_host_contract` is a role default until task 12.1 moves it to `roles.exs`. `lagrange_host_db_connections` defaults to 22 from this design's arithmetic, and a row can set its own.
- **The owner runs the port check too.** The design has the guest repeat it against the ledger. The owner also runs it on resolved rows, because `port_overlap/2` cannot resolve a `lagrange_default_slot_table` that is a template.
- **What a guest's drop-ins hold.** The owner writes the guest's slice, its OOM bias and its subordinate ids. It writes no memory value, because the values in this design wait on a measurement and task 9.3 owns `MemoryHigh` and `MemoryMax`.
- **`subid_start`.** A guest's row must set it, and the owner's converge refuses a row without one or a range that overlaps the owner's or another guest's, so the check runs before `/etc/subuid` changes.
- **Sharing a port mapper.** Products of one inventory may share one, which `deployment/FR-206/S9` keeps. A guest and its owner may not, so a guest's row must set an `epmd_port` of its own. Both checks hold this rule, `port_overlap/2` on the controller and the guest's pre-task on the host, and each reads the machine's reserved ports from `lagrange_host_reserved_ports` in the platform role's defaults.
- **`port_overlap/2` and a templated table.** A `lagrange_default_slot_table` that is a template claims nothing on the controller. The host's check sees it resolved.
- **Killing a wide port mapper.** The task kills the process ids `ss` names on this product's port, and only for lines naming `epmd`. Another listener there still fails the read-back and is not killed.
- **`eval` needs no `ERL_EPMD_PORT`.** The release script passes no name or `--sname` on `eval`, so it starts no distribution. `test/host_cohost_test.exs` holds the list of files where `rpc` or `remote` appear, so a new one has to be looked at.
- **An inventory that sets both variables.** It refuses. A product owns the host or is its guest.
- **The archive of `refuse-a-product-the-inventory-does-not-name`.** Its work is on main and this plan does not depend on the move, so it is left for the human act the repo's docs describe.
- **`mix gatehouse.brief`.** Lagrange's `.gatehouse.exs` has no `brief:` section and no `contexts.exs`, so `docs/agents/codemap.md` and the sources stood in for it.
- **The scenario's steps are narrow plays.** A guest's full `site.yml` needs section 6's gates, so each step in `molecule/cohost/steps/` runs the site's refusals and lock, the tasks sections 4 and 5 add, and the last post-tasks, in the site's order, each from its own role tree. The scenario passes on them in about seven minutes, with each control red. Four scenarios hold only in part until later sections. FR-202/S1 has no guest site and no slice limit yet. FR-202/S2 grades a guest's narrow step, not its full site, and the machine has no pipx or Garage to change. FR-209/S1 has no `shop` cutover and probes a stand-in slot through Caddy. FR-209/S2 has no Garage. The container has no AppArmor, so the snapshot's profile list is empty there and only the target can show that line of FR-202/S2. A check on the process id rows requires each named unit to be running, because Postgres was absent from them until the scenario started its cluster, and a missing row compares equal. The snapshot runs `nft -s list ruleset`, because a counter in the ruleset would differ between two reads of an untouched host. The stand-in release takes only `ERL_EPMD_PORT` from the slot's environment, because that file's `ERL_FLAGS` names the dist port the running node holds.

### Decisions taken while building section 6

- **Where a machine role's gate sits.** The prototype put a `when:` on each machine role's entry in the generated `site.yml`. That changes the file's bytes for every single-product host, which section 6 forbids. Each of `base`, `access`, `firewall` and `databases` instead wraps its own tasks in one block with `when: not lagrange_host_guest | bool`, and carries the manifest's `lagrange_host_guest` as a role default, because the `default` scenario imports a role without the manifest's vars. A guest skips every task of those roles and the site keeps its bytes. The guest's step in `molecule/cohost/steps/` imports the four roles, so the snapshot grades them.
- **A guest's profiles.** `lagrange_aa_profile_files` defaults to `[]` for a guest, so its read and write of profile files touch nothing. Enabling `apparmor.service`, the load and the loaded read-back name the owner's profiles, so a guest skips them as one block. A guest keeps the read-backs that run as its own account, the bwrap namespace, the composed launch and the `setpriv` drop, and those pass through the owner's profiles.
- **Where the attachment check runs.** It is the owner's first task in that block, before the load, so a stray file refuses before the owner's profile is loaded beside it. It greps `lagrange_aa_dir`, which defaults to `/etc/apparmor.d`, with the pattern the probe used, and lives in `apparmor_unshare_attachments.yml` so a test can run it on a fixture directory.
- **A guest's helper and reader.** `lagrange_toolchain_as` and `lagrange_status_reader` are `/usr/local/bin/<p>-as` and `/usr/local/bin/<p>-status` for a guest and keep their names for an owner, and only an owner writes the `axonn-*` links. The other roles' `lagrange-as -n` read-backs still name the owner's helper, which is right while `-n` runs no mise. `deploy.sh` and `host_command(_, :status)` wait for section 7.
- **A guest's mise.** A guest skips the key, the source, the install and the hold as one block. It prints a notice when the installed version differs from its pin, and refuses only when dpkg holds no installed mise. The `mise_pin` scenario carries the overlay, with a guest that pins another served version after the owner's converge. It installs no tool, so a guest's own Erlang under its own data directory waits for the `cohost` scenario or the target.
- **A guest's drift.** `lagrange_drift_unit` is `<p>-drift` for a guest and `lagrange-drift` for an owner, and only an owner stops and removes the `axonn-drift` units. A guest installs no `pipx` and runs no `pipx install`, prints a notice when the installed runner's core differs from its pin, and refuses only when `lagrange_drift_runner` does not run. The runner's tasks live in `runner.yml`, so the `names` scenario and a local test can run them alone. The `names` scenario carries the overlay, with the owner at the tools pin and a guest at another, and reads back the owner's version. The alert watch on `lagrange-drift.service` stays for task 6.7.
- **A guest's Garage.** A guest skips the download, the `garage` account, its directories, `garage.toml`, the unit, the start and the layout assignment. It prints a notice when the installed Garage differs from its pin, and refuses only when the binary does not run, naming the owner to converge. It still reads its own secrets and imports its own key, bucket and rules through the owner's `garage.toml`. Its stamps are `.provisioned-<p>` and `.bucket-rules-<p>` beside the owner's, which keep their names.
- **A guest's marker, hardening and drift ping.** `marker.yml` writes the guest's own product marker and skips the host-wide one. `lagrange_hardening_dropins` is `[]` for a guest, and the owner's list names `caddy`, `pgbouncer` and `postgresql@`. `lagrange_alert_scheduled_units` names `<p>-drift.service` for a guest, so its `50-alert-ping.conf` lands under its own unit's drop-in directory.
- **A guest's machine memory and kernel.** The swap file, zswap, the shared `system.slice` and `postgresql@` memory drop-ins and the `systemd-oomd` enable live in `machine_memory.yml`. An owner imports it and a guest skips it as one block, and `sysctl_dropins.yml` is one block of the same shape. A guest keeps its own slice and user-manager drop-ins. The gateway hosts that import `sysctl_dropins.yml` set no `lagrange_host_owner`, so the gate never fires there.
- **A guest's `/proc`.** `proc_hidepid.yml` reads, asserts and edits `/etc/fstab`, the `sudo` group and the mount as one owner block. A guest keeps the read-backs that run as its own account.
- **An extension's machine parts.** `media_programs` installs no ffmpeg for a guest. It prints a notice when the installed series differs, and refuses when ffmpeg does not run, naming the owner to converge with the extension registered. `agent_cli` writes `/usr/local/bin/claude` only for an owner. Each carries `lagrange_host_guest` as a role default, as the host roles do.

## Config rule

A guest asks for very little, and refuses only for real harm. Each refusal above guards against lost data, broken isolation or a security hole: a guest writing machine files, a port claimed twice, a budget that lets one tier starve another's floor, a contract the other side cannot read. Service and tool version differences are a notice and not a refusal, since they cause none of those.

## What the prototype did not prove

- **Different pins.** Both trees symlinked one `lagrange-cohost`.
- **A real release.** A stand-in Python release ran, so no real BEAM, distribution, epmd registration, cookies, migrations or setup units.
- **Uninterrupted serving.** Only before and after snapshots, with no continuous probe.
- **Tenant backups, drills, alerts, drift, memory limits, escrow.** All skipped by tag.
- **The 7 GB budget.** Not exercised.
- **Cross-repository database isolation.** Only the same-inventory `products` scenario asserts it.
- **The pooler and tenants cluster for a guest.** Unproved, and now a non-goal.
- **Sandbox and hosting roles.** Skipped.
- **The target's platform.** arm64 Docker with `garage-arm64`, epmd from apt, a `systemd-tmpfiles` rc 73 shim, mise dropped through an overlay (which masks the `lagrange-as` conflict). x86_64 untested.
- **A real kernel.** Docker shares no AppArmor attachment with the target.
- **Real TLS.** `tls internal`, no ACME for a second host name.
- **`mix host.deploy` cutover beside the other product, and a Caddy reload during it.** Not run.
- **Retirement or owner handover.** Not run, and handover is a non-goal.
- **Molecule.** `rehearse-products.log` failed on missing `test/fixtures/products`. `molecule-products.log`'s one pass covers only the guard.
- **Idempotence.** Runs 41 to 44 report one change each from the serving link. The cause is found and fixed by task 2.1, and the second converge has not been rerun on a machine.
- **The real host.** No contact.

The `cohost` scenario covers different pins, a real BEAM, a stand-in cutover, a continuous probe, drills, an in-place restore, escrow and isolation on Docker. The VM probe covers AppArmor attachment. The target's runbook covers x86_64, ACME, real releases, real memory, a real deploy cutover and a reboot. arm64 Docker stays an accepted gap, closed by the target run.

## Open points

Each point the review left unverified, and how this design settles it.

| Point | Settled by |
|---|---|
| Whether two attaching profiles conflict on a real kernel | Closed by the probe. They conflict, and the owner's profile serves a guest's account |
| Whether a glob double-imports a site | Closed. There is no glob |
| Whether Axonn's production runs the reconciler | Closed from Axonn's repository: off on a fresh host, and the host's existing env value is read at migration step 4. The owner's reload holds with it on |
| Whether `srv0` moves with a guest's site | Task 8.4 |
| Whether Molecule's Lima path gives a real kernel | Closed. It is Docker. The probe needs its own VM |
| Whether the files snapshot fails on an absent root | Task 10.3 confirms it before the fix |
| What a watcher does for a unit a product does not use | Task 6.7 |
| Whether removal selects nothing under the ledger rule | Closed by the owner counting only its inventory. Task 11.1 is the oracle |
| How preflight gets a derived pool | Stated assumption in section 3. It derives none |
| Whether restic's `forget` keeps dump generations apart | Task 10.2 |
| Whether a slice drop-in applies with no slot restart | Task 9.3 |
| Disk use on the target | Migration step 3 measures it. No requirement yet |

## Risks / Trade-offs

- [Machine files in the owner's pin only, so a guest needing a new machine facility waits for an owner release] → Accepted. That is the point of a single writer.
- [The guest's site change needs an owner converge] → Accepted. It rarely changes after the first deploy.
- [`MemoryMax` is new on a live owner's slice, and it encloses the build, backup and gateway slices, so it could kill a slot that fits today] → The ceilings apply only with guests listed and the row must set them. `memory_high` comes one converge first, after `memory.peak` is recorded during a cutover.
- [A root converge from a guest's pin can in principle write anything] → Non-goal for hostile operators. The snapshot catches accidental writes at build time, and drift would catch them later.
- [Physical restore of the cluster takes the guest down too] → A cluster restore in place refuses while a guest's unit serves, and needs the operator to stop both. Single-product recovery goes through `<p>-restore database`.
- [One bad site file blocks every reload] → The owner validates before reloading and writes it only from its own repository.
- [Machine or disk loss loses both products] → Accepted for staging, and stated in section 5 with the first task after it is lifted.
- [Disk has no budget. Drills need about twice the database plus 1 GiB, WAL is kept 35 days, and a guest's churn inflates WAL in the owner's stanza. Disk-full stops Postgres for both] → Migration step 3 measures it, and the target's existing disk alerts stay on. A disk row in the budget waits for a measured number.
- [The integer needs someone to remember a bump] → A missed bump surfaces as a failing guest converge, which stops nothing that serves. This is the cost of dropping the ladder.
- [A lock left by a dead converge blocks the next for up to two hours] → The refusal names the command that clears it.
- [Requirement ids] → `deployment/FR-202` to `FR-210` were free on every local and remote ref at this revision, and `lane/followups` takes FR-200 and FR-201. `mix openspec.check` catches a collision at land.
- [Guest's epmd port forgotten by an operator's manual `remote` shell] → `<p>-as` and the status reader carry the env. A plain `erl` from outside reports no node, which fails safely.

## Migration Plan

Waits until Axonn is stable on the shared host. Each step uses the standard path. Operator steps are marked.

1. Build the change.
2. Axonn moves its pin with `mix lagrange.upgrade`, then converges with no row. The machine files stay as they were.
3. Measure on the target, for each tier: `memory.current` and `memory.peak` under Axonn's normal load, a media job and a cutover peak with both slots, setup and a build. Measure per-database connections, `df` and `pgbackrest info`. Adjust the numbers until each row covers its measurement, before any limit is set. This is the first real data the budget gets.
4. Read `LAGRANGE_CADDY_RECONCILER` from the host's env file, to know whether the after-reload pass will run.
5. Operator: DNS for `reelsberry.axonn.io` at the target.
6. Add Reelsberry's row and `ops/caddy/sites/reelsberry.caddy` to Axonn's repository, moving Reelsberry's Caddyfile there with literal values and Reelsberry's own health path, and setting `memory_high` only. Converge. Check with the probe that Axonn kept serving through it, then restart one Axonn slot through a normal deploy, confirm it starts, and read `/proc/<MainPID>/attr/current` as `axonn-unshare (unconfined)`, because a slot under the fallback profile also reports active. A profile fault shows here and not on the next reboot.
7. Reelsberry moves its pin with `mix lagrange.upgrade`, sets `lagrange_host_owner: axonn`, and runs `mix host.escrow_init` if its repository has none.
8. Reelsberry converges, stops at the named read-back, runs `mix host.deploy --no-start`, converges to completion, then runs `mix host.deploy`.
9. Run the `escrow` tag from each repository. Commit each file in its own repository.
10. Before guest traffic counts, check at the target what only the target can show: real ACME, a real deploy cutover beside the other, a guest drill, a guest in-place database restore, and a reboot.
11. After a cutover has run under `memory_high`, add `memory_max` to each row from the measured peak, and converge.

Rollback at each stage. Before step 8, drop the row and the site and converge. After step 8, name Reelsberry in `lagrange_products_removed` on Axonn's converge, which stops its units and timers and removes its site, firewall rows and ledger row, keeping its data for a later move.
