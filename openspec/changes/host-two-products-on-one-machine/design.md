## Context

`deployment/FR-094` lets one inventory list several products. Axonn and Reelsberry are two repositories, each with its own inventory, secrets and Lagrange pin, and the target holds them on one 7 GB x86_64 machine. Host roles come from each product's pin, so two converges bring two versions of the same roles to one machine.

A prototype of 12 role files (`prototype-neighbour.patch`, not landed) ran both in a systemd rehearsal container. This design keeps its shape: a boolean that gates machine tasks, a `tenant.yml` beside each mixed role's owner path, one site file per product under `/etc/caddy/sites/`, a converge order of owner, guest, release, guest. It departs from the prototype where the logs or a read of the roles gave a reason, and each departure says which.

Evidence from the rehearsal. A plain second converge replaced the machine files the proposal lists, the Garage stamps and a system slice drop-in, and stopped the first product's slots (logs 10 to 13). The guard refuses with 0 changes (log 20). A first guest converge stops at the no-release read-back after 44 changes with the first product untouched (22, 32). An owner re-converge failed on a guest row without `slots` (34, 36). A second epmd unit restart-looped on port 4369 (35). Runs 41 to 44 pass with 1 change each, from `storage: The serving link goes through the deployed directory`. The end state had a shared `4369 skuid != {987,999}` firewall rule. `bin/finish.sh` held hand fixes the roles did not make, which are the removal of a guest's `postgresql@.service.d` hardening, `/etc/subuid` lines, `/run/<guest>-db`, stopping the guest's epmd, and starting the guest's slots by hand.

The `backups` and `escrow` roles were read at `lane/hostops-backup` (`9192f95a`). No scenario in this design has been run, because this change was drafted under a limit of no Docker, no Molecule and no host contact.

## Goals / Non-Goals

**Goals:**

- A second repository's product serves beside the first on one machine, and the first keeps serving as it joins.
- Two different Lagrange pins can hold that state, with an upgrade order stated as a check and not as advice.
- A host with neither new variable sees no change.

**Non-Goals:** as listed in the proposal. The one that shapes the rest is that both converges run as root under one operator. Sole writing is a discipline the role code holds and a snapshot proves. The runtime boundary is accounts, firewall, database roles and cookies.

## Decisions

### Vocabulary: host owner and guest

The prototype says `tenant`, which already means the tenants cluster and tenant isolation in this repository. A guest here is a whole product. `lagrange_host_owner` and `lagrange_host_guests` replace the prototype's `lagrange_host_tenant` and `lagrange_host_neighbours`. An owner is a name in an inventory, so a later third host repository stays possible without reshaping this.

### The ledger

The owner's inventory declares each guest as a row, and the owner writes the result to `/etc/lagrange/host.json` (root, 0644, no secret).

```json
{
  "owner": "demo",
  "contract": 3,
  "supports_from": 2,
  "services": {"postgres": "18.6", "postgres_port": 5432, "caddy": "2.11.7", "garage": "v2.4.1"},
  "products": {
    "demo": {"slots": {"a": {"port_base": 4000, "dist_port": 4370}, "b": {"port_base": 4100, "dist_port": 4470}},
             "epmd_port": 4369, "memory": {"min": 512, "low": 896, "high": 1792, "max": 2688},
             "db_connections": 22, "subid_start": 200000},
    "shop": {"slots": {"a": {"port_base": 4200, "dist_port": 4570}, "b": {"port_base": 4300, "dist_port": 4670}},
             "epmd_port": 4371, "memory": {"min": 512, "low": 896, "high": 1792, "max": 2688},
             "db_connections": 22, "subid_start": 300000}
  }
}
```

A guest's inventory says only `lagrange_host_owner: demo` plus its own product row. It reads the rest from the ledger, so the machine's facts live in one place and a guest cannot be stale about them.

Rejected. Listing neighbours in both inventories, as the prototype does, states every fact twice and lets the two drift. A registry service or shared Git repository adds a third thing to deploy.

### 1. Per-machine and per-product, and who writes each

| Path or service | Scope | Writer |
|---|---|---|
| `/etc/caddy/Caddyfile` (gains `import /etc/caddy/sites/*.caddy` when guests are listed) | machine | owner |
| `/etc/caddy/caddy.env`, `caddy.service`, `caddy.service.d/*`, Caddy package | machine | owner |
| `/etc/garage.toml`, `garage.service`, `GARAGE_RPC_SECRET`, Garage binary | machine | owner |
| `/etc/nftables.conf` | machine | owner |
| Postgres packages, clusters, `conf.d/*`, `postgresql@*.service.d/*` | machine | owner |
| `/etc/pgbackrest/pgbackrest.conf`, stanzas, spool, stunnel, `PGBACKREST_CIPHER_PASS` | machine | owner |
| `/etc/pgbouncer/*`, `pgbouncer.service`, `/run/<owner>-db` | machine | owner |
| `base` and `access` (sysctl, journald, unattended upgrades, needrestart, swap, zswap) | machine | owner |
| `system.slice.d/10-memory.conf`, service apt pins | machine | owner |
| `/etc/lagrange/production-host`, `/etc/lagrange/host.json` | machine | owner |
| `/etc/subuid`, `/etc/subgid`, one line per product | machine | owner |
| Guest's account, `<guest>.slice.d/20-memory.conf`, `<guest>@.service.d/10-oom.conf` | machine | owner, from the row |
| `/etc/<p>/*`, secrets, `/etc/<p>/host-contract`, `/etc/<p>/production-host` | product | that product |
| `<p>@.service`, `<p>.service`, `<p>-ready`, `<p>-epmd`, `<p>-setup` | product | that product |
| `/opt/<p>`, `/var/lib/<p>`, `/var/lib/<p>-backup`, own Erlang under mise | product | that product |
| `<p>_prod` and its three roles | product | that product, through local `postgres` |
| `<p>-assets`, `<p>-backups`, its keys, its stamps under `/var/lib/garage` | product | that product, through the `garage` CLI |
| `/etc/caddy/sites/<p>.caddy` | product | that product |
| Own sudoers, `<p>-backup.slice`, backup units, drill, alert units, `<p>-drift` | product | that product |
| `/usr/local/bin/<p>-as`, `/usr/local/bin/<p>-status` for a guest | product | the guest |
| `ops/secrets/*.sops.yaml` in own repository | product | that product |

The owner keeps `lagrange-as`, `lagrange-status` and `lagrange-drift.service` under their current names, so its files do not move. A guest sets `lagrange_toolchain_as` and passes `LAGRANGE_AS_PATH`, which `deploy.sh` already reads.

Enforcement. The machine rows become one list in the `cohost` scenario, and a guest's converge must leave each byte for byte (`deployment/FR-125/S2`). A role added later that writes a machine path from a guest fails only if the path is on the list, so the same check also compares the full `/etc` tree before and after, and fails on a changed path not named for the guest. The gate is `lagrange_host_guest`, derived from `lagrange_host_owner`, on machine roles in the generated `site.yml` and on the owner paths of mixed roles, the prototype's form.

Three departures from the prototype, each from evidence.

- The owner creates the guest's account in its first converge with `accounts/tasks/account.yml`, since `nft` refuses an unknown user. This removes the prototype's `getent` filter and its second owner converge, where a reload changed the firewall after the guest was already up (log 41).
- A guest does not join the `caddy` group. That group reaches the admin socket, and the socket rewrites the whole edge, so the prototype gave each product a way to change the other's routes. A guest's site holds its literal host name, upstreams and own health URI, reads nothing from `caddy.env`, and reloads through `systemctl reload caddy`.
- An invalid site does not stay in place. The prototype copies and then validates, which leaves a broken file that fails the next reload or boot for both products. The role keeps the previous file and restores it in a `rescue`.

The owner's Caddy unit needs two gates once guests are listed. The task `Caddy must not serve a config this role did not write` stops Caddy when `<owner>-ready` is inactive, which would take the guest down, so it does not run with guests listed. The drop-in's `ExecStartPre=/usr/local/sbin/<owner>-wait-ready` becomes `ExecStartPre=-…`, so after the wait fails (150 s at most) Caddy starts and the owner's site answers 502 while the guest's works.

Rejected. Each product writing the machine files with merged content needs both repositories' data on each side. A template owned by a third package does not settle who runs it. Snippets for everything (`/etc/nftables.d`, `/etc/garage.d`) fail on `garage.toml` and `pgbackrest.conf`, which have no include for what is shared, and it would spread machine state across two pins.

### 2. Database access

One platform cluster on 5432, written and restarted only by the owner. No role writes `pg_hba.conf`, so the stock rules stay: `local` is peer and `host` on loopback is SCRAM.

- Each product connects over `127.0.0.1:5432` with its own password, as today's env templates do for a product without the hosting extension.
- The socket directory `/var/run/postgresql` stays stock. Only root through `runuser -u postgres` uses it, for converge steps and `pg_dump`.
- Each product has `<p>_prod`, `<p>_app`, `<p>_app_migrator`, `<p>_app_system`, created by `platform_db.yml` from that product's pin. `REVOKE CONNECT FROM PUBLIC` plus a grant to own roles only is what keeps one out of the other. The `products` scenario already asserts this for one inventory, and `deployment/FR-127/S1` asserts it across repositories, adding the TCP path.
- One pgbouncer, the owner's, on `/run/<owner>-db`. It serves only the hosting extension's sandbox databases on the tenants cluster. A guest does not connect to it and gets no `/run/<guest>-db`. The prototype's `mkdir` came from `ReadWritePaths=-/run/<p>-db`, whose dash makes the path optional, so a task confirms the mkdir is not needed.
- `bin/pg-upgrade.sh` stays owner-run, and its `RESTART_ORDER` reads the ledger so it restarts the guest's slots too.

Rejected. A second cluster per product costs at least T/8 of RAM on 7 GB, though it would give a per-product stanza. A second pgbouncer has no user and collides on port and socket. Pooling platform databases puts session features behind transaction mode and changes the first product's connection for no gain here. A guest using the socket with a peer map means writing `pg_hba.conf` from one pin for both.

### 3. Combined memory budget

The owner's inventory holds every number, the ledger publishes them, and `databases/preflight.yml` in `pre_tasks` grades them before any change. T is the machine's memory, read by the existing `meminfo` pre-task at converge.

| Tier | min | low | high | max |
|---|---|---|---|---|
| Owner slice | 512 | 896 | 1792 (T/4) | 2688 (3T/8) |
| Guest slice | 512 | 896 | 1792 (T/4) | 2688 (3T/8) |
| Database floor, across clusters | 448 | 896 | | |
| Sandboxes (owner's extension) | | | 4032 (9T/16) | 4704 (21T/32) |
| Gateway | | | 256 | 512 |
| Platform cluster | | | 2688 | 3584 |
| Tenants cluster | | | 1792 | 2688 |
| Backup slice, each | | | | 1024 |

The rules, with T = 7168:

- **Floors.** `2 × (Σ product floors + database floor) ≤ T`. This is the existing `2*(platform_min+db_min)` rule, extended. `2 × (512 + 512 + 448) = 2944`, which fits.
- **Reach.** For each tier, `max + Σ floors outside that tier ≤ T`. Sandboxes: `4704 + 1472 = 6176`, margin 992. Platform cluster: `3584 + 1024 = 4608`. Tenants cluster: `2688 + 1472 = 4160`. A product slice: `2688 + 960 = 3648`. Backup slice: `1024 + 1472 = 2496`.
- **Connections.** `Σ db_connections + reserved ≤ max_connections`. Each product: pool 10 × 2 slots + 2 setup = 22. `44 + 10 = 54 ≤ 100`.
- **Each cluster**, unchanged. `shared + max_connections × work_mem ≤ high`. Platform `896 + 100 × 16 = 2496 ≤ 2688`. Tenants `448 + 100 × 8 = 1248 ≤ 1792`.

A guest's preflight checks only its own pool against its row and does not read the budget.

Product slices gain a `MemoryHigh` and `MemoryMax` they do not have today, and only with guests listed. Media work runs inside the slice of the product that started it. Swap stays 8 GB, with a per-tier `swap_max` of T/8.

The product, sandbox and cluster ceilings sum to 16352 MB, more than twice T, and that is deliberate. The single-product budget already oversubscribes, and `MemoryHigh` throttles before `MemoryMax` kills. These numbers are arithmetic, and real resident size was not measured. The migration records `memory.current` for each tier on the target, under load, before the numbers count as settled.

Rejected. Refusing when ceilings sum above T refuses today's single product. Static equal partitions waste RAM while one product idles, and they stop the owner's sandboxes from ever reaching their ceiling. Enforcing only at runtime lets a guest's join be the first anyone hears of a machine that does not fit. Guest-held budget files need a merge at preflight and give no single place to change a number.

CPU stays out of scope.

### 4. epmd, node names, cookies and ports

**Not shared.** A shared epmd is the obvious form and the prototype runs one. This design gives each product its own.

Each product keeps `<p>-epmd.service`, as the units already have it, and adds `epmd -port N`. `ERL_EPMD_PORT` goes in `slot-<slot>.env`, and it is the documented setting for both `epmd` and `erl`. The owner stays on 4369, so its unit and env keep their bytes on a host without guests.

A shared epmd was rejected for reasons the logs and templates give.

- It needs a start gate and removal of `Wants=` from the guest's slots, since a second unit otherwise restart-loops on the held port (log 35).
- Its unit runs from the owner's Erlang pin, so an owner bump restarts it and every registration of the guest's drops with it.
- Any account can register any name, so a guest could hold `demo_b` and block the owner's deploy, and could list the other's nodes.
- Retiring the owner would take the guest's mapper with it.

What the per-product form costs is one more small process and a firewall rule per product. Every release path that talks to a node needs `ERL_EPMD_PORT`, and a task greps for those. A read of `priv/bin` and the `platform` role found no `rpc` or `remote` call, but a release's own scripts are outside that read.

Node names stay `<product>_<slot>@127.0.0.1`. Prefixing already kept them apart, and own mappers remove the collision altogether. Cookies stay per product, under each product's secrets. The firewall rule is the first barrier and the cookie the second.

The firewall holds one rule per product, `oif lo tcp dport { <epmd>, <dist ports> } meta skuid != <p> drop`. This replaces the set form `dport 4369 skuid != {a, b}`. `molecule/products/verify.yml` asserts the old form and moves with it, and `products.yml` there gains `epmd_port` on `shop`. A same-inventory host holds the same collision today by a read of the templates, not by a run, and one model fixes both.

`platform/tasks/release_env.yml:146-175` holds a fixed `ss sport = :4369` read-back and a host-wide `pkill -x epmd`. It would kill the neighbour's mapper. It reads the product's port and kills only the offending pid.

Port map on the target, with slot ports at base, +1, +2, +4 and +5:

| Claim | Owner | Guest |
|---|---|---|
| Slot a base, dist | 4000, 4370 | 4200, 4570 |
| Slot b base, dist | 4100, 4470 | 4300, 4670 |
| epmd | 4369 | 4371 |
| Drill scratch | 5600+i | 5700+i |
| Rehearsal | 5690 | 5790 |

`LagrangeHost.Inventory.port_overlap/2` today compares only `port_base` and `dist_port` by equality. It grows to claim the range base..base+5, dist, epmd and scratch ports across `lagrange_products` and `lagrange_host_guests`, plus machine-reserved ports (5432, 5433, 6432, 9000, 9443, 3901-3903, 80, 443, 2019). `mix host.converge` already raises on its result. A `stream_data` property grades it. A guest's view of the other side is read from the ledger at converge.

### 5. Backups and escrow

**pgBackRest.** One stanza per cluster, held by the owner, because WAL is cluster-wide and a per-product stanza cannot exist on one cluster. The owner's physical drill already captures all databases on each cluster, so it covers the guest's database (`deployment/FR-130/S2`).

**Per product.** Own `<p>-product-dumps` (the `9192f95a` form takes product names), restic repository in `<p>-backups`, rclone crypt of `<p>-assets`, keys and passwords, `<p>-backup.slice`, alert naming the product. The `9192f95a` `before_setup.yml` and `<p>-backup-before-setup.service` work for a guest unchanged, since `lagrange_host_products` in its inventory is itself. A guest runs the role without `pgbackrest.yml` and `tls_front.yml`, and its `lagrange_backup_units` drop the physical full and WAL units.

**Coverage.** Owner's `lagrange_host_products` does not list the guest, so its dump loop and object sync skip the guest, and the guest covers itself. Both pass through `restic` to their own bucket on the one Garage.

**Drills.** The owner's stays physical, on its existing form. A guest's restores its own latest dump into a scratch instance at its own port (5700+i, rehearsal 5790) and runs its own restic and object checks, recording under `/var/lib/<guest>/drill`. The owner's calendar is `Sun *-*-1..7 04:00` and the guest's is `Sun *-*-8..14 04:00`. Different weeks keep two scratch Postgres instances off a 7 GB machine at once.

**Restore.** One product restores from its own dump. A cluster restore with PITR takes all databases and is owner-run. Restoring one product to a point in time goes through a scratch restore and then a dump from it. `<guest>-restore` keeps `objects` and `files` and loses `cluster`. `lagrange_backup_platform_units`, which `deployment/FR-147` on the hostops line uses to refuse an in-place restore, gains the guests' units from the ledger.

**Escrow.** The `hostops-backup` line's reading is right by a read of the role at `9192f95a`. `escrow` is in the `products` loop with one fixed `lagrange_escrow_file`, so a same-inventory run ends with the last product's secrets in the file. No run has shown it. In the two-repository shape each run holds only its own product, and each writes its own repository's file to its own `.sops.yaml` recipients, so there is no collision there.

Whose escrow holds what:

| Secret | Held by |
|---|---|
| Everything under `/etc/<p>/secrets` and its `ENV.*` names | that product's repository |
| `GARAGE_RPC_SECRET`, `PGBACKREST_CIPHER_PASS`, the owner's repo keys, pooler passwords | the owner's repository |
| Guest's `OBJECTS_*`, `BACKUP_*`, `RESTIC_PASSWORD`, `RCLONE_CRYPT_*`, database passwords, cookie | the guest's repository |

A guest restores alone from its own dump and its own escrow. A cluster-level restore needs the owner's escrow. A guest generates no machine secret, because the prototype's unused `GARAGE_RPC_SECRET` in the guest's directory would be captured as if it could recover something (false recovery material). A guest's `lagrange_backup_secrets` omits `PGBACKREST_CIPHER_PASS` for the same reason.

The same-inventory form: the first listed product keeps `ops/secrets/platform.sops.yaml`, so a single-product repository sees no change, and each other uses `ops/secrets/<product>.sops.yaml`. `host.escrow_init` already writes `path_regex: ops/secrets/.*\.sops\.yaml$`, so the rule covers them. Three defaults read the path today: `escrow`'s `lagrange_escrow_file`, `drift`'s `lagrange_drift_escrow_file`, `accounts`' `lagrange_restore_escrow_file`. All derive from one expression in the manifest's `vars`.

Rejected. The owner backing up guests means it holds their keys, and a guest's pin could not restore what the owner's pin wrote. Per-product clusters: see section 2. One escrow file nested by product changes the document every reader parses, and it re-encrypts every product's secrets on each run. One shared recipient across the two repositories would let either repository read the other's.

### 6. Keeping the first product serving, and the proof

The order:

1. Owner converges with the guest's row. Ledger, account, subordinate ids, firewall naming the guest, memory drop-ins, Caddy glob with a graceful reload. No restart.
2. Guest converges. It stops at the no-release read-back, naming the next step. First product untouched (logs 22, 32).
3. Guest runs `mix host.deploy --no-start`.
4. Guest converges to completion, and its site loads.
5. Guest runs `mix host.deploy`.

Log 41 shows a firewall reload on an owner re-converge with live neighbours. Here that reload happens at step 1, before the guest exists, and the table load runs behind the existing dead man switch. Later owner re-converges only reload the same table and skip when unchanged.

**The scenario.** `packages/lagrange_host/priv/ansible/molecule/cohost/` runs both products. `converge.yml` runs each step through `ansible-playbook` delegated to localhost, so each step uses its own role tree, which is the part a same-inventory scenario cannot show. `host_cohost_molecule_test.exs` runs it under `LagrangeHost.DockerDisk.one_at_a_time`.

`verify.yml` grades, among the scenario ids:

- A transient unit curling the owner every 200 ms from before step 1, with zero non-2xx in its log.
- The machine list and full `/etc` diff across the guest's converge.
- Owner's slot `MainPID` and `ActiveEnterTimestampMonotonic`, and the main process ids of Postgres, Caddy and Garage.
- The connect matrix across repositories, with passwords and over TCP.
- `epmd -names` on each port, with a real `erl` node per product under its own cookie, and the dist port firewalled.
- An overlay giving the guest's tree bogus `LAGRANGE_POSTGRES_APT` and `LAGRANGE_CADDY_APT` values, proving the guest ignores service pins.
- A second converge of each with `changed=0`. The serving link task that reported 1 change in logs 41 to 44 has to be resolved first. The stand-in release may be what caused it, and that is unverified.

A real product's release runs only at the target, as the runbook's last check. The scenario proves the machine and role interplay with a real BEAM but not the products themselves.

Rejected. A blue-green machine swap needs a second machine and a DNS move. A maintenance window fails the goal. A same-inventory Molecule run cannot exercise two trees, and that is where the hardest failures are. An unmodified `products` scenario with extra verify blocks stays one inventory.

### 7. Upgrade order with two pins

**Owner leads.** Machine files come only from the owner's pin. A guest's pin reaches only files named for its product. Service pins on a guest's pin have no effect on the machine: the ledger publishes the owner's, and the guest prints the differences as a notice.

**The contract.** What the two sides share is small and listed here: the ledger's fields, `/etc/caddy/sites/` and reloading through systemd, loopback Postgres plus local `postgres`, the `garage` CLI and S3 at 9000, the guest's rows the owner applies, `/etc/<guest>/host-contract`. Any change to this list moves the integer. It lives in the `vars` of `packages/lagrange_host/priv/ansible/roles/roles.exs`, in the same form the hosting manifest uses, so it reaches `site.yml` from each product's own pin:

```elixir
"lagrange_host_contract" => 3,
"lagrange_host_supports_from" => 2,
"lagrange_host_oldest_guest_ref" => "<sha>"
```

**One rule, both sides, before any change:**

```
supports_from(owner pin) ≤ contract(guest pin) ≤ contract(owner pin)
```

A guest takes the owner's numbers from the ledger and records its own in `/etc/<guest>/host-contract` after passing. An owner reads each guest's recorded number. A guest not yet recorded passes. A pin older than this change has no notion of a ledger, and the guard from `refuse-a-product-the-inventory-does-not-name` refuses it on the owner's marker.

**What each case does.**

| Case | Who moves first | Outcome |
|---|---|---|
| Different pins, same contract | either | passes in any order, the normal day |
| Hotfix on one product | that product | passes, and the other does not move |
| Additive change (contract N+1, supports_from N) | owner | a guest moving early is refused with the next step |
| Breaking change | owner to the expanding ref, guest, then owner to the contracting ref | each step passes on its own |
| Owner rollback below a guest's contract | refused | names the guest |
| Owner's pin dropping a guest's contract | refused | names the guest and the ref to reach |

**Why the walk cannot dead-end.** A breaking change would deadlock if an owner's pin raised `supports_from` straight to a contract no earlier owner offered. So `oldest_guest_ref` must be an ancestor of the manifest's commit and must hold exactly `supports_from` as its contract (`deployment/FR-133/S7`). That ref is the rung. Owner moves to it, guest moves to it, owner moves on, guest moves on. A refusal prints that ref. If both are further behind, the rung's own manifest names the rung below.

**Enforcement of bumps.** Remembering to bump is the weak point, so the `cohost` scenario runs the current owner tree beside a guest tree pulled from `oldest_guest_ref` with `git archive`. An interface change without a bump breaks a real older guest in that run. `mix lagrange.upgrade` prints both numbers and who moves first when either moves, and writes it into the commit message it prepares.

**Machine changes with no interface change.** A Postgres minor, a Caddy bump or a new sysctl come from the owner's pin alone, and the guest sees them as a notice. A Postgres major goes through `pg-upgrade.sh`, owner-run, and the restart order reads the ledger. A guest's Erlang is its own under its own mise tree and moves with its pin.

Rejected.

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
| `LagrangeHost.Molecule`, `DockerDisk.one_at_a_time` | Adopted for the scenario |
| `molecule/products` | Adopted as the base for matrices, and it stays the same-inventory proof |
| `foreign_products.yml`, `marked_products.yml` | Adopted, ledger names added to what counts as named |
| `accounts/tasks/account.yml` | Adopted for the guest's account from the owner |
| `databases/tasks/preflight.yml` | Adopted and extended, no new budget module |
| `mix lagrange.upgrade` | Adopted, with a notice |
| `backups-scenario.sh`, `backups` role | Adopted, guest form gates the physical tasks |
| `escrow` role, `host.escrow_init` | Adopted, one derived path |
| The rehearsal's `check.py` | Idea only, the scenario's snapshot replaces it |
| Prototype's `tenant.yml` and `caddy_tenant.yml` | Adopted under guest names |
| Third-party config management for shared files (e.g. `/etc/nftables.d`) | Not adopted, no include for what is shared in Garage and pgBackRest |

## Config rule

A guest asks for very little, and refuses only for real harm. Each refusal above guards against lost data, broken isolation or a security hole: a guest writing machine files, a port claimed twice, a budget that lets one tier starve another's floor, a contract the other side cannot read. Service version differences are a notice and not a refusal, since they cause none of those.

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
- **Real TLS.** `tls internal`, no ACME for a second host name.
- **`mix host.deploy` cutover beside the other product, and a Caddy reload during it.** Not run.
- **Retirement or owner handover.** Not run, and handover is a non-goal.
- **Molecule.** `rehearse-products.log` failed on missing `test/fixtures/products`. `molecule-products.log`'s one pass covers only the guard.
- **Idempotence.** Runs 41 to 44 report one change each from the serving link, cause unverified.
- **The real host.** No contact.

The `cohost` scenario covers different pins, a real BEAM, a continuous probe, drills, escrow and isolation on Docker. The target's runbook covers x86_64, ACME, real releases, real memory and a real deploy cutover. Nothing but the target can cover those.

## Risks / Trade-offs

- [Machine files in the owner's pin only, so a guest needing a new machine facility waits for an owner release] → Accepted. That is the point of a single writer, and the contract lists the shared surface.
- [`MemoryMax` is new on a live owner's slice and could kill a slot that fits today] → The ceilings apply only with guests listed. Record `memory.current` before setting them. Raising a number in the owner's inventory is a re-converge, and reach still grades it.
- [The owner's `-ready` failure drops Caddy's start by up to 150 s on a reboot] → `ExecStartPre=-` starts Caddy after the wait. The guest's site is late on a reboot where the owner is broken, not absent.
- [A root converge from a guest's pin can in principle write anything] → Non-goal for hostile operators. Snapshot and `/etc` diff catch accidental writes at build time, and drift would catch them later.
- [Physical restore of the cluster takes the guest down too] → A restore in place refuses while a guest's unit serves, and needs the operator to stop both. Single-product recovery goes through a dump.
- [One bad site file blocks every reload] → Validation with restore keeps the file out. The glob sits only in the owner's Caddyfile.
- [Requirement id collision] → FR-125 to FR-133 are free on every local lane at this draft. `id_next` counts the highest, so after `hostops-backup` lands it prints FR-200, and these stay free. `mix openspec.check` catches a collision at land.
- [Guest's epmd port forgotten by an operator's manual `remote` shell] → `<p>-as` and the status reader carry the env. A plain `erl` from outside reports no node, which fails safely.

## Migration Plan

Waits until Axonn is stable on the shared host. Each step uses the standard path. Operator steps are marked.

1. Build the change, landing `hostops-backup` first.
2. Axonn moves its pin with `mix lagrange.upgrade`, then converges with no row. The machine files stay as they were.
3. Measure `memory.current` for each tier on the target, under Axonn's normal load and a media job. Adjust the numbers if they miss by more than the margin. This is the first real data the budget gets.
4. Add Reelsberry's row to Axonn's inventory and budget. Converge. Check with the probe that Axonn kept serving through it.
5. Operator: DNS for `reelsberry.axonn.io` at the target.
6. Reelsberry moves its pin with `mix lagrange.upgrade`, sets `lagrange_host_owner: axonn`, and runs `mix host.escrow_init` if its repository has none.
7. Reelsberry converges, stops at the named read-back, runs `mix host.deploy --no-start`, converges to completion, then runs `mix host.deploy`.
8. Run the `escrow` tag from each repository. Commit each file in its own repository.
9. Final checks at the target, for what only the target can show: real ACME, a real deploy cutover beside the other, a guest drill, and a reboot.

Rollback at each stage. Before step 7, drop the row and converge. After step 7, name Reelsberry in `lagrange_products_removed` on Axonn's converge, which stops its units and removes its site and firewall rows, keeping its data for a later move.
